# Git 分支显示（紫色，游离 HEAD 时显示标签）
__ps1_git_branch() {
    local b
    b=$(git symbolic-ref --short HEAD 2>/dev/null) || b=$(git describe --tags --exact-match 2>/dev/null)
    [[ -n $b ]] && printf ' \033[01;35m(%s)\033[00m' "$b"
}

# Prompt 配色
if [[ $EUID -eq 0 ]]; then
    PS1='\[\033[01;31m\]\u\[\033[01;37m\]@\[\033[01;32m\]\h\[\033[00m\] \[\033[01;33m\][\w]\[\033[00m\]$(__ps1_git_branch)\[\033[01;36m\]#\[\033[00m\] '
else
    PS1='\[\033[01;34m\]\u\[\033[01;37m\]@\[\033[01;32m\]\h\[\033[00m\] \[\033[01;33m\][\w]\[\033[00m\]$(__ps1_git_branch)\[\033[01;36m\]%\[\033[00m\] '
fi

# 顶部（交互检查后第一行）
[[ $- == *i* ]] && source -- /usr/share/blesh/ble.sh --attach=none

# fastfetch基础快捷方式
alias f='fastfetch'

# 末尾（所有配置就绪后附加）
[[ ${BLE_VERSION-} ]] && ble-attach