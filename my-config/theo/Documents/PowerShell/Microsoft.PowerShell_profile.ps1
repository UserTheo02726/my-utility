# ========== PSReadLine 增强配置 ==========

# --- 预测补全(核心) ---
Set-PSReadLineOption -PredictionSource History        # 基于历史预测,输入时灰色前缀提示,→ / Ctrl+F 接受
Set-PSReadLineOption -PredictionViewStyle InlineView  # 内联样式;想弹出候选列表可改 ListView

# --- 历史 ---
Set-PSReadLineOption -MaximumHistoryCount 4096        # 历史条数翻倍
Set-PSReadLineOption -HistoryNoDuplicates:$true       # 不保留重复历史

# --- 方向键历史搜索 ---
Set-PSReadLineKeyHandler -Key UpArrow   -Function HistorySearchBackward  # 敲前缀+↑ 只搜匹配历史
Set-PSReadLineKeyHandler -Key DownArrow -Function HistorySearchForward

# --- Tab 菜单补全 ---
Set-PSReadLineKeyHandler -Key Tab -Function MenuComplete   # Tab 弹出候选菜单,↑↓ 选择,Enter 确认

# --- 编辑键位 ---
Set-PSReadLineKeyHandler -Key Ctrl+w -Function BackwardKillWord   # Ctrl+w 删一个词(替代默认删到行首)

# ========== 渐变 Prompt ==========
function prompt {
    $ESC = [char]27
    $isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

    if ($isAdmin) {
        # 管理员模式：路径改为紫色（256色 #129 或标准紫色）
        return "$ESC[1;90mPS $ESC[0m$ESC[1;31m$env:USERNAME$ESC[0m$ESC[1;32m@$ESC[0m$ESC[1;31m$env:COMPUTERNAME$ESC[0m $ESC[38;5;129m$PWD$ESC[0m$ESC[1;38;5;208m# $ESC[0m"
    } else {
        # 普通模式：路径改为浅蓝色（256色 #45 或标准亮蓝）
        return "$ESC[1;90mPS $ESC[0m$ESC[1;33m$env:USERNAME$ESC[0m$ESC[1;32m@$ESC[0m$ESC[1;38;5;203m$env:COMPUTERNAME$ESC[0m $ESC[38;5;45m$PWD$ESC[0m$ESC[1;38;5;208m> $ESC[0m"
    }
}
