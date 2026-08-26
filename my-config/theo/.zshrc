
# Homebrew 镜像配置 (USTC)
export HOMEBREW_BREW_GIT_REMOTE="https://mirrors.ustc.edu.cn/brew.git"
export HOMEBREW_CORE_GIT_REMOTE="https://mirrors.ustc.edu.cn/homebrew-core.git"
export HOMEBREW_BOTTLE_DOMAIN="https://mirrors.ustc.edu.cn/homebrew-bottles"
export HOMEBREW_API_DOMAIN="https://mirrors.ustc.edu.cn/homebrew-bottles/api"
export HOMEBREW_CASK_GIT_REMOTE="https://mirrors.ustc.edu.cn/homebrew-cask.git"

# Homebrew 环境配置
eval "$(/opt/homebrew/bin/brew shellenv)"

# Homebrew 并行下载配置
export HOMEBREW_DOWNLOAD_CONCURRENCY=auto

# 自定义命令映射
alias f="fastfetch"

# nvm 环境变量 nodejs的包管理器
export NVM_DIR="$HOME/.nvm"
[ -s "/opt/homebrew/opt/nvm/nvm.sh" ] && \. "/opt/homebrew/opt/nvm/nvm.sh"
[ -s "/opt/homebrew/opt/nvm/etc/bash_completion.d/nvm" ] && \. "/opt/homebrew/opt/nvm/etc/bash_completion.d/nvm"

# nvm 国内镜像加速 Node 下载
export NVM_NODEJS_ORG_MIRROR=https://npmmirror.com/mirrors/node

# ==============================================================================
# 自动补全 & 语法高亮 个性化调优
# ==============================================================================

# 加载自动补全插件
source $(brew --prefix)/share/zsh-autosuggestions/zsh-autosuggestions.zsh
# --- zsh-autosuggestions 优化 ---
ZSH_AUTOSUGGEST_HIGHLIGHT_STYLE="fg=8"
ZSH_AUTOSUGGEST_USE_ASYNC=1
ZSH_AUTOSUGGEST_BUFFER_MAX_SIZE=30
ZSH_AUTOSUGGEST_STRATEGY=(history completion)

# 加载语法高亮插件（务必放在最后，以免影响其他插件的功能）
source $(brew --prefix)/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh
# --- zsh-syntax-highlighting 优化 --- (高对比度)
ZSH_HIGHLIGHT_HIGHLIGHTERS=(main brackets)
ZSH_HIGHLIGHT_STYLES[command]=fg=#00ff00,bold
ZSH_HIGHLIGHT_STYLES[alias]=fg=#00ccff,bold
ZSH_HIGHLIGHT_STYLES[builtin]=fg=#00ffcc,bold
ZSH_HIGHLIGHT_STYLES[default]=fg=#ff66cc
ZSH_HIGHLIGHT_STYLES[single-hyphen-option]=fg=#ffaa00
ZSH_HIGHLIGHT_STYLES[double-hyphen-option]=fg=#ffaa00
ZSH_HIGHLIGHT_STYLES[path]=fg=#6666ff,underline
ZSH_HIGHLIGHT_STYLES[globbing]=fg=#cc66ff
ZSH_HIGHLIGHT_STYLES[unknown-token]=fg=#ff0000,bold
ZSH_HIGHLIGHT_STYLES[assign]=fg=#00ff00
ZSH_HIGHLIGHT_STYLES[redirection]=fg=#ff6600
ZSH_HIGHLIGHT_STYLES[command-substitution]=fg=#00ffcc