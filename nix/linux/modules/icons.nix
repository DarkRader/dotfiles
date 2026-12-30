{ config, lib, pkgs, ... }:
let
  # Active icon theme (matches nix/mac/personal/theme.nix & nix/icons/themes.json:
  # "apple-dark", "apple", "dark", or "light").
  iconTheme = "apple-dark";

  themesData = builtins.fromJSON (builtins.readFile ../../icons/themes.json);
  t = themesData.${iconTheme};

  # Map Linux Freedesktop icon names -> existing macOS .icns filenames in nix/icons/<theme>/
  icnsMap = {
    "Alacritty"                = "alacritty.icns";
    "helium"                   = "heliumbrowser.icns";
    "com.discordapp.Discord"   = "discord.icns";
    "org.telegram.desktop"     = "telegram.icns";
    "md.obsidian.Obsidian"     = "obsidian.icns";
    "com.ticktick.TickTick"    = "ticktick.icns";
    "dev.zed.Zed"              = "zed.icns";
    "gemini"                   = "gemini.icns";
    "org.gnome.Settings"       = "systemsettings.icns";
    "com.chipichapa.Brevlada"  = "spark.icns";
  };

  # Clean monochrome SVG symbols (24x24 viewBox) for Linux-only apps not yet in nix/icons/.
  # Rendered inside the exact Apple continuous-curvature squircle using themes.json colors.
  svgSymbols = {
    # Files (Nautilus) - clean macOS-inspired folder silhouette
    "org.gnome.Nautilus" = ''
      <path d="M3 6.5A2.5 2.5 0 0 1 5.5 4h4.1c.66 0 1.3.26 1.77.73L12.64 6H18.5A2.5 2.5 0 0 1 21 8.5v9a2.5 2.5 0 0 1-2.5 2.5h-13A2.5 2.5 0 0 1 3 17.5v-11Z"/>
    '';

    # VLC - iconic traffic cone with cutaway stripes
    "org.videolan.VLC" = ''
      <path fill-rule="evenodd" d="M10.4 3.4c.3-.85 1.1-1.4 1.6-1.4s1.3.55 1.6 1.4l3.5 11.6h2.15c.6 0 1.12.42 1.24 1.01l.76 3.74c.14.68-.38 1.25-1.08 1.25H3.83c-.7 0-1.22-.57-1.08-1.25l.76-3.74c.12-.59.64-1.01 1.24-1.01H6.9l3.5-11.6Zm-.8 6.8h4.8l-.65-2.15h-3.5l-.65 2.15Zm-1.35 4.45h7.5l-.65-2.15H8.9l-.65 2.15Z"/>
    '';

    # Stremio - rounded diamond with inner play triangle
    "com.stremio.Stremio" = ''
      <path fill-rule="evenodd" d="M12 1.8a2 2 0 0 1 1.42.59l8.19 8.19a2 2 0 0 1 0 2.84l-8.19 8.19a2 2 0 0 1-2.84 0l-8.19-8.19a2 2 0 0 1 0-2.84l8.19-8.19A2 2 0 0 1 12 1.8ZM10 8.5v7l6-3.5-6-3.5Z"/>
    '';

    # PrusaSlicer - isometric 3D print cube + layer lines
    "com.prusa3d.PrusaSlicer" = ''
      <path fill-rule="evenodd" d="M12 2.2 3.2 7.2v9.6L12 21.8l8.8-5V7.2L12 2.2Zm0 2.3 6.2 3.5L12 11.5 5.8 8 12 4.5Zm-6.8 5.3 5.8 3.3v6.2l-5.8-3.3V9.8Zm7.8 9.5v-6.2l5.8-3.3v6.2L13 19.3Z"/>
    '';

    # PrusaSlicer G-code Viewer (shares the same 3D cube glyph)
    "com.prusa3d.PrusaSlicer.GCodeViewer" = ''
      <path fill-rule="evenodd" d="M12 2.2 3.2 7.2v9.6L12 21.8l8.8-5V7.2L12 2.2Zm0 2.3 6.2 3.5L12 11.5 5.8 8 12 4.5Zm-6.8 5.3 5.8 3.3v6.2l-5.8-3.3V9.8Zm7.8 9.5v-6.2l5.8-3.3v6.2L13 19.3Z"/>
    '';

    # Neovim - geometric N ribbon
    "nvim" = ''
      <path d="M4.5 4.2 8.8 2v20l-4.3-2.5V4.2Zm15 15.6L15.2 22V2l4.3 2.5v15.3ZM9.6 3.5l5.9 9.1v7.9L8.9 10.7 9.6 3.5Z"/>
    '';
  };

  allIconNames = (builtins.attrNames icnsMap) ++ (builtins.attrNames svgSymbols);

  symbolParts = lib.splitString "," t.symbol_color;
  symTop = builtins.elemAt symbolParts 0;
  symBottom = if builtins.length symbolParts > 1 then builtins.elemAt symbolParts 1 else symTop;

  mkSquircleSvg = innerPath: ''
    <svg width="1024" height="1024" viewBox="0 0 1024 1024" xmlns="http://www.w3.org/2000/svg">
      <defs>
        <filter id="sq-shadow" x="-12%" y="-12%" width="128%" height="128%">
          <feDropShadow dx="0" dy="16" stdDeviation="18" flood-color="#000000" flood-opacity="0.22"/>
          <feDropShadow dx="0" dy="4" stdDeviation="6" flood-color="#000000" flood-opacity="0.12"/>
        </filter>
        <filter id="sym-shadow" x="-20%" y="-20%" width="140%" height="140%">
          <feDropShadow dx="0" dy="12" stdDeviation="14" flood-color="#000000" flood-opacity="0.20"/>
        </filter>
        <linearGradient id="bg-grad" x1="0" y1="0" x2="0" y2="1">
          <stop offset="0%" stop-color="${t.bg_top}"/>
          <stop offset="100%" stop-color="${t.bg_bottom}"/>
        </linearGradient>
        <linearGradient id="sym-grad" x1="0" y1="0" x2="0" y2="1">
          <stop offset="0%" stop-color="${symTop}"/>
          <stop offset="100%" stop-color="${symBottom}"/>
        </linearGradient>
      </defs>
      <rect x="96" y="88" width="832" height="832" rx="185"
            fill="url(#bg-grad)"
            ${lib.optionalString t.shadow ''filter="url(#sq-shadow)"''}
            stroke="${t.border}" stroke-width="2"/>
      <g transform="translate(262, 254) scale(20.8333)"
         fill="url(#sym-grad)"
         ${lib.optionalString t.shadow ''filter="url(#sym-shadow)"''}>
        ${innerPath}
      </g>
    </svg>
  '';

  extractIcnsPy = pkgs.writeText "extract-icns.py" ''
    import struct, sys

    src, out256, out128 = sys.argv[1], sys.argv[2], sys.argv[3]
    data = open(src, "rb").read()
    chunks = {}
    pos = 8
    while pos + 8 <= len(data):
        tag = data[pos:pos+4].decode("ascii", "replace")
        sz = struct.unpack(">I", data[pos+4:pos+8])[0]
        if sz < 8 or pos + sz > len(data):
            break
        payload = data[pos+8:pos+sz]
        if payload[:4] == b"\x89PNG":
            chunks[tag] = payload
        pos += sz

    png256 = chunks.get("ic08") or chunks.get("ic13") or chunks.get("ic09") or chunks.get("ic10")
    png128 = chunks.get("ic07") or chunks.get("ic12") or png256
    if not png256:
        raise SystemExit(f"No PNG chunk found in {src}")
    open(out256, "wb").write(png256)
    open(out128, "wb").write(png128)
  '';

  darkraderIconTheme = pkgs.runCommand "darkrader-icons-${iconTheme}" {
    nativeBuildInputs = [ pkgs.python3 pkgs.librsvg ];
  } ''
    mkdir -p "$out/share/icons/DarkRader/256x256/apps" \
             "$out/share/icons/DarkRader/128x128/apps"

    cat > "$out/share/icons/DarkRader/index.theme" <<'EOF'
    [Icon Theme]
    Name=DarkRader
    Comment=Unified Apple-style squircle icons (${iconTheme}) shared with macOS dotfiles
    Inherits=Adwaita,hicolor
    Directories=256x256/apps,128x128/apps

    [256x256/apps]
    Size=256
    Context=Applications
    Type=Scalable
    MinSize=16
    MaxSize=512

    [128x128/apps]
    Size=128
    Context=Applications
    Type=Fixed
    EOF

    ${lib.concatStringsSep "\n" (lib.mapAttrsToList (iconName: icnsFile: ''
      python3 ${extractIcnsPy} \
        ${../../icons}/${iconTheme}/${icnsFile} \
        "$out/share/icons/DarkRader/256x256/apps/${iconName}.png" \
        "$out/share/icons/DarkRader/128x128/apps/${iconName}.png"
    '') icnsMap)}

    ${lib.concatStringsSep "\n" (lib.mapAttrsToList (iconName: sym:
      let svgFile = pkgs.writeText "${iconName}.svg" (mkSquircleSvg sym);
      in ''
        rsvg-convert -w 256 -h 256 ${svgFile} -o "$out/share/icons/DarkRader/256x256/apps/${iconName}.png"
        rsvg-convert -w 128 -h 128 ${svgFile} -o "$out/share/icons/DarkRader/128x128/apps/${iconName}.png"
      ''
    ) svgSymbols)}
  '';
in
{
  # Expose DarkRader as the active Freedesktop icon theme for GTK, GNOME, and Qt/Quickshell
  gtk = {
    enable = true;
    iconTheme = {
      name = "DarkRader";
      package = darkraderIconTheme;
    };
  };

  dconf.settings."org/gnome/desktop/interface" = {
    icon-theme = "DarkRader";
  };

  # Also install DarkRader theme and per-app hicolor overrides in ~/.local/share/icons/
  # so Quickshell, Flatpak launchers, and GTK/Qt apps all resolve the unified icons immediately.
  xdg.dataFile =
    {
      "icons/DarkRader".source = "${darkraderIconTheme}/share/icons/DarkRader";
    }
    // builtins.listToAttrs (map (iconName: {
      name = "icons/hicolor/256x256/apps/${iconName}.png";
      value.source = "${darkraderIconTheme}/share/icons/DarkRader/256x256/apps/${iconName}.png";
    }) allIconNames)
    // builtins.listToAttrs (map (iconName: {
      name = "icons/hicolor/128x128/apps/${iconName}.png";
      value.source = "${darkraderIconTheme}/share/icons/DarkRader/128x128/apps/${iconName}.png";
    }) allIconNames);
}
