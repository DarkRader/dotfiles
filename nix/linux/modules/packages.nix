{ pkgs, ... }:
let
  sharedPackages = import ../../shared/packages.nix pkgs;
in
{
  home.packages = sharedPackages ++ (with pkgs; [
    # Wayland/X11 clipboard integration for Neovim and tmux
    wl-clipboard
    xclip

    # Fonts (matching macOS JetBrainsMono Nerd Font setup)
    nerd-fonts.jetbrains-mono
  ]);
}
