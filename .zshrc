# ---------------------------------------------------------------------------------------
# ----------------------Z-S-H---C-O-N-F-I-G----------------------------------------------
# ---------------------------------------------------------------------------------------

#clear another string in terminal
clear

# Colors
BLACK='\033[0;30m'
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
BLUE='\033[0;34m'
PURPLE='\033[0;35m'
WHITE='\033[0;36m'
CEND='\033[0m' # No color (default text color)

# Vars
if command -v nvim >/dev/null 2>&1; then
  export EDITOR="nvim"
else
  export EDITOR="vi"
fi

# ZSH Settings
ZSH_COLORIZE_TOOL="pygmentize"
ZSH_DISABLE_COMPFIX="true"
if [[ -f "$HOME/.oh-my-zsh/oh-my-zsh.sh" ]]; then
  export ZSH="$HOME/.oh-my-zsh"
elif [[ -f "$HOME/.nix-profile/share/oh-my-zsh/oh-my-zsh.sh" ]]; then
  export ZSH="$HOME/.nix-profile/share/oh-my-zsh"
elif [[ -f "/run/current-system/sw/share/oh-my-zsh/oh-my-zsh.sh" ]]; then
  export ZSH="/run/current-system/sw/share/oh-my-zsh"
else
  export ZSH="$HOME/.oh-my-zsh"
fi

# Nix-installed Oh My Zsh lives in the read-only /nix/store
if [[ -d "$ZSH" && ! -w "$ZSH" ]]; then
  export DISABLE_AUTO_UPDATE="true"
  export ZSH_CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/oh-my-zsh"
  mkdir -p "$ZSH_CACHE_DIR/completions"
fi

# PLUGINS
plugins=(git colorize colored-man-pages)
if [[ -d "$ZSH/plugins/zsh-syntax-highlighting" || -d "${ZSH_CUSTOM:-$ZSH/custom}/plugins/zsh-syntax-highlighting" ]]; then
  plugins+=(zsh-syntax-highlighting)
fi
if [[ -x /usr/lib/command-not-found ]] || command -v command-not-found >/dev/null 2>&1 || [[ "$OSTYPE" == darwin* ]]; then
  plugins+=(command-not-found)
fi

# Running Oh My Zsh
[[ -f "$ZSH/oh-my-zsh.sh" ]] && source "$ZSH/oh-my-zsh.sh"

echo

# PATH (ensure ~/.local/bin is available before checking local tools like mise/starship)
[[ ":$PATH:" != *":$HOME/.local/bin:"* ]] && export PATH="$HOME/.local/bin:$PATH"

# ALIASES & OS-SPECIFIC CONFIG
[[ -f ~/.zsh/aliases.zsh ]] && source ~/.zsh/aliases.zsh
case "$OSTYPE" in
  darwin*) [[ -f ~/.zsh/macos.zsh ]] && source ~/.zsh/macos.zsh ;;
  linux*)  [[ -f ~/.zsh/linux.zsh ]] && source ~/.zsh/linux.zsh ;;
esac

# Load Starship
command -v starship >/dev/null 2>&1 && eval "$(starship init zsh)"

#Load Mise
command -v mise >/dev/null 2>&1 && eval "$(mise activate zsh)"

# ---------------------------------------------------------------------------------------
# --------------E-N-D---Z-S-H---C-O-N-F-I-G----------------------------------------------
# ---------------------------------------------------------------------------------------
