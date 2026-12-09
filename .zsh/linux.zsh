# Linux-specific shell configuration

# Load Home Manager session variables in non-graphical (TTY/SSH) sessions
if [[ -f "$HOME/.nix-profile/etc/profile.d/hm-session-vars.sh" && "${XDG_DATA_DIRS:-}" != *".nix-profile/share"* ]]; then
  source "$HOME/.nix-profile/etc/profile.d/hm-session-vars.sh"
fi

# Launch Flatpak Zed from the terminal if no native zed binary is in PATH
if ! command -v zed >/dev/null 2>&1 && command -v flatpak >/dev/null 2>&1; then
  alias zed="flatpak run dev.zed.Zed"
fi
