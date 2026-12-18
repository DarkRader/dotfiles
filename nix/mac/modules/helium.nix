{ config, lib, pkgs, userHome ? "/Users/${config.system.primaryUser}", ... }:
let
  helium = import ../../shared/helium.nix;
  dataDir = "${userHome}/Library/Application Support/net.imput.helium";
  allExtensions = helium.extensions ++ helium.macosExtensions;
in
{
  # macOS-specific Helium browser preferences (required for Vicinae/AppleScript integrations)
  system.defaults.CustomUserPreferences."net.imput.helium" = {
    AllowJavaScriptFromAppleEvents = true;
  };

  system.activationScripts.postActivation.text = ''
    # Configure Helium external extensions and shared settings
    HELIUM_EXT_DIR="${dataDir}/External Extensions"
    mkdir -p "$HELIUM_EXT_DIR"
    rm -f "$HELIUM_EXT_DIR"/*.json
    ${lib.concatMapStringsSep "\n" (extId: ''
      printf '%s\n' '${helium.externalExtensionJson}' > "$HELIUM_EXT_DIR/${extId}.json"
    '') allExtensions}
    chown -R "${config.system.primaryUser}" "${dataDir}/External Extensions" 2>/dev/null || true

    ${helium.mkMergePreferencesScript {
      inherit lib pkgs dataDir;
      owner = config.system.primaryUser;
    }}
  '';
}
