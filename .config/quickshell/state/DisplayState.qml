// Reactive Hyprland multi-display state (monitors, saved primary screen, live apply, Identify flash).
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

QtObject {
    id: disp

    readonly property string scriptPath: (Quickshell.env("HOME") || "") + "/.config/quickshell/scripts/displays.py"

    property bool loading: false
    property bool applying: false
    property string errorText: ""
    property string primaryMonitor: ""
    property string profileKey: ""
    property var monitors: []
    property bool identifyActive: false

    property var _applyCallback: null

    function refresh() {
        if (statusProc.running) return;
        loading = true;
        statusProc.running = true;
    }

    function flashIdentify() {
        identifyActive = true;
        identifyTimer.restart();
    }

    function applyLayout(primary, monList, cb) {
        if (applyProc.running) return;
        applying = true;
        errorText = "";
        _applyCallback = cb || null;
        const payload = JSON.stringify({
            primary: primary,
            monitors: monList,
        });
        applyProc.command = [disp.scriptPath, "apply", "--json", payload];
        applyProc.running = true;
    }

    property var _statusProc: Process {
        id: statusProc
        command: [disp.scriptPath, "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                disp.loading = false;
                const raw = (text || "").trim();
                if (!raw) return;
                try {
                    const data = JSON.parse(raw);
                    if (data && data.ok) {
                        disp.errorText = "";
                        disp.profileKey = data.profileKey || "";
                        disp.primaryMonitor = data.primary || "";
                        disp.monitors = data.monitors || [];
                    } else if (data && data.error) {
                        disp.errorText = data.error;
                    }
                } catch (e) {
                    disp.errorText = "Display parse error: " + e;
                }
            }
        }
    }

    property var _applyProc: Process {
        id: applyProc
        stdout: StdioCollector {
            onStreamFinished: {
                disp.applying = false;
                let res = { ok: false, error: "No response" };
                try {
                    res = JSON.parse((text || "").trim());
                } catch (e) {
                    res = { ok: false, error: "Parse error" };
                }
                if (res && res.ok) {
                    disp.errorText = "";
                    disp.profileKey = res.profileKey || disp.profileKey;
                    disp.primaryMonitor = res.primary || disp.primaryMonitor;
                    disp.monitors = res.monitors || disp.monitors;
                    Quickshell.execDetached([
                        "notify-send", "-a", "Displays",
                        "Display layout applied",
                        "Main display: " + disp.primaryMonitor
                    ]);
                } else {
                    disp.errorText = (res && res.error) ? res.error : "Failed to apply display layout";
                }
                const cb = disp._applyCallback;
                disp._applyCallback = null;
                if (cb) cb(res);
            }
        }
    }

    property var _identifyTimer: Timer {
        id: identifyTimer
        interval: 2600
        repeat: false
        onTriggered: disp.identifyActive = false
    }

    property var _bootTimer: Timer {
        interval: 300
        running: true
        repeat: false
        onTriggered: disp.refresh()
    }

    property var _eventDebounce: Timer {
        id: eventDebounce
        interval: 350
        repeat: false
        onTriggered: disp.refresh()
    }

    property var _hyprConn: Connections {
        target: Hyprland
        function onRawEvent(event) {
            const name = event.name || "";
            if (name === "monitoradded" || name === "monitoraddedv2"
                || name === "monitorremoved" || name === "monitorremovedv2"
                || name === "configreloaded") {
                eventDebounce.restart();
            }
        }
    }
}
