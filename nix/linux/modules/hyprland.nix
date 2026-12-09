{ pkgs, ... }:
let
  wallpaper = ../../wallpapers/moonlit-azure.jpg;
in
{
  # Declarative Hyprland wallpaper via swaybg (pure Wayland SHM, zero OpenGL/EGL dependency).
  # Only runs inside Hyprland sessions; GNOME keeps using dconf in modules/defaults.nix.
  systemd.user.services.hyprland-wallpaper = {
    Unit = {
      Description = "Hyprland wallpaper (swaybg)";
      PartOf = [ "graphical-session.target" ];
      After = [ "graphical-session.target" ];
      ConditionEnvironment = "HYPRLAND_INSTANCE_SIGNATURE";
    };

    Service = {
      ExecStart = "${pkgs.swaybg}/bin/swaybg -i ${wallpaper} -m fill";
      Restart = "on-failure";
      RestartSec = 2;
    };

    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };
}
