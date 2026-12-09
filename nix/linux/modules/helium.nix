{ config, lib, pkgs, ... }:
let
  helium = import ../../shared/helium.nix;
  dataDir = "${config.xdg.configHome}/net.imput.helium";
  extFiles = builtins.listToAttrs (map (extId: {
    name = "net.imput.helium/External Extensions/${extId}.json";
    value = {
      text = helium.externalExtensionJson + "\n";
    };
  }) helium.extensions);
in
{
  # Install shared Chrome Web Store extensions and Wayland flags for Helium (installed via rpm-ostree)
  xdg.configFile = extFiles // {
    "net.imput.helium/helium-flags.conf".text = ''
      --ozone-platform-hint=auto
    '';
  };

  # Declarative Gemini Chat icon + standalone Helium web-app launcher
  xdg.dataFile."icons/hicolor/scalable/apps/gemini.svg".text = ''
    <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 128 128">
      <defs>
        <linearGradient id="bg" x1="0%" y1="0%" x2="100%" y2="100%">
          <stop offset="0%" stop-color="#131926"/>
          <stop offset="100%" stop-color="#0b0f17"/>
        </linearGradient>
        <linearGradient id="spark" x1="15%" y1="15%" x2="85%" y2="85%">
          <stop offset="0%" stop-color="#28eaff"/>
          <stop offset="52%" stop-color="#4e8cff"/>
          <stop offset="100%" stop-color="#b784ff"/>
        </linearGradient>
      </defs>
      <rect x="6" y="6" width="116" height="116" rx="28" fill="url(#bg)" stroke="#28eaff" stroke-opacity="0.35" stroke-width="2"/>
      <path d="M64 22 C67 47 81 61 106 64 C81 67 67 81 64 106 C61 81 47 67 22 64 C47 61 61 47 64 22 Z" fill="url(#spark)"/>
    </svg>
  '';

  xdg.desktopEntries.gemini = {
    name = "Gemini";
    genericName = "AI Chat";
    comment = "Google Gemini AI Chat";
    exec = "helium --app=https://gemini.google.com";
    icon = "gemini";
    terminal = false;
    type = "Application";
    categories = [ "Network" "Utility" ];
    settings = {
      StartupNotify = "true";
      StartupWMClass = "chrome-gemini.google.com__-Default";
    };
  };

  home.activation.heliumPreferences = lib.hm.dag.entryAfter [ "writeBoundary" ]
    (helium.mkMergePreferencesScript {
      inherit lib pkgs dataDir;
    });
}
