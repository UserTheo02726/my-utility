#!/usr/bin/env python3
"""跨平台系统环境检测工具。兼容 Windows、Linux、macOS。"""

import argparse
import json
import os
import platform
import shutil
import subprocess
import sys
from pathlib import Path


def detect_os() -> str:
    """检测操作系统类型，区分 Linux（含 WSL）和 Windows。"""
    system = platform.system()
    if system == "Linux":
        # 检查是否在 WSL 中运行
        try:
            with open("/proc/version", "r") as f:
                if "microsoft" in f.read().lower():
                    return "WSL"
        except FileNotFoundError:
            pass
        return "Linux"
    elif system == "Darwin":
        return "macOS"
    elif system == "Windows":
        return "Windows"
    return system


def linux_distro() -> str:
    """返回 Linux 发行版信息。"""
    try:
        with open("/etc/os-release") as f:
            for line in f:
                if line.startswith("PRETTY_NAME="):
                    return line.split("=", 1)[1].strip().strip('"')
    except FileNotFoundError:
        pass
    # 检查 Arch
    if Path("/etc/arch-release").exists():
        return "Arch Linux (rolling)"
    return "unknown"


def check_cmd(cmd: str) -> bool:
    """检查命令是否存在（跨平台，Windows 下也会查找 .exe/.bat 等）。"""
    return shutil.which(cmd) is not None


def get_version(cmd: str, version_flag: str = "--version") -> str:
    """获取命令的版本号（取第一行）。"""
    path = shutil.which(cmd)
    if not path:
        return None
    try:
        result = subprocess.run([path, version_flag], capture_output=True, text=True, timeout=5)
        if result.returncode == 0:
            return result.stdout.strip().split("\n")[0]
        # 备用：尝试 -v
        result2 = subprocess.run([path, "-v"], capture_output=True, text=True, timeout=5)
        if result2.returncode == 0:
            return result2.stdout.strip().split("\n")[0]
    except Exception:
        pass
    return None


def collect_low() -> dict:
    """基础环境信息。"""
    data = {}
    data["os_type"] = detect_os()

    if data["os_type"] in ("Linux", "WSL"):
        data["linux_distro"] = linux_distro()
    elif data["os_type"] == "macOS":
        # 获取 macOS 版本
        try:
            ver = subprocess.run(["sw_vers", "-productVersion"], capture_output=True, text=True)
            data["macos_version"] = ver.stdout.strip()
        except Exception:
            data["macos_version"] = "unknown"
    elif data["os_type"] == "Windows":
        data["windows_version"] = platform.version()

    data["kernel"] = platform.release()
    data["architecture"] = platform.machine()
    data["current_user"] = os.environ.get("USER", os.environ.get("USERNAME", "unknown"))
    data["home_directory"] = str(Path.home())
    data["default_shell"] = os.environ.get("SHELL", os.environ.get("COMSPEC", "unknown"))

    # 包管理器检测（跨平台）
    managers = ["apt", "yum", "dnf", "pacman", "brew", "winget", "choco", "snap", "flatpak"]
    data["package_managers"] = {pm: check_cmd(pm) for pm in managers}

    return data


def collect_medium(data: dict):
    """在 low 基础上增加运行时和开发工具信息。"""
    # 运行时版本
    runtimes = {
        "node": "node",
        "python3": "python3",
        "python": "python",
        "go": "go",
        "rustc": "rustc",
        "java": "java",
        "ruby": "ruby",
        "php": "php",
        "perl": "perl",
    }
    data["runtimes"] = {}
    for name, cmd in runtimes.items():
        ver = get_version(cmd)
        if ver:
            data["runtimes"][name] = ver

    # 开发工具
    tools = [
        "git", "curl", "wget", "npm", "bun", "uv", "make",
        "gcc", "g++", "docker", "cargo",
    ]
    data["dev_tools"] = {t: check_cmd(t) for t in tools}

    # 虚拟环境/版本管理器
    version_managers = ["nvm", "pyenv", "conda", "rustup", "sdkman"]
    data["version_managers"] = {vm: check_cmd(vm) for vm in version_managers}

    return data


def collect_high(data: dict):
    """在 medium 基础上增加硬件信息（跨平台尽量统一）。"""
    hardware = {}

    # CPU 信息
    hardware["cpu_count_logical"] = os.cpu_count()
    try:
        import psutil
        hardware["cpu_count_physical"] = psutil.cpu_count(logical=False)
        hardware["cpu_model"] = platform.processor() or "unknown"
        mem = psutil.virtual_memory()
        hardware["memory_total_gb"] = round(mem.total / (1024**3), 1)
        hardware["memory_available_gb"] = round(mem.available / (1024**3), 1)
        disk = psutil.disk_usage("/")
        hardware["disk_total_gb"] = round(disk.total / (1024**3), 1)
        hardware["disk_free_gb"] = round(disk.free / (1024**3), 1)
    except ImportError:
        # 没有 psutil 时，回退到简单方法
        hardware["cpu_model"] = platform.processor() or "unknown"
        hardware["memory"] = "psutil not installed"
        hardware["disk"] = "psutil not installed"

    # GPU 信息（简单检测，不引入额外依赖）
    gpu_info = None
    
    # 优先使用 nvidia-smi 获取 GPU 信息（如果有的话）
    if check_cmd("nvidia-smi"):
        try:
            out = subprocess.run(
                ["nvidia-smi", "--query-gpu=name", "--format=csv,noheader"],
                capture_output=True, text=True
            )
            if out.returncode == 0:
                gpu_lines = [l.strip() for l in out.stdout.strip().splitlines() if l.strip()]
                if gpu_lines:
                    gpu_info = gpu_lines[0]  # 取第一个 GPU
        except Exception:
            pass
    
    # Windows 备选方案：使用 wmic
    if not gpu_info and data["os_type"] == "Windows":
        try:
            # 尝试多种方式获取 GPU 信息
            out = subprocess.run(
                ["wmic", "path", "win32_VideoController", "get", "name"],
                capture_output=True, text=True, shell=False
            )
            lines = [l.strip() for l in out.stdout.splitlines() if l.strip() and l.strip() != "Name"]
            if lines:
                gpu_info = lines[0]
        except Exception:
            pass
        
        # 如果 wmic 失败，尝试 PowerShell
        if not gpu_info:
            try:
                out = subprocess.run(
                    ["powershell", "-Command", "Get-CimInstance Win32_VideoController | Select-Object -ExpandProperty Name"],
                    capture_output=True, text=True
                )
                if out.returncode == 0:
                    lines = [l.strip() for l in out.stdout.splitlines() if l.strip()]
                    if lines:
                        gpu_info = lines[0]
            except Exception:
                pass
    elif data["os_type"] == "macOS":
        try:
            out = subprocess.run(
                ["system_profiler", "SPDisplaysDataType"],
                capture_output=True, text=True
            )
            for line in out.stdout.splitlines():
                if "Chipset Model" in line:
                    gpu_info = line.split(":", 1)[1].strip()
                    break
        except Exception:
            pass
    elif data["os_type"] in ("Linux", "WSL"):
        try:
            out = subprocess.run(["lspci"], capture_output=True, text=True)
            for line in out.stdout.splitlines():
                if "VGA" in line or "3D" in line:
                    gpu_info = line.split(":", 2)[-1].strip()
                    break
        except Exception:
            pass
    hardware["gpu"] = gpu_info or "unknown"

    # CUDA 版本和驱动版本（如果有 nvidia-smi）
    if check_cmd("nvidia-smi"):
        try:
            # 获取驱动版本
            out = subprocess.run(
                ["nvidia-smi", "--query-gpu=driver_version", "--format=csv,noheader"],
                capture_output=True, text=True
            )
            if out.returncode == 0:
                driver = out.stdout.strip().splitlines()[0].strip()
                if driver:
                    hardware["nvidia_driver"] = driver
            
            # 获取 CUDA 版本（从 nvidia-smi 输出中解析）
            out2 = subprocess.run(
                ["nvidia-smi"],
                capture_output=True, text=True
            )
            if out2.returncode == 0:
                for line in out2.stdout.splitlines():
                    if "CUDA Version:" in line:
                        # 格式: "| NVIDIA-SMI 596.36                 Driver Version: 596.36         CUDA Version: 13.2     |"
                        parts = line.split("CUDA Version:")
                        if len(parts) > 1:
                            cuda_ver = parts[1].split("|")[0].strip()
                            hardware["cuda_version"] = cuda_ver
                            break
        except Exception:
            pass

    data["hardware"] = hardware
    return data


def main():
    parser = argparse.ArgumentParser(description="跨平台系统环境检测工具")
    parser.add_argument(
        "level",
        choices=["low", "medium", "high"],
        help="检测深度级别（low ⊂ medium ⊂ high）"
    )
    parser.add_argument("--output", "-o", help="输出 JSON 文件路径（可选）")
    args = parser.parse_args()

    # 按级别收集信息
    data = collect_low()
    if args.level in ("medium", "high"):
        data = collect_medium(data)
    if args.level == "high":
        data = collect_high(data)

    # 输出 JSON
    json_str = json.dumps(data, indent=2, ensure_ascii=False)
    if args.output:
        with open(args.output, "w", encoding="utf-8") as f:
            f.write(json_str)
        print(json.dumps({"status": "saved", "path": args.output}))
    else:
        print(json_str)


if __name__ == "__main__":
    main()
