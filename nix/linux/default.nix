{ username, homeDirectory, ... }:
{
  imports = [
    ./modules/packages.nix
    ./modules/flatpak.nix
    ./modules/defaults.nix
    ./modules/icons.nix
    ./modules/hyprland.nix
    ./modules/helium.nix
    ./modules/brevlada.nix
  ];

  home = {
    inherit username homeDirectory;
    stateVersion = "25.05";
  };

  # Enable XDG integration and Nix profile font/app discovery on generic Linux (e.g. Fedora Atomic Silverblue)
  targets.genericLinux.enable = true;
  xdg.enable = true;
  fonts.fontconfig.enable = true;

  programs.home-manager.enable = true;
}
