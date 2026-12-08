# Cross-platform CLI, editor, and development packages shared across macOS and Linux.
pkgs: with pkgs; [
  # Editor
  neovim

  # Core CLI and repository tools
  git
  gh
  ripgrep
  fd
  tree-sitter
  lazygit
  fzf

  # Shell and terminal
  oh-my-zsh
  starship
  eza
  tmux
  zsh-syntax-highlighting

  # Languages and package managers
  python313Packages.pygments
  pnpm
  nodejs
  uv

  # Development tools
  nixd
  nil
  pre-commit
  skills
  mise

  # Media and system tools
  ffmpeg
]
