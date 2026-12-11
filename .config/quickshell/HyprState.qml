// Live Hyprland state tracker (workspaces, windows, fullscreen state, monitor, keyboard layout).
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

Scope {
    id: root

    property string focusedMonitor: ""
    property int activeWorkspaceId: -1
    property var workspaces: []
    property var clients: []
    property string keyboardLayout: "EN"

    readonly property var currentMonitorWorkspaces: {
        const list = workspaces.filter(w => !focusedMonitor || w.monitor === focusedMonitor);
        list.sort((a, b) => a.id - b.id);
        return list;
    }

    readonly property var activeWorkspace: {
        return workspaces.find(w => w.id === activeWorkspaceId) || null;
    }

    readonly property bool isFullscreen: !!(activeWorkspace && activeWorkspace.hasFullscreen)

    readonly property var activeWindow: {
        return clients.find(c => c.workspaceId === activeWorkspaceId && c.focused)
            || clients.find(c => c.workspaceId === activeWorkspaceId)
            || null;
    }

    function clientsForWorkspace(wsId) {
        return clients.filter(c => c.workspaceId === wsId);
    }

    function focusWorkspace(wsId) {
        Hyprland.dispatch("hl.dsp.focus({ workspace = " + wsId + " })");
    }

    function focusWindow(address, wsId) {
        if (wsId !== undefined && wsId > 0 && wsId !== activeWorkspaceId) {
            Hyprland.dispatch("hl.dsp.focus({ workspace = " + wsId + " })");
        }
        if (address) {
            Hyprland.dispatch("hl.dsp.focus({ window = \"address:" + address + "\" })");
        }
    }

    function moveWindowToWorkspace(address, wsId) {
        if (!address || wsId === undefined || wsId <= 0) return;
        Hyprland.dispatch("hl.dsp.window.move({ window = \"address:" + address + "\", workspace = " + wsId + ", follow = false })");
        scheduleRefresh();
    }

    function layoutCode(name) {
        const lower = (name || "").toLowerCase();
        if (lower.includes("russian") || lower.startsWith("ru")) return "RU";
        if (lower.includes("english") || lower.startsWith("en") || lower.startsWith("us")) return "EN";
        return (name || "EN").slice(0, 2).toUpperCase();
    }

    function refreshAll() {
        if (!wsProc.running) wsProc.running = true;
        if (!monProc.running) monProc.running = true;
        if (!cliProc.running) cliProc.running = true;
        if (!devProc.running) devProc.running = true;
    }

    function scheduleRefresh() {
        refreshDebounce.restart();
    }

    Timer {
        id: refreshDebounce
        interval: 60
        onTriggered: root.refreshAll()
    }

    Timer {
        interval: 15000
        running: true
        repeat: true
        onTriggered: root.refreshAll()
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            const name = event.name || "";
            if (name === "activelayout") {
                const comma = (event.data || "").indexOf(",");
                if (comma >= 0) {
                    root.keyboardLayout = root.layoutCode(event.data.slice(comma + 1));
                }
                return;
            }
            if ([
                "workspace", "workspacev2", "focusedmon", "focusedmonv2",
                "createworkspace", "createworkspacev2", "destroyworkspace", "destroyworkspacev2",
                "moveworkspace", "moveworkspacev2", "openwindow", "closewindow",
                "movewindow", "movewindowv2", "activewindow", "activewindowv2",
                "windowtitle", "windowtitlev2", "fullscreen", "monitoradded", "monitorremoved",
                "configreloaded"
            ].includes(name)) {
                root.scheduleRefresh();
            }
        }
    }

    Process {
        id: monProc
        command: ["hyprctl", "-j", "monitors"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const list = JSON.parse(text);
                    const focused = list.find(m => m.focused) || list[0];
                    if (focused) {
                        root.focusedMonitor = focused.name || "";
                        root.activeWorkspaceId = focused.activeWorkspace?.id ?? -1;
                    }
                } catch (e) {}
            }
        }
    }

    Process {
        id: wsProc
        command: ["hyprctl", "-j", "workspaces"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const list = JSON.parse(text);
                    root.workspaces = list
                        .filter(w => w.id > 0)
                        .map(w => ({
                            id: w.id,
                            name: w.name || String(w.id),
                            monitor: w.monitor || "",
                            windows: w.windows || 0,
                            hasFullscreen: !!w.hasfullscreen,
                            lastTitle: w.lastwindowtitle || "",
                        }))
                        .sort((a, b) => a.id - b.id);
                } catch (e) {}
            }
        }
    }

    Process {
        id: cliProc
        command: ["hyprctl", "-j", "clients"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const list = JSON.parse(text);
                    root.clients = list
                        .filter(c => c.mapped && !c.hidden && (c.workspace?.id ?? 0) > 0)
                        .map(c => ({
                            address: c.address || "",
                            title: c.title || c.initialTitle || c.class || "Window",
                            appClass: c.class || c.initialClass || "",
                            workspaceId: c.workspace?.id ?? -1,
                            floating: !!c.floating,
                            focused: c.focusHistoryID === 0,
                        }));
                } catch (e) {}
            }
        }
    }

    Process {
        id: devProc
        command: ["hyprctl", "-j", "devices"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const data = JSON.parse(text);
                    const kbs = data.keyboards || [];
                    const mainKb = kbs.find(k => k.main) || kbs[0];
                    if (mainKb && mainKb.active_keymap) {
                        root.keyboardLayout = root.layoutCode(mainKb.active_keymap);
                    }
                } catch (e) {}
            }
        }
    }

    Component.onCompleted: refreshAll()
}
