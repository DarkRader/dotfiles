{ lib, ... }:
let
  wallpaper = ../../wallpapers/moonlit-azure.jpg;
in
{
  # Declarative GNOME settings via dconf (Linux equivalent of mac/modules/defaults.nix).
  dconf.settings = {
    "org/gnome/desktop/interface" = {
      color-scheme = "prefer-dark";
      gtk-theme = "Adwaita-dark";
    };

    "org/gnome/desktop/background" = {
      picture-uri = "file://${wallpaper}";
      picture-uri-dark = "file://${wallpaper}";
    };

    "org/gnome/desktop/peripherals/touchpad" = {
      tap-to-click = true;
    };

    "org/gnome/desktop/session" = {
      idle-delay = lib.hm.gvariant.mkUint32 120;
    };

    "org/gnome/desktop/screensaver" = {
      lock-enabled = true;
      lock-delay = lib.hm.gvariant.mkUint32 0;
    };

    # Free <Super>v so Alacritty can use Super+V for Paste (keep <Super>m for notifications)
    "org/gnome/shell/keybindings" = {
      toggle-message-tray = [ "<Super>m" ];
    };
  };

  # Declarative default applications (preserves Helium as browser, sets Flathub VLC for video)
  xdg.mimeApps = {
    enable = true;
    defaultApplications = {
      "text/html" = "helium.desktop";
      "x-scheme-handler/http" = "helium.desktop";
      "x-scheme-handler/https" = "helium.desktop";
      "x-scheme-handler/about" = "helium.desktop";
      "x-scheme-handler/unknown" = "helium.desktop";
      "video/mp4" = "org.videolan.VLC.desktop";
      "video/x-matroska" = "org.videolan.VLC.desktop";
      "video/webm" = "org.videolan.VLC.desktop";
      "video/quicktime" = "org.videolan.VLC.desktop";
      "video/x-msvideo" = "org.videolan.VLC.desktop";
      "video/mpeg" = "org.videolan.VLC.desktop";
      "video/ogg" = "org.videolan.VLC.desktop";
    };
  };
  xdg.configFile."mimeapps.list".force = true;
}
