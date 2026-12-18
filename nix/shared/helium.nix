# Shared Helium browser configuration (extensions and preferences) across macOS and Linux.
rec {
  # Helium strips `prodversion` from extension update requests for privacy, causing
  # direct requests to clients2.google.com to return `status="noupdate"`. Helium's
  # official extension proxy handles anonymized requests and serves signed CRX files.
  extensionUpdateUrl = "https://services.helium.imput.net/ext";

  # Cross-platform Chrome Web Store extension IDs
  extensions = [
    "beakmhbijpdhipnjhnclmhgjlddhidpe" # linkding extension
    "nngceckbapebfimnlniiiahkandclblb" # Bitwarden Password Manager
  ];

  # macOS-only Chrome Web Store extension IDs
  macosExtensions = [
    "pdnojahnhpgmdhjdhgphgdcecehkbhfo" # Open In IINA
  ];

  externalExtensionJson = builtins.toJSON {
    external_update_url = extensionUpdateUrl;
  };

  # Startup pages opened when Helium launches (Chromium policy RestoreOnStartup = 4)
  startupUrls = [
    "http://homepage.homenir.com/"
  ];

  # Chromium managed policy JSON for Linux (/etc/chromium/policies/managed/helium.json)
  # since Linux Chromium ignores per-user External Extensions/ directories and
  # MAC-protects session.restore_on_startup / session.startup_urls in Default/Preferences.
  managedPolicyJson = builtins.toJSON {
    RestoreOnStartup = 4;
    RestoreOnStartupURLs = startupUrls;
    ExtensionSettings = builtins.listToAttrs (map (extId: {
      name = extId;
      value = {
        installation_mode = "normal_installed";
        update_url = extensionUpdateUrl;
      };
    }) extensions);
  };

  # Shared start page (New Tab) wallpaper
  wallpaper = ../wallpapers/moonlit-azure.jpg;

  # Non-sensitive Helium UI, appearance, and browser settings merged into Default/Preferences
  preferences = {
    bookmark_bar = {
      show_on_all_tabs = false;
      show_tab_groups = true;
      visibility_state = 1;
    };
    browser = {
      theme = {
        color_scheme2 = 2; # Dark mode
        color_variant2 = 1;
        is_grayscale2 = false; # Ensure custom user_color2 is not overridden by grayscale
        user_color2 = -16042128; # Custom eyedropper theme color
      };
    };
    extensions = {
      theme = {
        id = "user_color_theme_id";
      };
    };
    helium = {
      browser = {
        centered_location_bar = false;
        layout = 2;
        minimal_location_bar = false;
        rounded_frame = true;
        show_progress_bar = true;
        vertical_right_aligned = false;
        zen_mode = true;
        zen_mode_sidebar_pinned = true;
        zen_mode_top_chrome_pinned = false;
      };
      completed_onboarding = true;
    };
    intl = {
      selected_languages = "en-GB,en-US,en";
    };
    ntp = {
      custom_background_local_to_device = true;
      shortcust_visible = false; # Chromium's exact key spelling (hides New Tab shortcuts)
      shortcuts_auto_removal_disabled = true;
    };
    privacy_sandbox = {
      first_party_sets_enabled = false;
    };
    spellcheck = {
      dictionaries = [ "en-GB" ];
    };
  };

  # Shared shell script to merge declarative preferences into Helium's Default/Preferences when closed
  mkMergePreferencesScript = { lib, pkgs, dataDir, owner ? null }:
    let
      prefsJson = builtins.toJSON preferences;
      chownLine = if owner != null then ''chown -R "${owner}" "${dataDir}/Default" 2>/dev/null || true'' else "";
    in
    ''
      DATA_DIR="${dataDir}"
      mkdir -p "$DATA_DIR/Default"
      if ! cmp -s "${wallpaper}" "$DATA_DIR/Default/background.jpg" 2>/dev/null; then
        install -m 644 "${wallpaper}" "$DATA_DIR/Default/background.jpg"
      fi
      ${pkgs.python3}/bin/python3 - "$DATA_DIR" ${lib.escapeShellArg prefsJson} <<'EOF'
import json
import os
import sys

data_dir = sys.argv[1]
desired = json.loads(sys.argv[2])

lock_path = os.path.join(data_dir, "SingletonLock")
if os.path.islink(lock_path):
    target = os.readlink(lock_path)
    if "-" in target:
        pid_str = target.rsplit("-", 1)[-1]
        if pid_str.isdigit():
            try:
                os.kill(int(pid_str), 0)
                print(
                    f"helium: browser is still running (PID {pid_str}; close all Helium/Gemini windows and re-run), skipping Preferences merge",
                    file=sys.stderr,
                )
                sys.exit(0)
            except OSError:
                pass

prefs_path = os.path.join(data_dir, "Default", "Preferences")
current = {}
if os.path.exists(prefs_path):
    try:
        with open(prefs_path, "r", encoding="utf-8") as f:
            current = json.load(f)
    except Exception as exc:
        print(f"helium: could not parse {prefs_path}: {exc}", file=sys.stderr)
        sys.exit(0)

def deep_merge(dst, src):
    changed = False
    for k, v in src.items():
        if isinstance(v, dict) and isinstance(dst.get(k), dict):
            if deep_merge(dst[k], v):
                changed = True
        elif dst.get(k) != v:
            dst[k] = v
            changed = True
    return changed

if deep_merge(current, desired) or not os.path.exists(prefs_path):
    tmp_path = prefs_path + ".tmp"
    with open(tmp_path, "w", encoding="utf-8") as f:
        json.dump(current, f, ensure_ascii=False, separators=(",", ":"))
    os.replace(tmp_path, prefs_path)
    print(f"helium: merged declarative Preferences into {prefs_path}")
EOF
      ${chownLine}
    '';
}
