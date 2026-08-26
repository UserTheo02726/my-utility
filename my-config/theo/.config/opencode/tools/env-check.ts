// ~/.config/opencode/tools/env-check.ts（全局）
// 或 .opencode/tools/env-check.ts（项目本地）
import { tool } from "@opencode-ai/plugin";
import path from "path";
import { existsSync } from "fs";

export default tool({
  description:
    "跨平台系统环境检测工具。支持 --low (基础系统信息)、--medium (+开发工具/运行时)、--high (+硬件资源)。" +
    "覆盖 Windows、Linux（含 WSL）、macOS。检测包管理器、语言运行时、开发工具及硬件信息。",
  args: {
    level: tool.schema
      .enum(["low", "medium", "high"])
      .describe(
        "检测深度级别。low=基础系统信息，" +
        "medium=low+运行时和开发工具，" +
        "high=medium+硬件资源信息。" +
        "级别严格递进：low ⊂ medium ⊂ high。"
      ),
    output: tool.schema
      .string()
      .optional()
      .describe("可选。将检测结果保存到指定路径的 JSON 文件。"),
  },
  async execute(args, context) {
    // 使用 import.meta.dir 定位同目录下的脚本（支持全局和项目本地）
    const script = path.join(import.meta.dir, "env-check.py");

    // 检查脚本是否存在
    if (!existsSync(script)) {
      return JSON.stringify({
        error: "脚本不存在",
        path: script,
        hint: "请确认 env-check.py 与 env-check.ts 在同一目录（~/.config/opencode/tools/ 或 .opencode/tools/）"
      });
    }

    // 跨平台 Python 命令选择（Windows 用 'python'，其他用 'python3'）
    const pythonCmd = process.platform === "win32" ? "python" : "python3";
    const outputArgs = args.output ? ["-o", args.output] : [];

    try {
      // 使用官方推荐的 Bun.$ 模板字符串方式调用
      const result = await Bun.$`${pythonCmd} ${script} ${args.level} ${outputArgs}`.text();
      return result.trim();
    } catch (error: any) {
      return JSON.stringify({
        error: "env-check 执行失败",
        message: String(error),
        hint: "请确认 Python 已安装并在 PATH 中"
      });
    }
  },
});
