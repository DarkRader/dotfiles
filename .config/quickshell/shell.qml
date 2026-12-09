// ExposedCat-inspired Quickshell desktop entrypoint (pure QML + Nix utilities).
import QtQuick
import Quickshell
import Quickshell.Io

ShellRoot {
    id: root

    property bool barVisible: true
    property string activeOverlay: "" // "", "launcher", "overview", "clipboard", "notifications", "power"

    readonly property alias clock: systemClock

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
        function toggleNotifications() { root.toggleOverlay("notifications"); }
        function togglePower() { root.toggleOverlay("power"); }
        function toggleBar() { root.barVisible = !root.barVisible; }
        function close() { root.closeOverlays(); }
    }

    Theme { id: theme }
    SystemClock { id: systemClock; precision: SystemClock.Minutes }
    HyprState { id: hypr }
    SystemState { id: sys }

    Notifications {
        id: notifs
        shell: root
        theme: theme
    }

    TopBar {
        shell: root
        theme: theme
        hypr: hypr
        sys: sys
        notifs: notifs
    }

    Launcher {
        shell: root
        theme: theme
        hypr: hypr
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

    PowerMenu {
        shell: root
        theme: theme
    }
}
