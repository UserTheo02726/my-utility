<#
.SYNOPSIS
    通用 Windows 注册表关键词查找与安全清理脚本。
.DESCRIPTION
    1. 支持启动后交互式输入一个或多个关键词，也支持通过命令行参数直接传入。
    2. 递归扫描常见注册表位置（可选深度扫描模式），仅只读展示匹配项，不自动删除。
    3. 支持按编号选择性删除或全部删除，并在修改前自动通过 reg.exe 导出 .reg 备份文件。
.EXAMPLE
    .\Clean-RegistryByKeyword.ps1
.EXAMPLE
    .\Clean-RegistryByKeyword.ps1 -Keywords "sunshine","lizardbyte" -FullScan
#>

[CmdletBinding()]
param(
    [string[]]$Keywords,
    [switch]$FullScan,
    [switch]$IncludeSystemProtected
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

# 1. 检查管理员权限
$identity  = [Security.Principal.WindowsIdentity]::GetCurrent()
$principal = New-Object Security.Principal.WindowsPrincipal($identity)
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Host "[错误] 请以管理员身份运行 PowerShell 后再执行此脚本。" -ForegroundColor Red
    Write-Host "示例命令：" -ForegroundColor Yellow
    Write-Host "  Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass" -ForegroundColor Gray
    Write-Host "  .\Clean-RegistryByKeyword.ps1" -ForegroundColor Gray
    exit 1
}

function Format-RegValueData {
    param([object]$Data)
    if ($null -eq $Data) { return "" }
    if ($Data -is [string[]]) {
        $text = $Data -join "; "
    } elseif ($Data -is [byte[]]) {
        return "[Binary: $($Data.Length) bytes]"
    } else {
        $text = [string]$Data
    }
    if ($text.Length -gt 140) {
        return $text.Substring(0, 140) + "..."
    }
    return $text
}

function Parse-Selection {
    param(
        [string]$InputText,
        [int]$MaxIndex
    )
    $selectedSet = New-Object System.Collections.Generic.SortedSet[int]
    $tokens = $InputText -split '[,\s，]+' | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
    foreach ($token in $tokens) {
        if ($token -match '^(\d+)-(\d+)$') {
            $start = [int]$Matches[1]
            $end   = [int]$Matches[2]
            if ($start -gt $end) { $tmp = $start; $start = $end; $end = $tmp }
            for ($n = $start; $n -le $end; $n++) {
                if ($n -ge 1 -and $n -le $MaxIndex) { [void]$selectedSet.Add($n) }
            }
        } elseif ($token -match '^\d+$') {
            $n = [int]$token
            if ($n -ge 1 -and $n -le $MaxIndex) { [void]$selectedSet.Add($n) }
        } else {
            throw "无法识别的编号格式: $token"
        }
    }
    return @($selectedSet)
}

function Search-RegistryTree {
    param(
        [Microsoft.Win32.RegistryKey]$Key,
        [Microsoft.Win32.RegistryHive]$Hive,
        [string]$HiveShort,
        [string]$SubPath,
        [string]$Pattern,
        [bool]$UseFullScan,
        [bool]$IncludeProtected,
        [System.Collections.Generic.List[PSObject]]$Results
    )

    $script:ScannedKeyCount++
    if (($script:ScannedKeyCount % 5000) -eq 0) {
        Write-Progress -Activity "正在扫描注册表..." -Status "已扫描 $script:ScannedKeyCount 个项 | 已匹配 $($Results.Count) 条"
    }

    $fullRegPath = if ([string]::IsNullOrEmpty($SubPath)) { $HiveShort } else { "$HiveShort\$SubPath" }
    $leafName    = if ([string]::IsNullOrEmpty($SubPath)) { "" } else { ($SubPath -split '\\')[-1] }

    # 默认跳过 SYSTEM 独占且无害的内核历史缓存（如 bam/dam），避免无效报错
    if (-not $IncludeProtected -and $HiveShort -eq "HKLM" -and $SubPath -match '^SYSTEM\\CurrentControlSet\\Services\\(bam|dam)\\State(\\|$)') {
        return
    }

    # 若当前项名直接命中关键词，记录整个项并跳过其子项（避免重复列出）
    if (-not [string]::IsNullOrEmpty($leafName) -and ($leafName -match $Pattern)) {
        $Results.Add([PSCustomObject]@{
            Type        = "Key"
            Hive        = $Hive
            HiveShort   = $HiveShort
            SubPath     = $SubPath
            RegPath     = $fullRegPath
            ValueName   = ""
            ValueData   = ""
            MatchReason = "项名匹配"
        })
        return
    }

    # 检查当前项下的所有值（值名或字符串数据）
    try {
        foreach ($valName in $Key.GetValueNames()) {
            $rawData = $null
            try {
                $rawData = $Key.GetValue($valName, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
            } catch {
                continue
            }

            $nameMatched = ($valName -match $Pattern)
            $dataMatched = $false
            if ($rawData -is [string]) {
                $dataMatched = ($rawData -match $Pattern)
            } elseif ($rawData -is [string[]]) {
                $dataMatched = (($rawData -join "`n") -match $Pattern)
            }

            if ($nameMatched -or $dataMatched) {
                $reason = if ($nameMatched -and $dataMatched) { "值名与数据匹配" }
                          elseif ($nameMatched) { "值名匹配" }
                          else { "值数据匹配" }

                $Results.Add([PSCustomObject]@{
                    Type        = "Value"
                    Hive        = $Hive
                    HiveShort   = $HiveShort
                    SubPath     = $SubPath
                    RegPath     = $fullRegPath
                    ValueName   = $valName
                    ValueData   = (Format-RegValueData -Data $rawData)
                    MatchReason = $reason
                })
            }
        }
    } catch {
        # 忽略无读取权限的值
    }

    # 递归遍历子项
    $subKeyNames = @()
    try {
        $subKeyNames = $Key.GetSubKeyNames()
    } catch {
        return
    }

    foreach ($subName in $subKeyNames) {
        # 标准模式下跳过体积庞大的 HKLM\SOFTWARE\Classes（深度模式下会扫描）
        if (-not $UseFullScan -and $HiveShort -eq "HKLM" -and $SubPath -eq "SOFTWARE" -and $subName -eq "Classes") {
            continue
        }

        $childSubPath = if ([string]::IsNullOrEmpty($SubPath)) { $subName } else { "$SubPath\$subName" }
        $childKey = $null
        try {
            $childKey = $Key.OpenSubKey($subName, $false)
            if ($null -ne $childKey) {
                Search-RegistryTree -Key $childKey -Hive $Hive -HiveShort $HiveShort -SubPath $childSubPath -Pattern $Pattern -UseFullScan $UseFullScan -IncludeProtected $IncludeProtected -Results $Results
            }
        } catch {
            # 忽略无权限访问的系统保护项
        } finally {
            if ($null -ne $childKey) {
                $childKey.Dispose()
            }
        }
    }
}

function Invoke-RegistryCleanupSession {
    param(
        [string[]]$SessionKeywords,
        [bool]$UseFullScan,
        [bool]$IncludeProtected
    )

    $cleanKeywords = @($SessionKeywords | ForEach-Object { $_.Trim() } | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
    if ($cleanKeywords.Count -eq 0) {
        Write-Host "[错误] 未提供有效关键词。" -ForegroundColor Red
        return
    }

    # 提醒过短的关键词可能误命中大量系统项
    $shortKeywords = @($cleanKeywords | Where-Object { $_.Length -lt 3 })
    if ($shortKeywords.Count -gt 0) {
        Write-Host ("[警告] 关键词过短 (" + ($shortKeywords -join ", ") + ")，可能会匹配大量无关系统注册表项。") -ForegroundColor Yellow
        $proceedShort = (Read-Host "仍要继续扫描吗？输入 Y 继续，其他键重新输入").Trim()
        if ($proceedShort -notmatch '^Y$') {
            return
        }
    }

    $escapedKeywords = $cleanKeywords | ForEach-Object { [regex]::Escape($_) }
    $matchPattern    = "(" + ($escapedKeywords -join "|") + ")"

    # 检查相关进程或服务是否仍在运行
    $runningProcs = @(Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -match $matchPattern })
    $runningSvcs  = @(Get-Service -ErrorAction SilentlyContinue | Where-Object { $_.Name -match $matchPattern -and $_.Status -eq "Running" })
    if ($runningProcs.Count -gt 0 -or $runningSvcs.Count -gt 0) {
        Write-Host "`n[提示] 检测到与关键词匹配的进程或服务正在运行，建议先关闭后再清理注册表：" -ForegroundColor Yellow
        if ($runningProcs.Count -gt 0) {
            Write-Host ("  运行中的进程: " + (($runningProcs | ForEach-Object { "$($_.ProcessName) (PID: $($_.Id))" }) -join ", ")) -ForegroundColor Yellow
        }
        if ($runningSvcs.Count -gt 0) {
            Write-Host ("  运行中的服务: " + (($runningSvcs | ForEach-Object { $_.Name }) -join ", ")) -ForegroundColor Yellow
        }
    }

    $scanTargets = @(
        @{ Hive = [Microsoft.Win32.RegistryHive]::CurrentUser;  HiveShort = "HKCU"; SubPath = "Software" },
        @{ Hive = [Microsoft.Win32.RegistryHive]::LocalMachine; HiveShort = "HKLM"; SubPath = "SOFTWARE" },
        @{ Hive = [Microsoft.Win32.RegistryHive]::LocalMachine; HiveShort = "HKLM"; SubPath = "SYSTEM\CurrentControlSet\Services" }
    )
    if ($UseFullScan) {
        $scanTargets += @(
            @{ Hive = [Microsoft.Win32.RegistryHive]::ClassesRoot;  HiveShort = "HKCR"; SubPath = "" },
            @{ Hive = [Microsoft.Win32.RegistryHive]::LocalMachine; HiveShort = "HKLM"; SubPath = "SYSTEM\CurrentControlSet\Control" }
        )
    }

    $results = New-Object System.Collections.Generic.List[PSObject]
    $script:ScannedKeyCount = 0

    Write-Host ("`n正在扫描注册表，关键词: " + ($cleanKeywords -join ", ") + ($(if ($UseFullScan) { "（深度模式）" } else { "（标准模式）" }))) -ForegroundColor Cyan

    foreach ($target in $scanTargets) {
        $baseKey  = $null
        $startKey = $null
        try {
            $baseKey = [Microsoft.Win32.RegistryKey]::OpenBaseKey($target.Hive, [Microsoft.Win32.RegistryView]::Registry64)
            if ([string]::IsNullOrEmpty($target.SubPath)) {
                Search-RegistryTree -Key $baseKey -Hive $target.Hive -HiveShort $target.HiveShort -SubPath "" -Pattern $matchPattern -UseFullScan $UseFullScan -IncludeProtected $IncludeProtected -Results $results
            } else {
                $startKey = $baseKey.OpenSubKey($target.SubPath, $false)
                if ($null -ne $startKey) {
                    Search-RegistryTree -Key $startKey -Hive $target.Hive -HiveShort $target.HiveShort -SubPath $target.SubPath -Pattern $matchPattern -UseFullScan $UseFullScan -IncludeProtected $IncludeProtected -Results $results
                }
            }
        } finally {
            if ($null -ne $startKey) { $startKey.Dispose() }
            if ($null -ne $baseKey)  { $baseKey.Dispose() }
        }
    }

    Write-Progress -Activity "正在扫描注册表..." -Completed
    Write-Host "扫描完成，共检查 $script:ScannedKeyCount 个注册表项，找到 $($results.Count) 条匹配记录。`n" -ForegroundColor Green

    if ($results.Count -eq 0) {
        Write-Host "未发现匹配的注册表项或值，无需清理。" -ForegroundColor Green
        return
    }

    # 展示匹配结果
    for ($i = 0; $i -lt $results.Count; $i++) {
        $item  = $results[$i]
        $index = $i + 1
        if ($item.Type -eq "Key") {
            Write-Host ("[{0}] [整个项/Key]  ({1})" -f $index, $item.MatchReason) -ForegroundColor Yellow
            Write-Host ("    路径: {0}" -f $item.RegPath) -ForegroundColor White
        } else {
            $displayValName = if ([string]::IsNullOrEmpty($item.ValueName)) { "(默认)" } else { $item.ValueName }
            Write-Host ("[{0}] [单个值/Value] ({1})" -f $index, $item.MatchReason) -ForegroundColor Cyan
            Write-Host ("    路径: {0}" -f $item.RegPath) -ForegroundColor White
            Write-Host ("    名称: {0}" -f $displayValName) -ForegroundColor Gray
            if (-not [string]::IsNullOrEmpty($item.ValueData)) {
                Write-Host ("    数据: {0}" -f $item.ValueData) -ForegroundColor DarkGray
            }
        }
    }

    Write-Host ""
    Write-Host "请仔细核对以上条目（注意排除系统组件、驱动或无关软件）：" -ForegroundColor Yellow
    Write-Host "  - 输入 ALL              : 选中上方全部 $($results.Count) 条"
    Write-Host "  - 输入编号 (如 1,3,5-8) : 仅选中指定编号的条目"
    Write-Host "  - 输入 Q 或直接回车     : 取消本次清理"

    $choice = (Read-Host "`n请输入您的选择").Trim()
    if ([string]::IsNullOrWhiteSpace($choice) -or $choice -match '^(Q|N|EXIT)$') {
        Write-Host "已取消操作，未对注册表做任何修改。" -ForegroundColor Green
        return
    }

    $selectedIndices = @()
    if ($choice -match '^ALL$') {
        $selectedIndices = 1..$results.Count
    } else {
        try {
            $selectedIndices = Parse-Selection -InputText $choice -MaxIndex $results.Count
        } catch {
            Write-Host "[错误] $($_.Exception.Message)。已取消本次清理。" -ForegroundColor Red
            return
        }
    }

    if ($selectedIndices.Count -eq 0) {
        Write-Host "未选中任何有效编号，已取消本次清理。" -ForegroundColor Yellow
        return
    }

    $selectedItems = @($selectedIndices | ForEach-Object { $results[$_ - 1] })

    # 二次最终确认
    Write-Host "`n即将备份并删除以下 $($selectedItems.Count) 条记录：" -ForegroundColor Red
    foreach ($idx in $selectedIndices) {
        $item = $results[$idx - 1]
        if ($item.Type -eq "Key") {
            Write-Host ("  [{0}] Key   -> {1}" -f $idx, $item.RegPath) -ForegroundColor Yellow
        } else {
            $displayValName = if ([string]::IsNullOrEmpty($item.ValueName)) { "(默认)" } else { $item.ValueName }
            Write-Host ("  [{0}] Value -> {1} :: {2}" -f $idx, $item.RegPath, $displayValName) -ForegroundColor Cyan
        }
    }

    $finalConfirm = (Read-Host "`n确认执行备份并删除？请输入 YES 继续，其他任意键取消").Trim()
    if ($finalConfirm -ne "YES") {
        Write-Host "未输入 YES，已取消删除操作。" -ForegroundColor Green
        return
    }

    # 删除前自动备份
    $backupBaseDir = if (-not [string]::IsNullOrWhiteSpace($PSScriptRoot)) { $PSScriptRoot } else { Join-Path $env:USERPROFILE "Desktop" }
    $tagName       = ($cleanKeywords[0] -replace '[\\/:*?"<>|\s]', '_')
    if ($tagName.Length -gt 24) { $tagName = $tagName.Substring(0, 24) }
    $backupDir     = Join-Path $backupBaseDir ("RegBackup_{0}_{1}" -f $tagName, (Get-Date -Format "yyyyMMdd_HHmmss"))
    New-Item -ItemType Directory -Path $backupDir -Force | Out-Null

    Write-Host "`n正在备份待修改的注册表项至: $backupDir" -ForegroundColor Cyan
    $uniquePaths  = @($selectedItems | Select-Object -ExpandProperty RegPath -Unique)
    $backupIndex  = 0
    $backupFailed = $false

    foreach ($regPath in $uniquePaths) {
        $backupIndex++
        $safeName = ($regPath -replace '[\\/:*?"<>|]', '_')
        if ($safeName.Length -gt 80) { $safeName = $safeName.Substring(0, 80) }
        $backupFile = Join-Path $backupDir ("{0:D3}_{1}.reg" -f $backupIndex, $safeName)

        & reg.exe export $regPath $backupFile /y | Out-Null
        if ($LASTEXITCODE -ne 0) {
            Write-Host "  [警告] 备份失败: $regPath" -ForegroundColor Yellow
            $backupFailed = $true
        }
    }

    if ($backupFailed) {
        $continueAfterFail = (Read-Host "部分注册表项备份失败，是否仍继续删除？输入 CONTINUE 继续，其他键中止").Trim()
        if ($continueAfterFail -ne "CONTINUE") {
            Write-Host "已中止删除操作。" -ForegroundColor Yellow
            return
        }
    } else {
        Write-Host "备份完成，共导出 $backupIndex 个 .reg 文件。" -ForegroundColor Green
    }

    # 执行删除
    Write-Host "`n开始清理选中的注册表记录..." -ForegroundColor Cyan
    $successCount = 0
    $failCount    = 0

    foreach ($item in $selectedItems) {
        $baseKey   = $null
        $targetKey = $null
        try {
            $baseKey = [Microsoft.Win32.RegistryKey]::OpenBaseKey($item.Hive, [Microsoft.Win32.RegistryView]::Registry64)
            if ($item.Type -eq "Key") {
                $baseKey.DeleteSubKeyTree($item.SubPath, $false)
                Write-Host "  [已删除项] $($item.RegPath)" -ForegroundColor Green
            } else {
                $targetKey = $baseKey.OpenSubKey($item.SubPath, $true)
                if ($null -ne $targetKey) {
                    $targetKey.DeleteValue($item.ValueName, $false)
                    $displayValName = if ([string]::IsNullOrEmpty($item.ValueName)) { "(默认)" } else { $item.ValueName }
                    Write-Host "  [已删除值] $($item.RegPath) :: $displayValName" -ForegroundColor Green
                } else {
                    Write-Host "  [已跳过] 路径已不存在: $($item.RegPath)" -ForegroundColor DarkGray
                }
            }
            $successCount++
        } catch {
            $failCount++
            Write-Host "  [删除失败] $($item.RegPath) - $($_.Exception.Message)" -ForegroundColor Red
        } finally {
            if ($null -ne $targetKey) { $targetKey.Dispose() }
            if ($null -ne $baseKey)   { $baseKey.Dispose() }
        }
    }

    Write-Host "`n清理结束：成功 $successCount 条，失败 $failCount 条。" -ForegroundColor Cyan
    Write-Host "如需还原，请双击备份目录中的 .reg 文件：$backupDir" -ForegroundColor Gray
}

# 主流程：若命令行已传关键词则直接执行一次；否则进入交互模式
if ($Keywords -and $Keywords.Count -gt 0) {
    Invoke-RegistryCleanupSession -SessionKeywords $Keywords -UseFullScan ([bool]$FullScan) -IncludeProtected ([bool]$IncludeSystemProtected)
} else {
    Write-Host "=== Windows 注册表通用关键词查找与清理工具 ===" -ForegroundColor Cyan
    while ($true) {
        $rawInput = (Read-Host "`n请输入要查找的关键词（多个关键词用逗号分隔，输入 Q 退出）").Trim()
        if ([string]::IsNullOrWhiteSpace($rawInput) -or $rawInput -match '^(Q|EXIT)$') {
            Write-Host "已退出。" -ForegroundColor Gray
            break
        }

        $parsedKeywords = @($rawInput -split '[,，]+' | ForEach-Object { $_.Trim() } | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
        if ($parsedKeywords.Count -eq 0) {
            Write-Host "[提示] 请输入有效的关键词。" -ForegroundColor Yellow
            continue
        }

        $useFull = [bool]$FullScan
        if (-not $FullScan) {
            $modeInput = (Read-Host "是否启用深度扫描（包含 HKCR 与 Control，耗时稍长）？[y/N]").Trim()
            $useFull = ($modeInput -match '^Y$')
        }

        Invoke-RegistryCleanupSession -SessionKeywords $parsedKeywords -UseFullScan $useFull -IncludeProtected ([bool]$IncludeSystemProtected)

        $again = (Read-Host "`n是否继续查找其他关键词？[y/N]").Trim()
        if ($again -notmatch '^Y$') {
            Write-Host "已退出。" -ForegroundColor Gray
            break
        }
    }
}
