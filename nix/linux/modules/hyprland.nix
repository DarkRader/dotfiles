{ pkgs, homeDirectory, ... }:
let
  wallpaper = ../../wallpapers/moonlit-azure.jpg;
  quickshellEntry = "${homeDirectory}/.config/quickshell/shell.qml";
  snippetsDaemon = "${homeDirectory}/.config/quickshell/scripts/snippets_daemon.py";
  snippetsPython = pkgs.python3.withPackages (ps: [ ps.evdev ]);
in
{
  # Hyprland desktop shell & utility packages (declarative via Home Manager)
  home.packages = with pkgs; [
    quickshell
    hypridle
    xremap
    wtype
    cliphist
    grim
    slurp
    hyprpicker
    brightnessctl
    playerctl
    libnotify
    bluez-tools
    ookla-speedtest
  ];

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

  # Wayland clipboard history watcher for Quickshell ClipboardPane (Super+Shift+V)
  systemd.user.services.cliphist = {
    Unit = {
      Description = "Clipboard history watcher (cliphist)";
      PartOf = [ "graphical-session.target" ];
      After = [ "graphical-session.target" ];
      ConditionEnvironment = "HYPRLAND_INSTANCE_SIGNATURE";
    };

    Service = {
      ExecStart = "${pkgs.wl-clipboard}/bin/wl-paste --type text --watch ${pkgs.cliphist}/bin/cliphist store";
      Restart = "on-failure";
      RestartSec = 2;
    };

    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };

  # BlueZ pairing agent for Hyprland (GNOME provides its own agent; Hyprland has none by default).
  # Handles Just-Works pairing for AirPods, headphones, mice, and speakers.
  systemd.user.services.bluetooth-agent = {
    Unit = {
      Description = "BlueZ pairing agent for Hyprland (bt-agent)";
      PartOf = [ "graphical-session.target" ];
      After = [ "graphical-session.target" ];
      ConditionEnvironment = "HYPRLAND_INSTANCE_SIGNATURE";
    };

    Service = {
      ExecStart = "${pkgs.bluez-tools}/bin/bt-agent --capability=NoInputNoOutput";
      Restart = "on-failure";
      RestartSec = 2;
    };

    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };

  # Declarative Quickshell desktop shell (warm glass top pill, control center, launcher,
  # workspace overview, clipboard history, notification center, power menu).
  systemd.user.services.quickshell = {
    Unit = {
      Description = "Quickshell desktop shell for Hyprland";
      PartOf = [ "graphical-session.target" ];
      After = [ "graphical-session.target" ];
      ConditionEnvironment = "HYPRLAND_INSTANCE_SIGNATURE";
    };

    Service = {
      Environment = [
        "QT_QUICK_BACKEND=software"
        "QT_ICON_THEME=DarkRader"
        "PATH=${homeDirectory}/.nix-profile/bin:${homeDirectory}/.local/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin"
      ];
      ExecStart = "${pkgs.quickshell}/bin/quickshell -p ${quickshellEntry}";
      # Only stop quickshell itself on restart — never kill apps launched from Launcher
      KillMode = "process";
      Restart = "on-failure";
      RestartSec = 2;
    };

    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };

  # Idle & sleep lock daemon (locks before suspend and restores DPMS on resume)
  systemd.user.services.hypridle = {
    Unit = {
      Description = "Hyprland idle and sleep-lock daemon (hypridle)";
      PartOf = [ "graphical-session.target" ];
      After = [ "graphical-session.target" ];
      ConditionEnvironment = "HYPRLAND_INSTANCE_SIGNATURE";
    };

    Service = {
      Environment = [
        "PATH=${homeDirectory}/.nix-profile/bin:/usr/local/bin:/usr/bin:/bin"
      ];
      ExecStart = "${pkgs.hypridle}/bin/hypridle";
      Restart = "on-failure";
      RestartSec = 2;
    };

    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };

  # App-aware macOS Cmd (Super) -> Ctrl remapper for Hyprland GUI apps
  # Requires `mise linux:xremap` once (uinput udev rule + `input` group) + re-login.
  systemd.user.services.xremap = {
    Unit = {
      Description = "macOS-style key remapper for Hyprland (xremap)";
      PartOf = [ "graphical-session.target" ];
      After = [ "graphical-session.target" ];
      ConditionEnvironment = "HYPRLAND_INSTANCE_SIGNATURE";
    };

    Service = {
      ExecStart = "${pkgs.xremap}/bin/xremap --watch=device ${homeDirectory}/.config/xremap/config.yml";
      Restart = "on-failure";
      RestartSec = 3;
    };

    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };

  # Global Raycast-style text snippet auto-expander (!gmail, !phone, etc.) for Hyprland.
  # Reads passively from xremap's virtual keyboard via evdev and expands via Wayland wtype.
  systemd.user.services.snippets-expander = {
    Unit = {
      Description = "Raycast-style text snippet auto-expander for Hyprland";
      PartOf = [ "graphical-session.target" ];
      After = [ "graphical-session.target" "xremap.service" ];
      ConditionEnvironment = "HYPRLAND_INSTANCE_SIGNATURE";
    };

    Service = {
      Environment = [
        "PATH=${pkgs.wtype}/bin:${homeDirectory}/.nix-profile/bin:/usr/local/bin:/usr/bin:/bin"
      ];
      ExecStart = "${snippetsPython}/bin/python3 ${snippetsDaemon}";
      Restart = "on-failure";
      RestartSec = 3;
    };

    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };
}
