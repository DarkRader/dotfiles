// Frosted-glass Workspace & Window Overview (Super+Tab).
// Supports:
//  - Drag-and-drop apps into any workspace OR into the `+` gap between two workspaces (creates a new workspace there!)
//  - Drag-and-drop entire workspaces with all their apps (or «/» buttons / Shift+←/→ / Ctrl+Shift+←/→)
//  - Keyboard: `n` / `Shift+N` creates a new workspace right/left with the app; `m` pick-and-drop; `Shift+←/→` slide
import QtQuick
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: overview

    required property var shell
    required property var theme
    required property var hypr

    visible: shell.activeOverlay === "overview"

    anchors { top: true; bottom: true; left: true; right: true }

    color: "transparent"
    WlrLayershell.namespace: "darkrader-overview"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    property int selectedIndex: 0
    property int selectedWinIndex: -1

    // Keyboard pick-and-drop state (`m` key): supports moving either an app OR a whole workspace
    property string movingKind: ""      // "", "window", "workspace"
    property string movingAddress: ""
    property int movingWsIndex: -1
    property string movingLabel: ""

    // Mouse drag-and-drop state: supports dragging either an app tile OR a workspace card
    property bool mouseDragging: false
    property string dragKind: ""        // "", "window", "workspace"
    property string dragAddress: ""
    property string dragClass: ""
    property string dragTitle: ""
    property int dragFromWsIndex: -1
    property int dropTargetWsIndex: -1
    // When >= 0 during a window drag, hovering the boundary BEFORE card `dropInsertIndex`
    // creates a brand-new workspace strictly between card (dropInsertIndex - 1) and dropInsertIndex!
    property int dropInsertIndex: -1
    property real dragStartX: 0
    property real dragStartY: 0
    property real dragGhostX: 0
    property real dragGhostY: 0

    function resetMoveMode() {
        movingKind = "";
        movingAddress = "";
        movingWsIndex = -1;
        movingLabel = "";
    }

    function resetDrag() {
        mouseDragging = false;
        dragKind = "";
        dragAddress = "";
        dragClass = "";
        dragTitle = "";
        dragFromWsIndex = -1;
        dropTargetWsIndex = -1;
        dropInsertIndex = -1;
    }

    onVisibleChanged: {
        if (visible) {
            hypr.refreshAll();
            const list = hypr.currentMonitorWorkspaces;
            const idx = list.findIndex(w => w.id === hypr.activeWorkspaceId);
            selectedIndex = idx >= 0 ? idx : 0;
            selectedWinIndex = -1;
            resetMoveMode();
            resetDrag();
            keyScope.forceActiveFocus();
            ensureCardVisible();
        } else {
            resetMoveMode();
            resetDrag();
        }
    }

    function ensureCardVisible() {
        const cardW = 244 + 14;
        const targetX = selectedIndex * cardW;
        if (targetX < wsFlick.contentX) wsFlick.contentX = targetX;
        else if (targetX + 244 > wsFlick.contentX + wsFlick.width) {
            wsFlick.contentX = Math.max(0, targetX + 244 - wsFlick.width);
        }
    }

    function occupiedBounds() {
        const list = hypr.currentMonitorWorkspaces;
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

    function canReorderWs(wsIndex, delta) {
        const list = hypr.currentMonitorWorkspaces;
        if (wsIndex < 0 || wsIndex >= list.length) return false;
        if (list[wsIndex].windows <= 0) return false;
        const b = occupiedBounds();
        if (b.first < 0 || b.first === b.last) return false;
        return delta < 0 ? wsIndex > b.first : wsIndex < b.last;
    }

    function reorderWorkspaceByDelta(wsIndex, delta) {
        const list = hypr.currentMonitorWorkspaces;
        if (!canReorderWs(wsIndex, delta)) return;
        let target = wsIndex + delta;
        while (target >= 0 && target < list.length && list[target].windows <= 0) {
            target += delta;
        }
        if (target < 0 || target >= list.length) return;
        const newIdx = hypr.reorderWorkspace(wsIndex, target);
        if (newIdx >= 0) {
            selectedIndex = newIdx;
            selectedWinIndex = -1;
            ensureCardVisible();
        }
    }

    function updateDragTargetAtRootPoint(rx, ry) {
        const list = hypr.currentMonitorWorkspaces;
        if (list.length <= 0) {
            dropTargetWsIndex = -1;
            dropInsertIndex = -1;
            return;
        }
        const flickPt = overview.contentItem.mapToItem(wsFlick, rx, ry);
        if (flickPt.y < -24 || flickPt.y > wsFlick.height + 24) {
            dropTargetWsIndex = -1;
            dropInsertIndex = -1;
            return;
        }

        // Gently auto-scroll horizontal Flickable if dragging near edges
        const maxScroll = Math.max(0, wsFlick.contentWidth - wsFlick.width);
        if (maxScroll > 0) {
            if (flickPt.x < 44) wsFlick.contentX = Math.max(0, wsFlick.contentX - 18);
            else if (flickPt.x > wsFlick.width - 44) wsFlick.contentX = Math.min(maxScroll, wsFlick.contentX + 18);
        }

        const contentX = flickPt.x + wsFlick.contentX;
        if (contentX < -16 || contentX > cardsRow.implicitWidth + 16) {
            dropTargetWsIndex = -1;
            dropInsertIndex = -1;
            return;
        }

        const step = 244 + 14;

        // When dragging an app tile, detect the gap between two adjacent occupied workspaces
        // (within ±34px of the boundary between card i-1 and card i) to insert a brand-new workspace there!
        if (dragKind === "window") {
            for (let i = 1; i < list.length; i++) {
                if (list[i - 1].windows > 0 && list[i].windows > 0) {
                    const boundaryX = i * step - 7;
                    if (Math.abs(contentX - boundaryX) <= 34) {
                        dropInsertIndex = i;
                        dropTargetWsIndex = -1;
                        return;
                    }
                }
            }
        }

        dropInsertIndex = -1;
        let idx = Math.floor(Math.max(0, contentX) / step);
        idx = Math.max(0, Math.min(list.length - 1, idx));

        if (dragKind === "workspace") {
            const b = occupiedBounds();
            if (b.first >= 0) idx = Math.max(b.first, Math.min(b.last, idx));
        }
        dropTargetWsIndex = idx;
    }

    function finishMouseDrop() {
        const kind = dragKind;
        const addr = dragAddress;
        const fromIdx = dragFromWsIndex;
        const toIdx = dropTargetWsIndex;
        const insertIdx = dropInsertIndex;
        resetDrag();

        const list = hypr.currentMonitorWorkspaces;
        if (kind === "window" && addr && insertIdx >= 0) {
            const createdIdx = hypr.insertWorkspaceWithWindow(addr, insertIdx);
            if (createdIdx >= 0) {
                selectedIndex = createdIdx;
                selectedWinIndex = 0;
                ensureCardVisible();
            }
            return;
        }

        if (toIdx < 0 || toIdx === fromIdx) return;
        if (kind === "workspace") {
            const newIdx = hypr.reorderWorkspace(fromIdx, toIdx);
            if (newIdx >= 0) {
                selectedIndex = newIdx;
                selectedWinIndex = -1;
                ensureCardVisible();
            }
        } else if (kind === "window" && addr) {
            const dest = list[toIdx];
            if (!dest) return;
            hypr.moveWindowToWorkspace(addr, dest.id);
            selectedIndex = toIdx;
            selectedWinIndex = 0;
            ensureCardVisible();
        }
    }

    function currentWsClients() {
        const ws = hypr.currentMonitorWorkspaces[selectedIndex];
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
        const createdIdx = hypr.insertWorkspaceWithWindow(addr, insertIdx);
        if (createdIdx >= 0) {
            selectedIndex = createdIdx;
            selectedWinIndex = 0;
            ensureCardVisible();
        }
    }

    function stepWorkspace(delta) {
        const n = hypr.currentMonitorWorkspaces.length;
        if (n <= 0) return;
        selectedIndex = (selectedIndex + delta + n) % n;
        if (!movingKind) selectedWinIndex = -1;
        ensureCardVisible();
    }

    function stepWindow(delta) {
        if (movingKind) return;
        const clients = currentWsClients();
        if (clients.length <= 0) {
            selectedWinIndex = -1;
            return;
        }
        if (selectedWinIndex < 0) {
            selectedWinIndex = delta > 0 ? 0 : clients.length - 1;
        } else {
            selectedWinIndex = (selectedWinIndex + delta + clients.length) % clients.length;
        }
    }

    function moveWindowByDelta(win, fromWsIndex, delta) {
        const list = hypr.currentMonitorWorkspaces;
        if (!win || list.length <= 1) return;
        const nextIdx = fromWsIndex + delta;
        if (nextIdx < 0 || nextIdx >= list.length) return;
        const dest = list[nextIdx];
        if (!dest) return;
        hypr.moveWindowToWorkspace(win.address, dest.id);
        selectedIndex = nextIdx;
        selectedWinIndex = 0;
        ensureCardVisible();
    }

    function toggleMoveMode() {
        if (movingKind) {
            dropMovingItem(selectedIndex);
            return;
        }
        const win = selectedWindow();
        if (win) {
            movingKind = "window";
            movingAddress = win.address;
            movingLabel = win.appClass || win.title || "Window";
            return;
        }
        const list = hypr.currentMonitorWorkspaces;
        const ws = list[selectedIndex];
        const b = occupiedBounds();
        if (ws && ws.windows > 0 && b.first >= 0 && b.first !== b.last) {
            movingKind = "workspace";
            movingWsIndex = selectedIndex;
            movingLabel = "Workspace " + (selectedIndex + 1) + " (" + ws.windows + (ws.windows === 1 ? " app)" : " apps)");
        }
    }

    function dropMovingItem(destIndex) {
        const kind = movingKind;
        const addr = movingAddress;
        const fromWs = movingWsIndex;
        resetMoveMode();

        const list = hypr.currentMonitorWorkspaces;
        if (!kind || list.length <= 0) return;
        const clamped = Math.max(0, Math.min(list.length - 1, destIndex));

        if (kind === "workspace") {
            const newIdx = hypr.reorderWorkspace(fromWs, clamped);
            if (newIdx >= 0) {
                selectedIndex = newIdx;
                selectedWinIndex = -1;
                ensureCardVisible();
            }
        } else if (kind === "window" && addr) {
            const dest = list[clamped];
            if (dest) {
                hypr.moveWindowToWorkspace(addr, dest.id);
                selectedIndex = clamped;
                selectedWinIndex = 0;
                ensureCardVisible();
            }
        }
    }

    function jumpToSelected() {
        if (movingKind) {
            dropMovingItem(selectedIndex);
            return;
        }
        const list = hypr.currentMonitorWorkspaces;
        const ws = list[selectedIndex];
        const win = selectedWindow();
        shell.closeOverlays();
        if (win) hypr.focusWindow(win.address, win.workspaceId);
        else if (ws) hypr.focusWorkspace(ws.id);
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

        Keys.onEscapePressed: {
            if (overview.mouseDragging) {
                overview.resetDrag();
            } else if (overview.movingKind) {
                overview.resetMoveMode();
            } else if (overview.selectedWinIndex >= 0) {
                overview.selectedWinIndex = -1;
            } else {
                overview.shell.closeOverlays();
            }
        }
        Keys.onReturnPressed: overview.jumpToSelected()
        Keys.onEnterPressed: overview.jumpToSelected()
        Keys.onPressed: event => {
            const n = overview.hypr.currentMonitorWorkspaces.length;
            const shift = !!(event.modifiers & Qt.ShiftModifier);
            const ctrl = !!(event.modifiers & (Qt.ControlModifier | Qt.MetaModifier));

            // Ctrl + Shift + Arrows/H-L: always reorder entire workspace left/right
            if (ctrl && shift && (event.key === Qt.Key_Left || event.key === Qt.Key_H)) {
                overview.reorderWorkspaceByDelta(overview.selectedIndex, -1);
                event.accepted = true;
                return;
            }
            if (ctrl && shift && (event.key === Qt.Key_Right || event.key === Qt.Key_L)) {
                overview.reorderWorkspaceByDelta(overview.selectedIndex, 1);
                event.accepted = true;
                return;
            }

            // Shift + Arrows/H-L: moves highlighted app if one is focused, otherwise moves whole workspace
            if (shift && (event.key === Qt.Key_Left || event.key === Qt.Key_H)) {
                const win = overview.selectedWindow();
                if (win) overview.moveWindowByDelta(win, overview.selectedIndex, -1);
                else overview.reorderWorkspaceByDelta(overview.selectedIndex, -1);
                event.accepted = true;
                return;
            }
            if (shift && (event.key === Qt.Key_Right || event.key === Qt.Key_L)) {
                const win = overview.selectedWindow();
                if (win) overview.moveWindowByDelta(win, overview.selectedIndex, 1);
                else overview.reorderWorkspaceByDelta(overview.selectedIndex, 1);
                event.accepted = true;
                return;
            }

            // `n` / `+` inserts a new workspace to the RIGHT with the app; `Shift+N` / `-` inserts to the LEFT
            if (event.key === Qt.Key_N) {
                overview.insertNewWorkspaceForApp(shift);
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_Plus || event.key === Qt.Key_Equal) {
                overview.insertNewWorkspaceForApp(false);
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_Minus) {
                overview.insertNewWorkspaceForApp(true);
                event.accepted = true;
                return;
            }

            if (event.key === Qt.Key_Left || event.key === Qt.Key_H || event.key === Qt.Key_Backtab) {
                overview.stepWorkspace(-1);
                event.accepted = true;
            } else if (event.key === Qt.Key_Right || event.key === Qt.Key_L || event.key === Qt.Key_Tab) {
                overview.stepWorkspace(1);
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
                overview.jumpToSelected();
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

    GlassCard {
        theme: overview.theme
        highlighted: true
        anchors.centerIn: parent
        width: Math.min(parent.width - 80, Math.max(640, cardsRow.implicitWidth + 48))
        height: 344

        MouseArea { anchors.fill: parent }

        Column {
            anchors.fill: parent
            anchors.margins: 22
            spacing: 16

            Row {
                width: parent.width
                spacing: 12

                Text {
                    text: overview.mouseDragging
                        ? (overview.dropInsertIndex >= 0
                            ? ("New workspace between " + overview.dropInsertIndex + " & " + (overview.dropInsertIndex + 1))
                            : overview.dragKind === "workspace"
                                ? ("Moving " + overview.dragClass)
                                : ("Drop " + (overview.dragClass || "window") + " on or between workspaces"))
                        : overview.movingKind
                            ? ("Moving: " + overview.movingLabel)
                            : ("Workspaces · " + (overview.hypr.focusedMonitor || "Display"))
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
                    text: overview.mouseDragging
                        ? (overview.dropInsertIndex >= 0
                            ? "Release to create a new workspace here"
                            : overview.dragKind === "workspace"
                                ? "Release over another workspace to reorder"
                                : "Drop on a card, or between two cards to create new")
                        : overview.movingKind === "window"
                            ? "←/→ / 1-9 + Enter drop · n / Shift+N new ws right/left · Esc cancel"
                            : overview.movingKind === "workspace"
                                ? "Pick target (←/→, h/l, 1-9) · Enter drop · Esc cancel"
                                : overview.selectedWinIndex >= 0
                                    ? "Shift+←/→ move · n / Shift+N new ws right/left · m grab · Esc back"
                                    : "Drag app/ws (or between cards) · Shift+←/→ reorder · ↑/↓ app · n new ws"
                    font.family: overview.theme.fontFamily
                    font.pixelSize: overview.theme.smallSize
                    color: (overview.mouseDragging || overview.movingKind)
                        ? overview.theme.accentInk : overview.theme.secondary
                }
            }

            Flickable {
                id: wsFlick
                width: parent.width
                height: parent.height - 40
                contentWidth: cardsRow.implicitWidth
                contentHeight: height
                interactive: !overview.mouseDragging
                clip: true

                Row {
                    id: cardsRow
                    height: parent.height
                    spacing: 14

                    Repeater {
                        model: overview.hypr.currentMonitorWorkspaces

                        Rectangle {
                            id: wsCard
                            required property var modelData
                            required property int index

                            readonly property bool isActive: modelData.id === overview.hypr.activeWorkspaceId
                            readonly property bool isSelected: index === overview.selectedIndex
                            readonly property bool isOccupied: modelData.windows > 0
                            readonly property bool isWsBeingDragged: overview.mouseDragging
                                && overview.dragKind === "workspace"
                                && overview.dragFromWsIndex === index
                            readonly property bool isWsMovingKbd: overview.movingKind === "workspace"
                                && overview.movingWsIndex === index
                            readonly property bool isDropTarget: overview.mouseDragging
                                && overview.dropInsertIndex < 0
                                && overview.dropTargetWsIndex === index
                                && overview.dragFromWsIndex !== index
                            readonly property bool canMoveLeft: overview.canReorderWs(index, -1)
                            readonly property bool canMoveRight: overview.canReorderWs(index, 1)
                            readonly property bool showWsArrows: !overview.mouseDragging && !overview.movingKind
                                && isOccupied && (canMoveLeft || canMoveRight)
                                && (cardMa.containsMouse || wsLeftMa.containsMouse || wsRightMa.containsMouse
                                    || (isSelected && overview.selectedWinIndex < 0))
                            readonly property var wsClients: overview.hypr.clientsForWorkspace(modelData.id)

                            width: 244
                            height: cardsRow.height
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

                            // Drag workspace card (header or card background) to reorder entire workspace with all apps
                            MouseArea {
                                id: cardMa
                                anchors.fill: parent
                                hoverEnabled: true
                                preventStealing: overview.mouseDragging || (pressed && wsCard.isOccupied)
                                cursorShape: overview.mouseDragging
                                    ? Qt.ClosedHandCursor
                                    : wsCard.isOccupied ? Qt.OpenHandCursor : Qt.PointingHandCursor
                                onEntered: { if (!overview.mouseDragging) overview.selectedIndex = index; }
                                onPressed: mouse => {
                                    if (overview.movingKind || !wsCard.isOccupied) return;
                                    const b = overview.occupiedBounds();
                                    if (b.first < 0 || b.first === b.last) return;
                                    const pt = mapToItem(overview.contentItem, mouse.x, mouse.y);
                                    overview.dragStartX = pt.x;
                                    overview.dragStartY = pt.y;
                                    overview.dragGhostX = pt.x;
                                    overview.dragGhostY = pt.y;
                                    overview.dragKind = "workspace";
                                    overview.dragAddress = "";
                                    overview.dragClass = "Workspace " + (index + 1);
                                    overview.dragTitle = modelData.windows + (modelData.windows === 1 ? " app" : " apps");
                                    overview.dragFromWsIndex = index;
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
                                            overview.dropMovingItem(index);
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
                                anchors.margins: 14
                                spacing: 8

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

                                    // Drop target badge when dragging a window or workspace here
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

                                    // Quick « / » buttons to reorder the entire workspace left/right with one click
                                    Row {
                                        visible: wsCard.showWsArrows
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 3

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
                                                onClicked: overview.reorderWorkspaceByDelta(wsCard.index, -1)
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
                                                onClicked: overview.reorderWorkspaceByDelta(wsCard.index, 1)
                                            }
                                        }
                                    }
                                }

                                Column {
                                    width: parent.width
                                    spacing: 6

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
                                                && (winMa.containsMouse || leftBtnMa.containsMouse || rightBtnMa.containsMouse || winFocused)

                                            width: parent.width
                                            height: 40
                                            radius: 11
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
                                                    overview.dragFromWsIndex = wsCard.index;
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
                                                            overview.dropMovingItem(wsCard.index);
                                                        } else {
                                                            overview.shell.closeOverlays();
                                                            overview.hypr.focusWindow(modelData.address, modelData.workspaceId);
                                                        }
                                                    }
                                                }
                                                onCanceled: overview.resetDrag()
                                            }

                                            Column {
                                                anchors.left: parent.left
                                                anchors.right: moveBtns.visible ? moveBtns.left : parent.right
                                                anchors.leftMargin: 10
                                                anchors.rightMargin: 6
                                                anchors.top: parent.top
                                                anchors.topMargin: 5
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

                                            // Quick ‹ / › buttons to move window left/right across workspaces with one click
                                            Row {
                                                id: moveBtns
                                                visible: winTile.showArrows
                                                anchors.right: parent.right
                                                anchors.rightMargin: 6
                                                anchors.verticalCenter: parent.verticalCenter
                                                spacing: 3

                                                Rectangle {
                                                    visible: wsCard.index > 0
                                                    width: 20; height: 24; radius: 6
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
                                                        onClicked: overview.moveWindowByDelta(winTile.modelData, wsCard.index, -1)
                                                    }
                                                }

                                                Rectangle {
                                                    visible: wsCard.index < overview.hypr.currentMonitorWorkspaces.length - 1
                                                    width: 20; height: 24; radius: 6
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
                                                        onClicked: overview.moveWindowByDelta(winTile.modelData, wsCard.index, 1)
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

                // Glowing cyan `+` insertion bar shown between two occupied workspaces when dragging an app into the gap
                Item {
                    visible: overview.mouseDragging && overview.dragKind === "window" && overview.dropInsertIndex > 0
                    z: 20
                    width: 24
                    height: wsFlick.height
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

    // Floating frosted-glass drag ghost that follows the cursor (works for both apps & whole workspaces)
    GlassCard {
        visible: overview.mouseDragging
        theme: overview.theme
        highlighted: true
        z: 100
        width: 224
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
                text: overview.dropInsertIndex >= 0 ? "Create new workspace here" : overview.dragTitle
                elide: Text.ElideRight
                font.family: overview.theme.fontFamily
                font.pixelSize: 10
                color: overview.theme.secondary
            }
        }
    }
}
