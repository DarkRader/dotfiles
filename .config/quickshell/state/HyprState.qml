// Live Hyprland state tracker (workspaces, windows, fullscreen state, monitor, keyboard layout).
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

Scope {
    id: root

    property string focusedMonitor: ""
    property int activeWorkspaceId: -1
    property var monitors: []
    property var workspaces: []
    property var clients: []
    property string keyboardLayout: "EN"

    function workspacesForMonitor(monName) {
        const target = monName || focusedMonitor;
        const list = workspaces.filter(w => !target || w.monitor === target);
        list.sort((a, b) => a.id - b.id);
        return list;
    }

    readonly property var currentMonitorWorkspaces: workspacesForMonitor(focusedMonitor)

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

    // Create a brand-new workspace at slot `insertBeforeIdx` on `monName` (including strictly
    // between two existing occupied workspaces) and move `address` into it atomically.
    function insertWorkspaceWithWindow(address, insertBeforeIdx, monName) {
        const list = workspacesForMonitor(monName || focusedMonitor);
        if (!address || list.length === 0) return -1;

        const idx = Math.max(0, Math.min(list.length, insertBeforeIdx));

        // If inserting right next to an already-empty workspace slot, reuse it directly
        if (idx === 0 && list[0].windows === 0) {
            moveWindowToWorkspace(address, list[0].id);
            postReorderRefresh.restart();
            return 0;
        }
        if (idx > 0 && idx < list.length && list[idx - 1].windows === 0 && list[idx].windows > 0 && idx === 1) {
            moveWindowToWorkspace(address, list[0].id);
            postReorderRefresh.restart();
            return 0;
        }
        if (idx >= list.length && list[list.length - 1].windows === 0) {
            moveWindowToWorkspace(address, list[list.length - 1].id);
            postReorderRefresh.restart();
            return list.length - 1;
        }
        if (idx < list.length && list[idx].windows === 0) {
            moveWindowToWorkspace(address, list[idx].id);
            postReorderRefresh.restart();
            return idx;
        }

        const usedIds = new Set();
        for (const w of workspaces) {
            if (w && w.id > 0) usedIds.add(w.id);
        }

        const prevId = idx > 0 ? list[idx - 1].id : 0;
        const nextId = list[idx].id;

        // Case 1: There is already a free numeric ID between prevId and nextId
        let gapId = -1;
        for (let cand = prevId + 1; cand < nextId; cand++) {
            if (!usedIds.has(cand)) {
                gapId = cand;
                break;
            }
        }
        if (gapId > 0) {
            const targetMon = monName || focusedMonitor;
            if (targetMon && targetMon !== focusedMonitor) {
                const safeMon = String(targetMon).replace(/[^a-zA-Z0-9._-]/g, "");
                Quickshell.execDetached(["hyprctl", "--batch",
                    "dispatch hl.dsp.window.move({ window = \"address:" + address + "\", workspace = " + gapId + ", follow = false }) ; " +
                    "dispatch hl.dsp.workspace.move({ workspace = " + gapId + ", monitor = \"" + safeMon + "\" })"
                ]);
                scheduleRefresh();
            } else {
                moveWindowToWorkspace(address, gapId);
            }
            postReorderRefresh.restart();
            return idx;
        }

        // Case 2: Consecutive IDs — atomically shift occupied workspaces >= idx up right-to-left
        // to free `nextId`, then move the window into `nextId`.
        const toShift = [];
        for (let i = idx; i < list.length; i++) {
            if (list[i].windows > 0) toShift.push(list[i]);
        }
        if (toShift.length === 0) {
            moveWindowToWorkspace(address, nextId);
            postReorderRefresh.restart();
            return idx;
        }

        let tailFree = toShift[toShift.length - 1].id + 1;
        while (usedIds.has(tailFree)) tailFree++;

        const cmds = [];
        for (let k = toShift.length - 1; k >= 0; k--) {
            const destId = (k === toShift.length - 1) ? tailFree : toShift[k + 1].id;
            cmds.push("dispatch hl.dsp.workspace.change_id({ workspace = " + toShift[k].id + ", id = " + destId + " })");
        }
        cmds.push("dispatch hl.dsp.window.move({ window = \"address:" + address + "\", workspace = " + nextId + ", follow = false })");
        const targetMon2 = monName || focusedMonitor;
        if (targetMon2 && targetMon2 !== focusedMonitor) {
            const safeMon2 = String(targetMon2).replace(/[^a-zA-Z0-9._-]/g, "");
            cmds.push("dispatch hl.dsp.workspace.move({ workspace = " + nextId + ", monitor = \"" + safeMon2 + "\" })");
        }

        Quickshell.execDetached(["hyprctl", "--batch", cmds.join(" ; ")]);
        scheduleRefresh();
        postReorderRefresh.restart();
        return idx;
    }

    function reorderWorkspace(fromIdx, toIdx, monName) {
        const list = workspacesForMonitor(monName || focusedMonitor);
        if (fromIdx < 0 || fromIdx >= list.length) return -1;
        const fromWs = list[fromIdx];
        if (!fromWs || fromWs.windows <= 0) return -1;

        const occupied = [];
        for (let i = 0; i < list.length; i++) {
            if (list[i].windows > 0) occupied.push({ ws: list[i], idx: i });
        }
        if (occupied.length < 2) return -1;

        const srcPos = occupied.findIndex(o => o.ws.id === fromWs.id);
        if (srcPos < 0) return -1;

        let dstPos = 0;
        let bestDist = 1e9;
        for (let i = 0; i < occupied.length; i++) {
            const dist = Math.abs(occupied[i].idx - toIdx);
            if (dist < bestDist) {
                bestDist = dist;
                dstPos = i;
            }
        }
        if (dstPos === srcPos) return -1;

        let maxId = 100;
        for (const w of workspaces) {
            if (w && w.id > maxId) maxId = w.id;
        }
        const tempId = maxId + 100;

        const cmds = [];
        const srcId = occupied[srcPos].ws.id;
        cmds.push("dispatch hl.dsp.workspace.change_id({ workspace = " + srcId + ", id = " + tempId + " })");
        if (srcPos < dstPos) {
            for (let k = srcPos + 1; k <= dstPos; k++) {
                cmds.push("dispatch hl.dsp.workspace.change_id({ workspace = " + occupied[k].ws.id + ", id = " + occupied[k - 1].ws.id + " })");
            }
        } else {
            for (let k = srcPos - 1; k >= dstPos; k--) {
                cmds.push("dispatch hl.dsp.workspace.change_id({ workspace = " + occupied[k].ws.id + ", id = " + occupied[k + 1].ws.id + " })");
            }
        }
        cmds.push("dispatch hl.dsp.workspace.change_id({ workspace = " + tempId + ", id = " + occupied[dstPos].ws.id + " })");

        Quickshell.execDetached(["hyprctl", "--batch", cmds.join(" ; ")]);
        scheduleRefresh();
        postReorderRefresh.restart();
        return occupied[dstPos].idx;
    }

    function moveWorkspaceToMonitor(wsId, targetMonName, follow) {
        if (!wsId || wsId <= 0 || !targetMonName) return;
        const safeMon = String(targetMonName).replace(/[^a-zA-Z0-9._-]/g, "");
        const followLua = follow ? "true" : "false";
        Quickshell.execDetached([
            "hyprctl", "eval",
            "if darkraderWorkspaces then darkraderWorkspaces.moveWorkspaceToMonitor(" + wsId + ", \"" + safeMon + "\", " + followLua + ") end"
        ]);
        scheduleRefresh();
        postReorderRefresh.restart();
    }

    function moveWindowToMonitor(address, targetMonName) {
        if (!address || !targetMonName) return;
        const targetMon = monitors.find(m => m.name === targetMonName);
        if (targetMon && targetMon.activeWorkspaceId > 0) {
            moveWindowToWorkspace(address, targetMon.activeWorkspaceId);
            postReorderRefresh.restart();
            return;
        }
        const list = workspacesForMonitor(targetMonName);
        if (list.length > 0) {
            moveWindowToWorkspace(address, list[0].id);
            postReorderRefresh.restart();
        }
    }

    function swapMonitors() {
        Quickshell.execDetached([
            "hyprctl", "eval",
            "if darkraderWorkspaces then darkraderWorkspaces.swapMonitors() end"
        ]);
        scheduleRefresh();
        postReorderRefresh.restart();
    }

    Timer {
        id: postReorderRefresh
        interval: 160
        onTriggered: root.refreshAll()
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
                    const mapped = list
                        .filter(m => !m.disabled && (!m.mirrorOf || m.mirrorOf === "none"))
                        .map(m => ({
                            name: m.name || "",
                            model: m.model || m.description || "",
                            x: m.x || 0,
                            y: m.y || 0,
                            focused: !!m.focused,
                            activeWorkspaceId: m.activeWorkspace?.id ?? -1,
                        }))
                        .sort((a, b) => (a.x !== b.x ? a.x - b.x : (a.y !== b.y ? a.y - b.y : a.name.localeCompare(b.name))));
                    root.monitors = mapped;
                    const focused = mapped.find(m => m.focused) || mapped[0];
                    if (focused) {
                        root.focusedMonitor = focused.name;
                        root.activeWorkspaceId = focused.activeWorkspaceId;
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
