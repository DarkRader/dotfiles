// Multi-Monitor Frosted-glass Workspace & Window Overview (Super+Tab).
// Supports:
//  - Shows every connected monitor's workspace strip (single compact strip when 1 display)
//  - Drag-and-drop apps to any workspace or `+` gap on ANY monitor
//  - Drag-and-drop entire workspaces to reorder OR across monitors to move all apps together
//  - Keyboard: Tab/Shift+Tab switch monitor · `o` send app/workspace to other monitor · `s` swap displays
//    `←/→` workspaces · `↑/↓` apps · `Shift+←/→` slide/reorder · `n/Shift+N` new ws · `m` grab & drop
import QtQuick
import Quickshell
import Quickshell.Wayland
import "../components"

PanelWindow {
    id: overview

    required property var shell
    required property var theme
    required property var hypr

    screen: shell.activeScreen
    visible: shell.activeOverlay === "overview"

    anchors { top: true; bottom: true; left: true; right: true }

    color: "transparent"
    WlrLayershell.namespace: "darkrader-overview"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    property string selectedMonitor: ""
    property int selectedIndex: 0
    property int selectedWinIndex: -1

    // Keyboard pick-and-drop state (`m` key): supports moving either an app OR a whole workspace (within or across monitors)
    property string movingKind: ""      // "", "window", "workspace"
    property string movingAddress: ""
    property string movingFromMon: ""
    property int movingWsId: -1
    property int movingWsIndex: -1
    property string movingLabel: ""

    // Mouse drag-and-drop state: supports dragging an app tile OR an entire workspace card across any monitor
    property bool mouseDragging: false
    property string dragKind: ""        // "", "window", "workspace"
    property string dragAddress: ""
    property string dragClass: ""
    property string dragTitle: ""
    property string dragFromMon: ""
    property int dragFromWsId: -1
    property int dragFromWsIndex: -1
    property string dropTargetMon: ""
    property int dropTargetWsIndex: -1
    property int dropInsertIndex: -1
    property real dragStartX: 0
    property real dragStartY: 0
    property real dragGhostX: 0
    property real dragGhostY: 0

    readonly property var displayMonitors: {
        if (hypr.monitors && hypr.monitors.length > 0) return hypr.monitors;
        return [{
            name: hypr.focusedMonitor || "Display",
            model: "",
            focused: true,
            activeWorkspaceId: hypr.activeWorkspaceId,
        }];
    }

    readonly property bool multiMonitor: displayMonitors.length > 1

    function activeMonName() {
        if (selectedMonitor && displayMonitors.some(m => m.name === selectedMonitor)) return selectedMonitor;
        return hypr.focusedMonitor || (displayMonitors.length > 0 ? displayMonitors[0].name : "");
    }

    function otherMonName(fromMon) {
        const mons = displayMonitors;
        if (mons.length < 2) return "";
        const cur = fromMon || activeMonName();
        const idx = mons.findIndex(m => m.name === cur);
        return mons[(idx < 0 ? 0 : idx + 1) % mons.length].name;
    }

    function selectedMonWorkspaces() {
        return hypr.workspacesForMonitor(activeMonName());
    }

    function resetMoveMode() {
        movingKind = "";
        movingAddress = "";
        movingFromMon = "";
        movingWsId = -1;
        movingWsIndex = -1;
        movingLabel = "";
    }

    function resetDrag() {
        mouseDragging = false;
        dragKind = "";
        dragAddress = "";
        dragClass = "";
        dragTitle = "";
        dragFromMon = "";
        dragFromWsId = -1;
        dragFromWsIndex = -1;
        dropTargetMon = "";
        dropTargetWsIndex = -1;
        dropInsertIndex = -1;
    }

    function selectMonitor(monName, preferActiveWs) {
        if (!monName) return;
        selectedMonitor = monName;
        const list = hypr.workspacesForMonitor(monName);
        if (preferActiveWs) {
            const monObj = displayMonitors.find(m => m.name === monName);
            const activeId = monObj ? monObj.activeWorkspaceId : -1;
            const idx = list.findIndex(w => w.id === activeId);
            selectedIndex = idx >= 0 ? idx : 0;
        } else {
            selectedIndex = Math.max(0, Math.min(list.length - 1, selectedIndex));
        }
        selectedWinIndex = -1;
        ensureCardVisible();
    }

    function cycleMonitor(delta) {
        const mons = displayMonitors;
        if (mons.length < 2) return;
        const idx = mons.findIndex(m => m.name === activeMonName());
        const next = mons[(idx < 0 ? 0 : idx + delta + mons.length) % mons.length];
        selectMonitor(next.name, true);
    }

    onVisibleChanged: {
        if (visible) {
            hypr.refreshAll();
            const mon = hypr.focusedMonitor || (displayMonitors.length > 0 ? displayMonitors[0].name : "");
            selectMonitor(mon, true);
            resetMoveMode();
            resetDrag();
            keyScope.forceActiveFocus();
        } else {
            resetMoveMode();
            resetDrag();
        }
    }

    function ensureCardVisible() {
        const monIdx = displayMonitors.findIndex(m => m.name === activeMonName());
        if (monIdx < 0) return;
        const strip = monRepeater.itemAt(monIdx);
        if (!strip || !strip.flick) return;
        const flick = strip.flick;
        const cardW = 244 + 14;
        const targetX = selectedIndex * cardW;
        if (targetX < flick.contentX) flick.contentX = targetX;
        else if (targetX + 244 > flick.contentX + flick.width) {
            flick.contentX = Math.max(0, targetX + 244 - flick.width);
        }
    }

    function occupiedBounds(monName) {
        const list = hypr.workspacesForMonitor(monName || activeMonName());
        let first = -1;
        let last = -1;
        for (let i = 0; i < list.length; i++) {
            if (list[i].windows > 0) {
                if (first < 0) first = i;
                last = i;
            }
        }
        return { first: first, last: last };
    }

    function canReorderWs(monName, wsIndex, delta) {
        const list = hypr.workspacesForMonitor(monName);
        if (wsIndex < 0 || wsIndex >= list.length) return false;
        if (list[wsIndex].windows <= 0) return false;
        const b = occupiedBounds(monName);
        if (b.first < 0 || b.first === b.last) return false;
        return delta < 0 ? wsIndex > b.first : wsIndex < b.last;
    }

    function reorderWorkspaceByDelta(monName, wsIndex, delta) {
        const list = hypr.workspacesForMonitor(monName);
        if (!canReorderWs(monName, wsIndex, delta)) return;
        let target = wsIndex + delta;
        while (target >= 0 && target < list.length && list[target].windows <= 0) {
            target += delta;
        }
        if (target < 0 || target >= list.length) return;
        const newIdx = hypr.reorderWorkspace(wsIndex, target, monName);
        if (newIdx >= 0) {
            selectedMonitor = monName;
            selectedIndex = newIdx;
            selectedWinIndex = -1;
            ensureCardVisible();
        }
    }

    function sendWorkspaceToOtherMonitor(ws, fromMon) {
        if (!ws || ws.windows <= 0) return;
        const target = otherMonName(fromMon);
        if (!target) return;
        hypr.moveWorkspaceToMonitor(ws.id, target, false);
        selectedMonitor = target;
        selectedWinIndex = -1;
    }

    function sendWindowToOtherMonitor(win, fromMon) {
        if (!win || !win.address) return;
        const target = otherMonName(fromMon);
        if (!target) return;
        hypr.moveWindowToMonitor(win.address, target);
        selectedMonitor = target;
        selectedWinIndex = -1;
    }

    function sendSelectedToOtherMonitor() {
        if (!multiMonitor) return;
        const mon = activeMonName();
        const win = selectedWindow();
        if (win) {
            sendWindowToOtherMonitor(win, mon);
            return;
        }
        const ws = selectedMonWorkspaces()[selectedIndex];
        if (ws && ws.windows > 0) {
            sendWorkspaceToOtherMonitor(ws, mon);
        }
    }

    function updateDragTargetAtRootPoint(rx, ry) {
        const mons = displayMonitors;
        for (let mIdx = 0; mIdx < mons.length; mIdx++) {
            const strip = monRepeater.itemAt(mIdx);
            if (!strip || !strip.flick) continue;
            const flick = strip.flick;
            const flickPt = overview.contentItem.mapToItem(flick, rx, ry);
            if (flickPt.y < -18 || flickPt.y > flick.height + 18) continue;

            const monName = mons[mIdx].name;
            const list = hypr.workspacesForMonitor(monName);
            if (list.length <= 0) continue;

            // Gentle horizontal auto-scroll near strip edges
            const maxScroll = Math.max(0, flick.contentWidth - flick.width);
            if (maxScroll > 0) {
                if (flickPt.x < 44) flick.contentX = Math.max(0, flick.contentX - 18);
                else if (flickPt.x > flick.width - 44) flick.contentX = Math.min(maxScroll, flick.contentX + 18);
            }

            const contentX = flickPt.x + flick.contentX;
            const step = 244 + 14;

            // Dragging a workspace onto a DIFFERENT monitor: whole target strip accepts it
            if (dragKind === "workspace" && monName !== dragFromMon) {
                dropTargetMon = monName;
                dropTargetWsIndex = -1;
                dropInsertIndex = -1;
                return;
            }

            if (contentX < -16 || contentX > strip.rowWidth + 16) continue;

            // Dragging an app tile: check `+` gap between two adjacent occupied cards on this monitor
            if (dragKind === "window") {
                for (let i = 1; i < list.length; i++) {
                    if (list[i - 1].windows > 0 && list[i].windows > 0) {
                        const boundaryX = i * step - 7;
                        if (Math.abs(contentX - boundaryX) <= 34) {
                            dropTargetMon = monName;
                            dropInsertIndex = i;
                            dropTargetWsIndex = -1;
                            return;
                        }
                    }
                }
            }

            dropTargetMon = monName;
            dropInsertIndex = -1;
            let idx = Math.floor(Math.max(0, contentX) / step);
            idx = Math.max(0, Math.min(list.length - 1, idx));

            if (dragKind === "workspace") {
                const b = occupiedBounds(monName);
                if (b.first >= 0) idx = Math.max(b.first, Math.min(b.last, idx));
            }
            dropTargetWsIndex = idx;
            return;
        }

        dropTargetMon = "";
        dropTargetWsIndex = -1;
        dropInsertIndex = -1;
    }

    function finishMouseDrop() {
        const kind = dragKind;
        const addr = dragAddress;
        const fromMon = dragFromMon;
        const fromWsId = dragFromWsId;
        const fromIdx = dragFromWsIndex;
        const toMon = dropTargetMon;
        const toIdx = dropTargetWsIndex;
        const insertIdx = dropInsertIndex;
        resetDrag();

        if (!toMon) return;

        // 1. App dropped into `+` gap on any monitor -> create new workspace there
        if (kind === "window" && addr && insertIdx >= 0) {
            const createdIdx = hypr.insertWorkspaceWithWindow(addr, insertIdx, toMon);
            if (createdIdx >= 0) {
                selectedMonitor = toMon;
                selectedIndex = createdIdx;
                selectedWinIndex = 0;
                ensureCardVisible();
            }
            return;
        }

        // 2. Workspace dragged to a DIFFERENT monitor -> move entire workspace + all apps there
        if (kind === "workspace" && toMon !== fromMon && fromWsId > 0) {
            hypr.moveWorkspaceToMonitor(fromWsId, toMon, false);
            selectedMonitor = toMon;
            selectedWinIndex = -1;
            return;
        }

        // 3. Same-monitor workspace reorder
        if (kind === "workspace" && toMon === fromMon) {
            if (toIdx < 0 || toIdx === fromIdx) return;
            const newIdx = hypr.reorderWorkspace(fromIdx, toIdx, toMon);
            if (newIdx >= 0) {
                selectedMonitor = toMon;
                selectedIndex = newIdx;
                selectedWinIndex = -1;
                ensureCardVisible();
            }
            return;
        }

        // 4. App dropped onto a workspace card (same or different monitor)
        if (kind === "window" && addr && toIdx >= 0) {
            if (toMon === fromMon && toIdx === fromIdx) return;
            const dest = hypr.workspacesForMonitor(toMon)[toIdx];
            if (!dest) return;
            hypr.moveWindowToWorkspace(addr, dest.id);
            selectedMonitor = toMon;
            selectedIndex = toIdx;
            selectedWinIndex = 0;
            ensureCardVisible();
        }
    }

    function currentWsClients() {
        const ws = selectedMonWorkspaces()[selectedIndex];
        return ws ? hypr.clientsForWorkspace(ws.id) : [];
    }

    function selectedWindow() {
        const clients = currentWsClients();
        if (selectedWinIndex >= 0 && selectedWinIndex < clients.length) return clients[selectedWinIndex];
        return null;
    }

    function selectedOrFirstWindow() {
        const win = selectedWindow();
        if (win) return win;
        const clients = currentWsClients();
        if (clients.length <= 0) return null;
        return clients.find(c => c.focused) || clients[0];
    }

    function insertNewWorkspaceForApp(before) {
        let addr = "";
        let targetMon = activeMonName();
        let anchorIdx = selectedIndex;
        if (movingKind === "window" && movingAddress) {
            addr = movingAddress;
            resetMoveMode();
        } else {
            const win = selectedOrFirstWindow();
            if (!win) return;
            addr = win.address;
        }
        const insertIdx = before ? anchorIdx : (anchorIdx + 1);
        const createdIdx = hypr.insertWorkspaceWithWindow(addr, insertIdx, targetMon);
        if (createdIdx >= 0) {
            selectedMonitor = targetMon;
            selectedIndex = createdIdx;
            selectedWinIndex = 0;
            ensureCardVisible();
        }
    }

    function stepWorkspace(delta) {
        const list = selectedMonWorkspaces();
        if (list.length <= 0) return;
        selectedIndex = (selectedIndex + delta + list.length) % list.length;
        if (!movingKind) selectedWinIndex = -1;
        ensureCardVisible();
    }

    function stepWindow(delta) {
        if (movingKind) return;
        const clients = currentWsClients();
        if (clients.length <= 0) { selectedWinIndex = -1; return; }
        if (selectedWinIndex < 0) selectedWinIndex = delta > 0 ? 0 : clients.length - 1;
        else selectedWinIndex = (selectedWinIndex + delta + clients.length) % clients.length;
    }

    function toggleMoveMode() {
        if (movingKind) {
            resetMoveMode();
            return;
        }
        const mon = activeMonName();
        const list = selectedMonWorkspaces();
        const ws = list[selectedIndex];
        if (!ws) return;

        const win = selectedWindow();
        if (win) {
            movingKind = "window";
            movingAddress = win.address;
            movingFromMon = mon;
            movingWsId = ws.id;
            movingWsIndex = selectedIndex;
            movingLabel = (win.appClass || win.title || "App") + " (Tab for other screen)";
            return;
        }

        if (ws.windows > 0 && (multiMonitor || canReorderWs(mon, selectedIndex, -1) || canReorderWs(mon, selectedIndex, 1))) {
            movingKind = "workspace";
            movingAddress = "";
            movingFromMon = mon;
            movingWsId = ws.id;
            movingWsIndex = selectedIndex;
            movingLabel = "Workspace " + (selectedIndex + 1) + " (" + ws.windows + (ws.windows === 1 ? " app)" : " apps)");
            return;
        }

        const first = selectedOrFirstWindow();
        if (first) {
            movingKind = "window";
            movingAddress = first.address;
            movingFromMon = mon;
            movingWsId = ws.id;
            movingWsIndex = selectedIndex;
            movingLabel = first.appClass || first.title || "App";
        }
    }

    function dropMovingItem(targetIdx, targetMonOverride) {
        const targetMon = targetMonOverride || activeMonName();
        const list = hypr.workspacesForMonitor(targetMon);
        if (movingKind === "workspace") {
            const fromMon = movingFromMon;
            const wsId = movingWsId;
            const fromIdx = movingWsIndex;
            resetMoveMode();
            if (targetMon !== fromMon && wsId > 0) {
                hypr.moveWorkspaceToMonitor(wsId, targetMon, false);
                selectedMonitor = targetMon;
                selectedWinIndex = -1;
            } else if (targetIdx >= 0 && targetIdx !== fromIdx) {
                const newIdx = hypr.reorderWorkspace(fromIdx, targetIdx, targetMon);
                if (newIdx >= 0) {
                    selectedMonitor = targetMon;
                    selectedIndex = newIdx;
                    selectedWinIndex = -1;
                    ensureCardVisible();
                }
            }
            return;
        }

        if (movingKind === "window") {
            const addr = movingAddress;
            resetMoveMode();
            const dest = list[targetIdx];
            if (!addr || !dest) return;
            hypr.moveWindowToWorkspace(addr, dest.id);
            selectedMonitor = targetMon;
            selectedIndex = targetIdx;
            selectedWinIndex = 0;
            ensureCardVisible();
        }
    }

    function moveWindowByDelta(monName, win, wsIdx, delta) {
        if (!win || !win.address) return;
        const list = hypr.workspacesForMonitor(monName);
        const destIdx = wsIdx + delta;
        if (destIdx < 0 || destIdx >= list.length) return;
        const dest = list[destIdx];
        if (!dest) return;
        hypr.moveWindowToWorkspace(win.address, dest.id);
        selectedMonitor = monName;
        selectedIndex = destIdx;
        selectedWinIndex = 0;
        ensureCardVisible();
    }

    function jumpToSelected() {
        const win = selectedWindow();
        if (win) {
            shell.closeOverlays();
            hypr.focusWindow(win.address, win.workspaceId);
            return;
        }
        const ws = selectedMonWorkspaces()[selectedIndex];
        if (ws) {
            shell.closeOverlays();
            hypr.focusWorkspace(ws.id);
        }
    }

    Rectangle {
        anchors.fill: parent
        color: overview.theme.backdropStrong
        MouseArea {
            anchors.fill: parent
            onClicked: overview.shell.closeOverlays()
        }
    }

    Item {
        id: keyScope
        anchors.fill: parent
        focus: true

        Keys.onTabPressed: event => {
            if (overview.multiMonitor) {
                overview.cycleMonitor(1);
                event.accepted = true;
            }
        }
        Keys.onBacktabPressed: event => {
            if (overview.multiMonitor) {
                overview.cycleMonitor(-1);
                event.accepted = true;
            }
        }

        Keys.onEscapePressed: {
            if (overview.mouseDragging) overview.resetDrag();
            else if (overview.movingKind) overview.resetMoveMode();
            else if (overview.selectedWinIndex >= 0) overview.selectedWinIndex = -1;
            else overview.shell.closeOverlays();
        }
        Keys.onReturnPressed: {
            if (overview.movingKind) overview.dropMovingItem(overview.selectedIndex);
            else overview.jumpToSelected();
        }
        Keys.onEnterPressed: {
            if (overview.movingKind) overview.dropMovingItem(overview.selectedIndex);
            else overview.jumpToSelected();
        }
        Keys.onPressed: event => {
            const list = overview.selectedMonWorkspaces();
            const n = list.length;
            const mon = overview.activeMonName();
            const shift = !!(event.modifiers & Qt.ShiftModifier);
            const ctrl = !!(event.modifiers & Qt.ControlModifier);

            if (event.key === Qt.Key_Tab) {
                if (overview.multiMonitor) overview.cycleMonitor(shift ? -1 : 1);
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_Backtab) {
                if (overview.multiMonitor) overview.cycleMonitor(-1);
                event.accepted = true;
                return;
            }

            // `o`: send selected app or entire selected workspace straight to the other monitor
            if (event.key === Qt.Key_O && overview.multiMonitor && !overview.movingKind) {
                overview.sendSelectedToOtherMonitor();
                event.accepted = true;
                return;
            }

            // `s`: swap active workspaces between monitors
            if (event.key === Qt.Key_S && overview.multiMonitor && !overview.movingKind) {
                overview.hypr.swapMonitors();
                event.accepted = true;
                return;
            }

            // `n` / `Shift+N`: create a new workspace right / left and move the app there
            if (event.key === Qt.Key_N) {
                overview.insertNewWorkspaceForApp(shift);
                event.accepted = true;
                return;
            }

            if ((event.key === Qt.Key_Right || event.key === Qt.Key_L) && shift && !overview.movingKind) {
                if (ctrl || overview.selectedWinIndex < 0) overview.reorderWorkspaceByDelta(mon, overview.selectedIndex, 1);
                else overview.moveWindowByDelta(mon, overview.selectedOrFirstWindow(), overview.selectedIndex, 1);
                event.accepted = true;
            } else if ((event.key === Qt.Key_Left || event.key === Qt.Key_H) && shift && !overview.movingKind) {
                if (ctrl || overview.selectedWinIndex < 0) overview.reorderWorkspaceByDelta(mon, overview.selectedIndex, -1);
                else overview.moveWindowByDelta(mon, overview.selectedOrFirstWindow(), overview.selectedIndex, -1);
                event.accepted = true;
            } else if (event.key === Qt.Key_Right || event.key === Qt.Key_L) {
                overview.stepWorkspace(1);
                event.accepted = true;
            } else if (event.key === Qt.Key_Left || event.key === Qt.Key_H) {
                overview.stepWorkspace(-1);
                event.accepted = true;
            } else if (event.key === Qt.Key_Down || event.key === Qt.Key_J) {
                overview.stepWindow(1);
                event.accepted = true;
            } else if (event.key === Qt.Key_Up || event.key === Qt.Key_K) {
                overview.stepWindow(-1);
                event.accepted = true;
            } else if (event.key === Qt.Key_M) {
                overview.toggleMoveMode();
                event.accepted = true;
            } else if (event.key === Qt.Key_Space) {
                if (overview.movingKind) overview.dropMovingItem(overview.selectedIndex);
                else overview.jumpToSelected();
                event.accepted = true;
            } else if (event.key >= Qt.Key_1 && event.key <= Qt.Key_9) {
                const idx = event.key - Qt.Key_1;
                if (overview.movingKind) {
                    overview.dropMovingItem(idx);
                } else if (idx < n) {
                    overview.selectedIndex = idx;
                    overview.selectedWinIndex = -1;
                    overview.jumpToSelected();
                }
                event.accepted = true;
            }
        }
    }

    // Compute natural card width from widest monitor strip
    readonly property int widestStripWidth: {
        let maxW = 640;
        const mons = displayMonitors;
        const pad = multiMonitor ? 64 : 44;
        for (let i = 0; i < mons.length; i++) {
            const count = hypr.workspacesForMonitor(mons[i].name).length;
            const w = count * 244 + Math.max(0, count - 1) * 14 + pad;
            if (w > maxW) maxW = w;
        }
        return maxW;
    }

    GlassCard {
        theme: overview.theme
        highlighted: true
        anchors.centerIn: parent
        width: Math.min(parent.width - 64, overview.widestStripWidth)
        height: Math.min(parent.height - 64, overview.multiMonitor
            ? (76 + overview.displayMonitors.length * 256)
            : 344)

        MouseArea { anchors.fill: parent }

        Column {
            anchors.fill: parent
            anchors.margins: 20
            spacing: 12

            // --- Top Overview Header ---
            Item {
                width: parent.width
                height: 26

                Row {
                    anchors.left: parent.left
                    anchors.right: headerRightRow.left
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 12

                    Text {
                        text: overview.mouseDragging
                            ? (overview.dropInsertIndex >= 0
                                ? ("New workspace on " + overview.dropTargetMon)
                                : (overview.dragKind === "workspace" && overview.dropTargetMon && overview.dropTargetMon !== overview.dragFromMon)
                                    ? ("Move " + overview.dragClass + " → " + overview.dropTargetMon)
                                    : overview.dragKind === "workspace"
                                        ? ("Moving " + overview.dragClass)
                                        : ("Drop " + (overview.dragClass || "window") + (overview.dropTargetMon ? (" on " + overview.dropTargetMon) : "")))
                            : overview.movingKind
                                ? ("Moving: " + overview.movingLabel)
                                : (overview.multiMonitor
                                    ? ("Workspaces  ·  " + overview.displayMonitors.length + " Displays")
                                    : ("Workspaces  ·  " + overview.activeMonName()))
                        font.family: overview.theme.fontFamily
                        font.pixelSize: overview.theme.titleSize
                        font.weight: Font.DemiBold
                        color: (overview.mouseDragging && (overview.dropInsertIndex >= 0 || overview.dragKind === "workspace"))
                            ? overview.theme.accent
                            : (overview.mouseDragging || overview.movingKind)
                                ? overview.theme.purple
                                : overview.theme.text
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        elide: Text.ElideRight
                        text: overview.mouseDragging
                            ? (overview.dropInsertIndex >= 0
                                ? "Release to create a new workspace here"
                                : overview.dragKind === "workspace"
                                    ? "Drop on another monitor to move, or on a card to reorder"
                                    : "Drop on any monitor's card, or between cards for a new workspace")
                            : overview.movingKind
                                ? "Tab switch monitor · ←/→ / 1-9 · Enter drop · Esc cancel"
                                : overview.multiMonitor
                                    ? "Tab display · o send to other screen · s swap · Drag apps/workspaces across screens"
                                    : "Drag app/ws (or between cards) · Shift+←/→ move · ↑/↓ app · n new ws"
                        font.family: overview.theme.fontFamily
                        font.pixelSize: overview.theme.smallSize
                        color: (overview.mouseDragging || overview.movingKind)
                            ? overview.theme.accentInk : overview.theme.secondary
                    }
                }

                // Right quick actions when 2+ monitors are active
                Row {
                    id: headerRightRow
                    visible: overview.multiMonitor
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6

                    Rectangle {
                        width: swapTxt.implicitWidth + 16; height: 24; radius: 12
                        color: swapBtnMa.containsMouse ? overview.theme.accentFillHover : overview.theme.buttonBg
                        border.width: 1
                        border.color: swapBtnMa.containsMouse ? overview.theme.accent : overview.theme.rimBorder
                        Text {
                            id: swapTxt; anchors.centerIn: parent
                            text: "⇄ Swap Screens"
                            font.family: overview.theme.fontFamily; font.pixelSize: 11
                            color: overview.theme.text
                        }
                        MouseArea {
                            id: swapBtnMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: overview.hypr.swapMonitors()
                        }
                    }
                }
            }

            // --- Per-Monitor Workspace Strips ---
            Flickable {
                id: stripsFlick
                width: parent.width
                height: parent.height - 38
                contentWidth: width
                contentHeight: stripsCol.implicitHeight
                clip: true
                interactive: !overview.mouseDragging && contentHeight > height

                Column {
                    id: stripsCol
                    width: stripsFlick.width
                    spacing: 12

                    Repeater {
                        id: monRepeater
                        model: overview.displayMonitors

                        Rectangle {
                            id: monStrip
                            required property var modelData
                            required property int index

                            readonly property string monName: modelData.name
                            readonly property var monWorkspaces: overview.hypr.workspacesForMonitor(monName)
                            readonly property bool isMonSelected: monName === overview.activeMonName()
                            readonly property bool isMonDropTarget: overview.mouseDragging
                                && overview.dragKind === "workspace"
                                && overview.dropTargetMon === monName
                                && overview.dragFromMon !== monName
                            readonly property alias flick: stripFlick
                            readonly property real rowWidth: stripCardsRow.implicitWidth

                            width: stripsCol.width
                            height: overview.multiMonitor ? 244 : stripsFlick.height
                            radius: overview.multiMonitor ? 18 : 0
                            color: isMonDropTarget
                                ? overview.theme.accentFill
                                : overview.multiMonitor
                                    ? (isMonSelected ? Qt.rgba(0.08, 0.14, 0.19, 0.55) : Qt.rgba(0.04, 0.07, 0.10, 0.40))
                                    : "transparent"
                            border.width: overview.multiMonitor ? (isMonDropTarget || isMonSelected ? 1.5 : 1) : 0
                            border.color: isMonDropTarget
                                ? overview.theme.accent
                                : isMonSelected ? overview.theme.accentBorder : overview.theme.rimBorder

                            Column {
                                anchors.fill: parent
                                anchors.margins: overview.multiMonitor ? 10 : 0
                                spacing: 8

                                // Monitor Strip Header (shown when 2+ monitors connected)
                                Item {
                                    visible: overview.multiMonitor
                                    width: parent.width
                                    height: 22

                                    Row {
                                        anchors.left: parent.left
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 8

                                        Text {
                                            text: "󰍹"
                                            font.family: overview.theme.monoFamily
                                            font.pixelSize: 13
                                            color: monStrip.isMonSelected ? overview.theme.accent : overview.theme.muted
                                        }

                                        Text {
                                            text: monStrip.monName + (modelData.model ? ("  ·  " + modelData.model) : "")
                                            font.family: overview.theme.fontFamily
                                            font.pixelSize: 12
                                            font.weight: monStrip.isMonSelected ? Font.DemiBold : Font.Normal
                                            color: monStrip.isMonSelected ? overview.theme.text : overview.theme.secondary
                                        }

                                        Rectangle {
                                            visible: monStrip.monName === overview.hypr.focusedMonitor
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: focTxt.implicitWidth + 12; height: 18; radius: 9
                                            color: overview.theme.accentFill
                                            Text {
                                                id: focTxt; anchors.centerIn: parent; text: "Focused"
                                                font.family: overview.theme.monoFamily; font.pixelSize: 9; color: overview.theme.accentInk
                                            }
                                        }
                                    }

                                    Text {
                                        visible: monStrip.isMonDropTarget
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "Drop to move " + overview.dragClass + " to " + monStrip.monName
                                        font.family: overview.theme.monoFamily
                                        font.pixelSize: 11
                                        font.bold: true
                                        color: overview.theme.accentInk
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: overview.selectMonitor(monStrip.monName, true)
                                    }
                                }

                                // Horizontal Flickable of Workspace Cards for this Monitor
                                Flickable {
                                    id: stripFlick
                                    width: parent.width
                                    height: parent.height - (overview.multiMonitor ? 30 : 0)
                                    contentWidth: stripCardsRow.implicitWidth
                                    contentHeight: height
                                    interactive: !overview.mouseDragging
                                    clip: true

                                    Row {
                                        id: stripCardsRow
                                        height: parent.height
                                        spacing: 14

                                        Repeater {
                                            model: monStrip.monWorkspaces

                                            Rectangle {
                                                id: wsCard
                                                required property var modelData
                                                required property int index

                                                readonly property bool isActive: modelData.id === monStrip.modelData.activeWorkspaceId
                                                readonly property bool isSelected: monStrip.isMonSelected && index === overview.selectedIndex
                                                readonly property bool isOccupied: modelData.windows > 0
                                                readonly property bool isWsBeingDragged: overview.mouseDragging
                                                    && overview.dragKind === "workspace"
                                                    && overview.dragFromMon === monStrip.monName
                                                    && overview.dragFromWsIndex === index
                                                readonly property bool isWsMovingKbd: overview.movingKind === "workspace"
                                                    && overview.movingFromMon === monStrip.monName
                                                    && overview.movingWsIndex === index
                                                readonly property bool isDropTarget: overview.mouseDragging
                                                    && overview.dropInsertIndex < 0
                                                    && overview.dropTargetMon === monStrip.monName
                                                    && overview.dropTargetWsIndex === index
                                                    && !(overview.dragFromMon === monStrip.monName && overview.dragFromWsIndex === index)
                                                readonly property bool canMoveLeft: overview.canReorderWs(monStrip.monName, index, -1)
                                                readonly property bool canMoveRight: overview.canReorderWs(monStrip.monName, index, 1)
                                                readonly property bool canSendOther: overview.multiMonitor && isOccupied
                                                readonly property bool showWsArrows: !overview.mouseDragging && !overview.movingKind
                                                    && isOccupied && (canMoveLeft || canMoveRight || canSendOther)
                                                    && (cardMa.containsMouse || wsLeftMa.containsMouse || wsRightMa.containsMouse || wsMonMa.containsMouse
                                                        || (isSelected && overview.selectedWinIndex < 0))
                                                readonly property var wsClients: overview.hypr.clientsForWorkspace(modelData.id)

                                                width: 244
                                                height: stripCardsRow.height
                                                radius: overview.theme.tileRadius
                                                opacity: isWsBeingDragged ? 0.32 : 1.0
                                                color: isDropTarget
                                                    ? (overview.dragKind === "workspace" ? overview.theme.accentFill : overview.theme.purpleFill)
                                                    : isWsMovingKbd
                                                        ? overview.theme.purpleFill
                                                        : isSelected
                                                            ? (overview.movingKind ? overview.theme.purpleFill : overview.theme.selectedTop)
                                                            : overview.theme.controlBg
                                                border.width: isDropTarget || isWsMovingKbd || isActive || isSelected ? 2 : 1
                                                border.color: isDropTarget
                                                    ? (overview.dragKind === "workspace" ? overview.theme.accent : overview.theme.purple)
                                                    : (isWsMovingKbd || (overview.movingKind && isSelected))
                                                        ? overview.theme.purple
                                                        : isActive
                                                            ? overview.theme.accent
                                                            : isSelected
                                                                ? overview.theme.accentBorder
                                                                : overview.theme.rimBorder

                                                // Drag workspace card (header or background) to reorder OR move across monitors
                                                MouseArea {
                                                    id: cardMa
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    preventStealing: overview.mouseDragging || (pressed && wsCard.isOccupied)
                                                    cursorShape: overview.mouseDragging
                                                        ? Qt.ClosedHandCursor
                                                        : wsCard.isOccupied ? Qt.OpenHandCursor : Qt.PointingHandCursor
                                                    onEntered: {
                                                        if (!overview.mouseDragging) {
                                                            overview.selectedMonitor = monStrip.monName;
                                                            overview.selectedIndex = index;
                                                        }
                                                    }
                                                    onPressed: mouse => {
                                                        if (overview.movingKind || !wsCard.isOccupied) return;
                                                        const b = overview.occupiedBounds(monStrip.monName);
                                                        if (!overview.multiMonitor && (b.first < 0 || b.first === b.last)) return;
                                                        const pt = mapToItem(overview.contentItem, mouse.x, mouse.y);
                                                        overview.dragStartX = pt.x;
                                                        overview.dragStartY = pt.y;
                                                        overview.dragGhostX = pt.x;
                                                        overview.dragGhostY = pt.y;
                                                        overview.dragKind = "workspace";
                                                        overview.dragAddress = "";
                                                        overview.dragClass = "Workspace " + (index + 1);
                                                        overview.dragTitle = modelData.windows + (modelData.windows === 1 ? " app" : " apps");
                                                        overview.dragFromMon = monStrip.monName;
                                                        overview.dragFromWsId = modelData.id;
                                                        overview.dragFromWsIndex = index;
                                                        overview.dropTargetMon = monStrip.monName;
                                                        overview.dropTargetWsIndex = index;
                                                        overview.dropInsertIndex = -1;
                                                    }
                                                    onPositionChanged: mouse => {
                                                        if (!pressed || overview.dragKind !== "workspace") return;
                                                        const pt = mapToItem(overview.contentItem, mouse.x, mouse.y);
                                                        if (!overview.mouseDragging
                                                            && (Math.abs(pt.x - overview.dragStartX) > 6 || Math.abs(pt.y - overview.dragStartY) > 6)) {
                                                            overview.mouseDragging = true;
                                                        }
                                                        if (overview.mouseDragging) {
                                                            overview.dragGhostX = pt.x;
                                                            overview.dragGhostY = pt.y;
                                                            overview.updateDragTargetAtRootPoint(pt.x, pt.y);
                                                        }
                                                    }
                                                    onReleased: {
                                                        if (overview.mouseDragging && overview.dragKind === "workspace") {
                                                            overview.finishMouseDrop();
                                                        } else {
                                                            overview.resetDrag();
                                                            if (overview.movingKind) {
                                                                overview.dropMovingItem(index, monStrip.monName);
                                                            } else {
                                                                overview.shell.closeOverlays();
                                                                overview.hypr.focusWorkspace(modelData.id);
                                                            }
                                                        }
                                                    }
                                                    onCanceled: overview.resetDrag()
                                                }

                                                Column {
                                                    anchors.fill: parent
                                                    anchors.margins: 12
                                                    spacing: 6

                                                    Item {
                                                        width: parent.width
                                                        height: 24

                                                        Row {
                                                            anchors.left: parent.left
                                                            anchors.verticalCenter: parent.verticalCenter
                                                            spacing: 8

                                                            Rectangle {
                                                                width: 24; height: 24; radius: 12
                                                                color: wsCard.isDropTarget
                                                                    ? (overview.dragKind === "workspace" ? overview.theme.accent : overview.theme.purple)
                                                                    : wsCard.isActive ? overview.theme.accent : overview.theme.buttonBg

                                                                Text {
                                                                    anchors.centerIn: parent
                                                                    text: String(index + 1)
                                                                    font.family: overview.theme.monoFamily
                                                                    font.pixelSize: overview.theme.smallSize
                                                                    font.bold: true
                                                                    color: (wsCard.isDropTarget || wsCard.isActive)
                                                                        ? overview.theme.inkOnAccent : overview.theme.text
                                                                }
                                                            }

                                                            Text {
                                                                anchors.verticalCenter: parent.verticalCenter
                                                                text: wsCard.wsClients.length === 0
                                                                    ? "New / Empty"
                                                                    : wsCard.wsClients.length + (wsCard.wsClients.length === 1 ? " window" : " windows")
                                                                font.family: overview.theme.fontFamily
                                                                font.pixelSize: overview.theme.smallSize
                                                                color: wsCard.isActive ? overview.theme.accentInk : overview.theme.secondary
                                                            }
                                                        }

                                                        Rectangle {
                                                            visible: wsCard.isDropTarget
                                                            anchors.right: parent.right
                                                            anchors.verticalCenter: parent.verticalCenter
                                                            height: 20
                                                            width: dropLbl.implicitWidth + 14
                                                            radius: 10
                                                            color: overview.dragKind === "workspace" ? overview.theme.accentFill : overview.theme.purpleFill
                                                            border.width: 1
                                                            border.color: overview.dragKind === "workspace" ? overview.theme.accentBorder : overview.theme.purple

                                                            Text {
                                                                id: dropLbl
                                                                anchors.centerIn: parent
                                                                text: overview.dragKind === "workspace"
                                                                    ? "Move here"
                                                                    : (wsCard.isOccupied ? "Drop here" : "+ New ws")
                                                                font.family: overview.theme.monoFamily
                                                                font.pixelSize: 10
                                                                font.bold: true
                                                                color: overview.theme.accentInk
                                                            }
                                                        }

                                                        // Quick « / » / 󰍹 buttons on workspace header
                                                        Row {
                                                            visible: wsCard.showWsArrows
                                                            anchors.right: parent.right
                                                            anchors.verticalCenter: parent.verticalCenter
                                                            spacing: 3

                                                            Rectangle {
                                                                visible: wsCard.canSendOther
                                                                width: 24; height: 22; radius: 7
                                                                color: wsMonMa.containsMouse ? overview.theme.accentFill : overview.theme.buttonBg
                                                                Text {
                                                                    anchors.centerIn: parent
                                                                    text: "󰍹"
                                                                    font.family: overview.theme.monoFamily
                                                                    font.pixelSize: 12
                                                                    color: overview.theme.accentInk
                                                                }
                                                                MouseArea {
                                                                    id: wsMonMa
                                                                    anchors.fill: parent
                                                                    hoverEnabled: true
                                                                    cursorShape: Qt.PointingHandCursor
                                                                    onClicked: overview.sendWorkspaceToOtherMonitor(wsCard.modelData, monStrip.monName)
                                                                }
                                                            }

                                                            Rectangle {
                                                                visible: wsCard.canMoveLeft
                                                                width: 22; height: 22; radius: 7
                                                                color: wsLeftMa.containsMouse ? overview.theme.accentFill : overview.theme.buttonBg
                                                                Text {
                                                                    anchors.centerIn: parent
                                                                    text: "«"
                                                                    font.family: overview.theme.monoFamily
                                                                    font.pixelSize: 13
                                                                    color: overview.theme.accentInk
                                                                }
                                                                MouseArea {
                                                                    id: wsLeftMa
                                                                    anchors.fill: parent
                                                                    hoverEnabled: true
                                                                    cursorShape: Qt.PointingHandCursor
                                                                    onClicked: overview.reorderWorkspaceByDelta(monStrip.monName, wsCard.index, -1)
                                                                }
                                                            }

                                                            Rectangle {
                                                                visible: wsCard.canMoveRight
                                                                width: 22; height: 22; radius: 7
                                                                color: wsRightMa.containsMouse ? overview.theme.accentFill : overview.theme.buttonBg
                                                                Text {
                                                                    anchors.centerIn: parent
                                                                    text: "»"
                                                                    font.family: overview.theme.monoFamily
                                                                    font.pixelSize: 13
                                                                    color: overview.theme.accentInk
                                                                }
                                                                MouseArea {
                                                                    id: wsRightMa
                                                                    anchors.fill: parent
                                                                    hoverEnabled: true
                                                                    cursorShape: Qt.PointingHandCursor
                                                                    onClicked: overview.reorderWorkspaceByDelta(monStrip.monName, wsCard.index, 1)
                                                                }
                                                            }
                                                        }
                                                    }

                                                    // Window tiles inside this workspace card (scrollable if many windows)
                                                    Flickable {
                                                        width: parent.width
                                                        height: parent.height - 30
                                                        contentWidth: width
                                                        contentHeight: winsCol.implicitHeight
                                                        clip: true
                                                        interactive: !overview.mouseDragging && contentHeight > height

                                                        Column {
                                                            id: winsCol
                                                            width: parent.width
                                                            spacing: 5

                                                            Repeater {
                                                                model: wsCard.wsClients

                                                                Rectangle {
                                                                    id: winTile
                                                                    required property var modelData
                                                                    required property int index
                                                                    readonly property bool isBeingDragged: overview.mouseDragging
                                                                        && overview.dragKind === "window"
                                                                        && overview.dragAddress === modelData.address
                                                                    readonly property bool isMoving: overview.movingKind === "window"
                                                                        && overview.movingAddress === modelData.address
                                                                    readonly property bool winFocused: wsCard.isSelected && index === overview.selectedWinIndex
                                                                    readonly property bool showArrows: !overview.mouseDragging && !overview.movingKind
                                                                        && (winMa.containsMouse || leftBtnMa.containsMouse || rightBtnMa.containsMouse || winMonMa.containsMouse || winFocused)

                                                                    width: parent.width
                                                                    height: 38
                                                                    radius: 10
                                                                    opacity: isBeingDragged ? 0.32 : 1.0
                                                                    color: isMoving
                                                                        ? overview.theme.purpleFill
                                                                        : winFocused
                                                                            ? overview.theme.accentFill
                                                                            : winMa.containsMouse ? overview.theme.buttonHover : overview.theme.buttonBg
                                                                    border.width: isMoving || winFocused ? 2 : 1
                                                                    border.color: isMoving
                                                                        ? overview.theme.purple
                                                                        : winFocused ? overview.theme.accent : overview.theme.rimBorder

                                                                    MouseArea {
                                                                        id: winMa
                                                                        anchors.fill: parent
                                                                        hoverEnabled: true
                                                                        preventStealing: overview.mouseDragging || pressed
                                                                        cursorShape: overview.mouseDragging ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                                                                        onEntered: {
                                                                            if (!overview.mouseDragging) {
                                                                                overview.selectedMonitor = monStrip.monName;
                                                                                overview.selectedIndex = wsCard.index;
                                                                                if (!overview.movingKind) overview.selectedWinIndex = index;
                                                                            }
                                                                        }
                                                                        onPressed: mouse => {
                                                                            if (overview.movingKind) return;
                                                                            const pt = mapToItem(overview.contentItem, mouse.x, mouse.y);
                                                                            overview.dragStartX = pt.x;
                                                                            overview.dragStartY = pt.y;
                                                                            overview.dragGhostX = pt.x;
                                                                            overview.dragGhostY = pt.y;
                                                                            overview.dragKind = "window";
                                                                            overview.dragAddress = modelData.address;
                                                                            overview.dragClass = modelData.appClass || "Window";
                                                                            overview.dragTitle = modelData.title || "";
                                                                            overview.dragFromMon = monStrip.monName;
                                                                            overview.dragFromWsId = wsCard.modelData.id;
                                                                            overview.dragFromWsIndex = wsCard.index;
                                                                            overview.dropTargetMon = monStrip.monName;
                                                                            overview.dropTargetWsIndex = wsCard.index;
                                                                            overview.dropInsertIndex = -1;
                                                                        }
                                                                        onPositionChanged: mouse => {
                                                                            if (!pressed || overview.dragKind !== "window") return;
                                                                            const pt = mapToItem(overview.contentItem, mouse.x, mouse.y);
                                                                            if (!overview.mouseDragging
                                                                                && (Math.abs(pt.x - overview.dragStartX) > 6 || Math.abs(pt.y - overview.dragStartY) > 6)) {
                                                                                overview.mouseDragging = true;
                                                                            }
                                                                            if (overview.mouseDragging) {
                                                                                overview.dragGhostX = pt.x;
                                                                                overview.dragGhostY = pt.y;
                                                                                overview.updateDragTargetAtRootPoint(pt.x, pt.y);
                                                                            }
                                                                        }
                                                                        onReleased: {
                                                                            if (overview.mouseDragging && overview.dragKind === "window") {
                                                                                overview.finishMouseDrop();
                                                                            } else {
                                                                                overview.resetDrag();
                                                                                if (overview.movingKind) {
                                                                                    overview.dropMovingItem(wsCard.index, monStrip.monName);
                                                                                } else {
                                                                                    overview.shell.closeOverlays();
                                                                                    overview.hypr.focusWindow(modelData.address, modelData.workspaceId);
                                                                                }
                                                                            }
                                                                        }
                                                                        onCanceled: overview.resetDrag()
                                                                    }

                                                                    Image {
                                                                        id: winIcon
                                                                        readonly property string resolvedIcon: overview.shell.resolveAppIcon(modelData.appClass)
                                                                        visible: status === Image.Ready && !!resolvedIcon
                                                                        anchors.left: parent.left
                                                                        anchors.leftMargin: 7
                                                                        anchors.verticalCenter: parent.verticalCenter
                                                                        width: 26; height: 26
                                                                        sourceSize.width: 52
                                                                        sourceSize.height: 52
                                                                        source: resolvedIcon
                                                                        smooth: true
                                                                        mipmap: true
                                                                    }

                                                                    Column {
                                                                        anchors.left: winIcon.visible ? winIcon.right : parent.left
                                                                        anchors.right: moveBtns.visible ? moveBtns.left : parent.right
                                                                        anchors.leftMargin: winIcon.visible ? 7 : 10
                                                                        anchors.rightMargin: 6
                                                                        anchors.top: parent.top
                                                                        anchors.topMargin: 4
                                                                        spacing: 1

                                                                        Text {
                                                                            width: parent.width
                                                                            text: modelData.appClass || "Window"
                                                                            elide: Text.ElideRight
                                                                            font.family: overview.theme.fontFamily
                                                                            font.pixelSize: 11
                                                                            font.weight: Font.DemiBold
                                                                            color: overview.theme.text
                                                                        }

                                                                        Text {
                                                                            width: parent.width
                                                                            text: modelData.title
                                                                            elide: Text.ElideRight
                                                                            font.family: overview.theme.fontFamily
                                                                            font.pixelSize: 10
                                                                            color: overview.theme.secondary
                                                                        }
                                                                    }

                                                                    // Quick ‹ / › / 󰍹 buttons on window tile
                                                                    Row {
                                                                        id: moveBtns
                                                                        visible: winTile.showArrows
                                                                        anchors.right: parent.right
                                                                        anchors.rightMargin: 6
                                                                        anchors.verticalCenter: parent.verticalCenter
                                                                        spacing: 3

                                                                        Rectangle {
                                                                            visible: overview.multiMonitor
                                                                            width: 22; height: 22; radius: 6
                                                                            color: winMonMa.containsMouse ? overview.theme.accentFill : overview.theme.controlBg
                                                                            Text {
                                                                                anchors.centerIn: parent
                                                                                text: "󰍹"
                                                                                font.family: overview.theme.monoFamily
                                                                                font.pixelSize: 11
                                                                                color: overview.theme.accentInk
                                                                            }
                                                                            MouseArea {
                                                                                id: winMonMa
                                                                                anchors.fill: parent
                                                                                hoverEnabled: true
                                                                                cursorShape: Qt.PointingHandCursor
                                                                                onClicked: overview.sendWindowToOtherMonitor(winTile.modelData, monStrip.monName)
                                                                            }
                                                                        }

                                                                        Rectangle {
                                                                            visible: wsCard.index > 0
                                                                            width: 20; height: 22; radius: 6
                                                                            color: leftBtnMa.containsMouse ? overview.theme.accentFill : overview.theme.controlBg
                                                                            Text {
                                                                                anchors.centerIn: parent
                                                                                text: "‹"
                                                                                font.family: overview.theme.monoFamily
                                                                                font.pixelSize: 13
                                                                                color: overview.theme.accentInk
                                                                            }
                                                                            MouseArea {
                                                                                id: leftBtnMa
                                                                                anchors.fill: parent
                                                                                hoverEnabled: true
                                                                                cursorShape: Qt.PointingHandCursor
                                                                                onClicked: overview.moveWindowByDelta(monStrip.monName, winTile.modelData, wsCard.index, -1)
                                                                            }
                                                                        }

                                                                        Rectangle {
                                                                            visible: wsCard.index < monStrip.monWorkspaces.length - 1
                                                                            width: 20; height: 22; radius: 6
                                                                            color: rightBtnMa.containsMouse ? overview.theme.accentFill : overview.theme.controlBg
                                                                            Text {
                                                                                anchors.centerIn: parent
                                                                                text: "›"
                                                                                font.family: overview.theme.monoFamily
                                                                                font.pixelSize: 13
                                                                                color: overview.theme.accentInk
                                                                            }
                                                                            MouseArea {
                                                                                id: rightBtnMa
                                                                                anchors.fill: parent
                                                                                hoverEnabled: true
                                                                                cursorShape: Qt.PointingHandCursor
                                                                                onClicked: overview.moveWindowByDelta(monStrip.monName, winTile.modelData, wsCard.index, 1)
                                                                            }
                                                                        }
                                                                    }
                                                                }
                                                            }
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    // Glowing cyan `+` insertion bar shown between two occupied cards on this monitor
                                    Item {
                                        visible: overview.mouseDragging
                                            && overview.dragKind === "window"
                                            && overview.dropTargetMon === monStrip.monName
                                            && overview.dropInsertIndex > 0
                                        z: 20
                                        width: 24
                                        height: stripFlick.height
                                        x: overview.dropInsertIndex * (244 + 14) - 7 - width / 2
                                        y: 0

                                        Rectangle {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            anchors.top: parent.top
                                            anchors.bottom: parent.bottom
                                            anchors.topMargin: 8
                                            anchors.bottomMargin: 8
                                            width: 4
                                            radius: 2
                                            color: overview.theme.accent
                                        }

                                        Rectangle {
                                            anchors.centerIn: parent
                                            width: 24
                                            height: 24
                                            radius: 12
                                            color: overview.theme.accent
                                            border.width: 2
                                            border.color: overview.theme.controlBg

                                            Text {
                                                anchors.centerIn: parent
                                                text: "+"
                                                font.family: overview.theme.monoFamily
                                                font.pixelSize: 15
                                                font.bold: true
                                                color: overview.theme.inkOnAccent
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // Floating frosted-glass drag ghost that follows the cursor
    GlassCard {
        visible: overview.mouseDragging
        theme: overview.theme
        highlighted: true
        z: 100
        width: 236
        height: 46
        radius: 12
        x: Math.max(8, Math.min(overview.width - width - 8, overview.dragGhostX - width / 2))
        y: Math.max(8, Math.min(overview.height - height - 8, overview.dragGhostY - height / 2))

        Column {
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            anchors.topMargin: 6
            spacing: 1

            Text {
                width: parent.width
                text: (overview.dropInsertIndex >= 0 ? "+ " : (overview.dragKind === "workspace" ? "󰕰  " : "")) + overview.dragClass
                elide: Text.ElideRight
                font.family: overview.theme.fontFamily
                font.pixelSize: 11
                font.weight: Font.DemiBold
                color: overview.theme.accentInk
            }

            Text {
                width: parent.width
                text: overview.dropInsertIndex >= 0
                    ? ("New workspace on " + overview.dropTargetMon)
                    : (overview.dragKind === "workspace" && overview.dropTargetMon && overview.dropTargetMon !== overview.dragFromMon)
                        ? ("Move to " + overview.dropTargetMon)
                        : overview.dragTitle
                elide: Text.ElideRight
                font.family: overview.theme.fontFamily
                font.pixelSize: 10
                color: overview.theme.secondary
            }
        }
    }
}
