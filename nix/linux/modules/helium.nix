{ config, lib, pkgs, ... }:
let
  helium = import ../../shared/helium.nix;
  dataDir = "${config.xdg.configHome}/net.imput.helium";
in
{
  # Wayland flags and managed extension policy source for Helium (installed via rpm-ostree).
  # Linux Chromium reads managed policies from /etc/chromium/policies/managed/ (install via `mise linux:helium`).
  xdg.configFile = {
    "net.imput.helium/helium-flags.conf".text = ''
      --ozone-platform-hint=auto
    '';
    "net.imput.helium/managed-policy.json".text = helium.managedPolicyJson + "\n";
  };

  # Declarative Gemini Chat standalone Helium web-app launcher
  # (icon is provided by the unified DarkRader icon theme in modules/icons.nix)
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
