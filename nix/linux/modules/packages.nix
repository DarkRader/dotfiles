{ pkgs, ... }:
let
  sharedPackages = import ../../shared/packages.nix pkgs;
in
{
  home.packages = sharedPackages ++ (with pkgs; [
    # AI CLI (matches macOS homebrew cask)
    antigravity-cli

    # Wayland/X11 clipboard integration for Neovim and tmux
    wl-clipboard
    xclip

    # Fonts (matching macOS JetBrainsMono Nerd Font setup)
    nerd-fonts.jetbrains-mono

    # Mesh VPN (daemon installed via `mise linux:tailscale`)
    tailscale

    # Dev environments CLI (matches macOS devpod cask)
    devpod
  ]);
}
