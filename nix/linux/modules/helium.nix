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

  home.activation.heliumPreferences = lib.hm.dag.entryAfter [ "writeBoundary" ]
    (helium.mkMergePreferencesScript {
      inherit lib pkgs dataDir;
    });
}
