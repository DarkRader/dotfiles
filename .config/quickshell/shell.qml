// DarkRader Quickshell desktop entrypoint (pure QML + Nix utilities).
import QtQuick
import Quickshell
import Quickshell.Io
import "./components"
import "./state"
import "./panes"

ShellRoot {
    id: root

    property bool barVisible: true
    property string activeOverlay: "" // "", "launcher", "overview", "clipboard", "snippets", "bluetooth", "mixer", "stats", "speedtest", "calendar", "displays", "shortcuts", "notifications", "power"

    onActiveOverlayChanged: {
        snippets.setPaused(activeOverlay === "snippets" || activeOverlay === "launcher");
    }

    readonly property alias clock: systemClock

    function screenByName(name) {
        const list = Quickshell.screens;
        if (!list || list.length === 0) return null;
        if (name) {
            for (let i = 0; i < list.length; i++) {
                if (list[i] && list[i].name === name && list[i].name !== "FALLBACK" && list[i].width > 0) return list[i];
            }
        }
        return null;
    }

    function firstValidScreen() {
        const list = Quickshell.screens;
        if (!list) return null;
        for (let i = 0; i < list.length; i++) {
            if (list[i] && list[i].name && list[i].name !== "FALLBACK" && list[i].width > 0) return list[i];
        }
        return list.length > 0 ? list[0] : null;
    }

    // Main Display (for TopBar, Notifications, OSD) — follows your chosen Main Display in DisplaysPane
    readonly property var primaryScreen: {
        return screenByName(displays.primaryMonitor)
            || screenByName(hypr.focusedMonitor)
            || firstValidScreen();
    }

    // Active Display (for Launcher, Calendar, Displays, Overview, etc.) — opens on whichever screen has focus
    readonly property var activeScreen: {
        return screenByName(hypr.focusedMonitor) || primaryScreen;
    }

    // Detect monitor reconnect / wake-from-sleep output list changes and remap TopBar automatically
    readonly property string screenSignature: {
        const list = Quickshell.screens;
        if (!list) return "";
        const names = [];
        for (let i = 0; i < list.length; i++) {
            if (list[i] && list[i].name) names.push(list[i].name + ":" + list[i].width + "x" + list[i].height);
        }
        return names.join(",");
    }

    property string lastScreenSignature: ""

    onScreenSignatureChanged: {
        const hadPrev = lastScreenSignature !== "";
        lastScreenSignature = screenSignature;
        if (hadPrev && screenSignature && root.barVisible) {
            Qt.callLater(topBar.scheduleRemap);
        }
    }

    function toggleOverlay(name) {
        activeOverlay = activeOverlay === name ? "" : name;
    }

    function closeOverlays() {
        activeOverlay = "";
    }

    function runCommand(cmd) {
        Quickshell.execDetached(cmd);
    }

    function copyText(text) {
        Quickshell.execDetached(["wl-copy", text]);
    }

    function showToast(glyph, label) {
        osd.showToast(glyph, label);
    }

    // Resolve any desktop icon name or Hyprland window class to our unified DarkRader
    // Apple-squircle icon PNG (nix/linux/modules/icons.nix), falling back to Freedesktop theme.
    readonly property string darkraderIconsDir: (Quickshell.env("XDG_DATA_HOME") || (Quickshell.env("HOME") + "/.local/share")) + "/icons/DarkRader/256x256/apps/"
    readonly property var customIconAliases: ({
        "alacritty": "Alacritty",
        "helium": "helium",
        "helium-browser": "helium",
        "heliumbrowser": "helium",
        "discord": "com.discordapp.Discord",
        "com.discordapp.discord": "com.discordapp.Discord",
        "telegram": "org.telegram.desktop",
        "telegramdesktop": "org.telegram.desktop",
        "org.telegram.desktop": "org.telegram.desktop",
        "obsidian": "md.obsidian.Obsidian",
        "md.obsidian.obsidian": "md.obsidian.Obsidian",
        "ticktick": "com.ticktick.TickTick",
        "com.ticktick.ticktick": "com.ticktick.TickTick",
        "zed": "dev.zed.Zed",
        "dev.zed.zed": "dev.zed.Zed",
        "gemini": "gemini",
        "chrome-gemini.google.com__-default": "gemini",
        "org.gnome.settings": "org.gnome.Settings",
        "gnome-control-center": "org.gnome.Settings",
        "com.chipichapa.brevlada": "com.chipichapa.Brevlada",
        "brevlada": "com.chipichapa.Brevlada",
        "org.gnome.nautilus": "org.gnome.Nautilus",
        "nautilus": "org.gnome.Nautilus",
        "vlc": "org.videolan.VLC",
        "org.videolan.vlc": "org.videolan.VLC",
        "stremio": "com.stremio.Stremio",
        "com.stremio.stremio": "com.stremio.Stremio",
        "prusaslicer": "com.prusa3d.PrusaSlicer",
        "prusa-slicer": "com.prusa3d.PrusaSlicer",
        "com.prusa3d.prusaslicer": "com.prusa3d.PrusaSlicer",
        "com.prusa3d.prusaslicer.gcodeviewer": "com.prusa3d.PrusaSlicer.GCodeViewer",
        "nvim": "nvim",
        "neovim": "nvim"
    })

    function resolveAppIcon(nameOrClass) {
        if (!nameOrClass) return "";
        const raw = String(nameOrClass).trim();
        const key = raw.toLowerCase();
        if (customIconAliases[key]) {
            return "file://" + darkraderIconsDir + customIconAliases[key] + ".png";
        }
        const direct = Quickshell.iconPath(raw, true);
        if (direct) return direct;
        const entry = DesktopEntries.heuristicLookup(raw);
        if (entry && entry.icon) {
            const ek = String(entry.icon).trim().toLowerCase();
            if (customIconAliases[ek]) {
                return "file://" + darkraderIconsDir + customIconAliases[ek] + ".png";
            }
            return Quickshell.iconPath(entry.icon, true);
        }
        return "";
    }

    function screenshotRegion() {
        Quickshell.execDetached([
            "sh", "-c",
            "mkdir -p \"$HOME/Pictures/Screenshots\" && " +
            "FILE=\"$HOME/Pictures/Screenshots/shot-$(date +%Y%m%d-%H%M%S).png\" && " +
            "GEOM=\"$(slurp)\" && [ -n \"$GEOM\" ] && " +
            "grim -g \"$GEOM\" - | tee \"$FILE\" | wl-copy && " +
            "notify-send 'Screenshot saved' \"Copied & saved to $(basename \"$FILE\")\""
        ]);
    }

    function screenshotScreen() {
        Quickshell.execDetached([
            "sh", "-c",
            "mkdir -p \"$HOME/Pictures/Screenshots\" && " +
            "FILE=\"$HOME/Pictures/Screenshots/shot-$(date +%Y%m%d-%H%M%S).png\" && " +
            "grim - | tee \"$FILE\" | wl-copy && " +
            "notify-send 'Screenshot saved' \"Copied & saved to $(basename \"$FILE\")\""
        ]);
    }

    function pickColor() {
        Quickshell.execDetached([
            "sh", "-c",
            "COLOR=\"$(hyprpicker -a)\" && [ -n \"$COLOR\" ] && " +
            "notify-send 'Color copied' \"$COLOR\""
        ]);
    }

    // IPC endpoints invoked by Hyprland shortcuts (`quickshell ipc -p ... call shell <fn>`)
    IpcHandler {
        target: "shell"
        function toggleLauncher() { root.toggleOverlay("launcher"); }
        function toggleOverview() { root.toggleOverlay("overview"); }
        function toggleClipboard() { root.toggleOverlay("clipboard"); }
        function toggleSnippets() { root.toggleOverlay("snippets"); }
        function toggleBluetooth() { root.toggleOverlay("bluetooth"); }
        function toggleMixer() { root.toggleOverlay("mixer"); }
        function toggleSpeedtest() { root.toggleOverlay("speedtest"); }
        function toggleCalendar() { root.toggleOverlay("calendar"); }
        function toggleDisplays() { root.toggleOverlay("displays"); }
        function toggleShortcuts() { root.toggleOverlay("shortcuts"); }
        function toggleNotifications() { root.toggleOverlay("notifications"); }
        function togglePower() { root.toggleOverlay("power"); }
        function toggleControlCenter() { topBar.togglePinned(); }
        function toggleBar() {
            root.barVisible = !root.barVisible;
            if (!root.barVisible) {
                topBar.pinnedExpanded = false;
                topBar.hoverExpanded = false;
            }
        }
        function ensureBar() {
            hypr.refreshAll();
            if (root.barVisible) {
                topBar.scheduleRemap();
            }
        }
        function close() { root.closeOverlays(); }

        // Media controls:
        // - Super+Ctrl+N -> top Now Playing card with album art & track info
        // - Play/Pause, Next, Previous, Seek -> bottom Raycast/Vicinae-style compact toast
        function mediaNowPlaying() {
            osd.showNowPlaying(sys.mediaPlaying ? "Now Playing" : "Paused");
        }
        function mediaPlayPause() {
            const wasPlaying = sys.mediaPlaying;
            sys.mediaToggle();
            osd.showToast(wasPlaying ? "󰏤" : "󰐊", wasPlaying ? "Paused" : "Playing");
        }
        function mediaNext() {
            sys.mediaNext();
            osd.showToast("󰒭", "Next Track");
        }
        function mediaPrev() {
            sys.mediaPrev();
            osd.showToast("󰒮", "Previous Track");
        }
        function mediaSeekForward() {
            sys.mediaSeek(10);
            osd.showToast("󰵱", "Forward 10s");
        }
        function mediaSeekBackward() {
            sys.mediaSeek(-10);
            osd.showToast("󰴪", "Rewind 10s");
        }
    }

    Theme { id: theme }
    SystemClock { id: systemClock; precision: SystemClock.Minutes }
    HyprState { id: hypr }
    SystemState { id: sys }
    CalendarState { id: cal }
    DisplayState { id: displays }
    SnippetsState { id: snippets }

    Notifications {
        id: notifs
        shell: root
        theme: theme
    }

    TopBar {
        id: topBar
        shell: root
        theme: theme
        hypr: hypr
        sys: sys
        cal: cal
        notifs: notifs
    }

    Launcher {
        shell: root
        theme: theme
        hypr: hypr
        snippetsState: snippets
    }

    WorkspaceOverview {
        shell: root
        theme: theme
        hypr: hypr
    }

    ClipboardPane {
        shell: root
        theme: theme
    }

    SnippetsPane {
        shell: root
        theme: theme
        snippetsState: snippets
    }

    BluetoothPane {
        shell: root
        theme: theme
    }

    MixerPane {
        shell: root
        theme: theme
        sys: sys
    }

    StatsPane {
        shell: root
        theme: theme
        sys: sys
    }

    SpeedtestPane {
        shell: root
        theme: theme
    }

    CalendarPane {
        shell: root
        theme: theme
        cal: cal
    }

    DisplaysPane {
        shell: root
        theme: theme
        displays: displays
    }

    ShortcutsPane {
        shell: root
        theme: theme
    }

    OsdPopup {
        id: osd
        shell: root
        theme: theme
        sys: sys
    }

    PowerMenu {
        shell: root
        theme: theme
    }
}
