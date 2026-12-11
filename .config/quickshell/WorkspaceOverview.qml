// Frosted-glass Workspace & Window Overview (Super+Tab).
// Supports jumping to workspaces/windows AND moving windows across workspaces
// via keyboard (Shift+Arrows/H-L, or `m` pick-and-drop mode + 1-9/Arrows + Enter)
// or mouse (`‹` / `›` buttons on each window tile).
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
    // Pick-and-drop move state: holds the window address being carried to another workspace
    property string movingAddress: ""
    property string movingLabel: ""

    onVisibleChanged: {
        if (visible) {
            hypr.refreshAll();
            const list = hypr.currentMonitorWorkspaces;
            const idx = list.findIndex(w => w.id === hypr.activeWorkspaceId);
            selectedIndex = idx >= 0 ? idx : 0;
            selectedWinIndex = -1;
            movingAddress = "";
            movingLabel = "";
            keyScope.forceActiveFocus();
            ensureCardVisible();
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

    function currentWsClients() {
        const ws = hypr.currentMonitorWorkspaces[selectedIndex];
        return ws ? hypr.clientsForWorkspace(ws.id) : [];
    }

    function selectedOrFirstWindow() {
        const clients = currentWsClients();
        if (clients.length <= 0) return null;
        if (selectedWinIndex >= 0 && selectedWinIndex < clients.length) return clients[selectedWinIndex];
        return clients.find(c => c.focused) || clients[0];
    }

    function stepWorkspace(delta) {
        const n = hypr.currentMonitorWorkspaces.length;
        if (n <= 0) return;
        selectedIndex = (selectedIndex + delta + n) % n;
        if (!movingAddress) selectedWinIndex = -1;
        ensureCardVisible();
    }

    function stepWindow(delta) {
        if (movingAddress) return;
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
        if (movingAddress) {
            dropMovingWindow(selectedIndex);
            return;
        }
        const win = selectedOrFirstWindow();
        if (!win) return;
        movingAddress = win.address;
        movingLabel = win.appClass || win.title || "Window";
    }

    function dropMovingWindow(destIndex) {
        const list = hypr.currentMonitorWorkspaces;
        if (!movingAddress || list.length <= 0) {
            movingAddress = "";
            movingLabel = "";
            return;
        }
        const clamped = Math.max(0, Math.min(list.length - 1, destIndex));
        const dest = list[clamped];
        const addr = movingAddress;
        movingAddress = "";
        movingLabel = "";
        if (dest) {
            hypr.moveWindowToWorkspace(addr, dest.id);
            selectedIndex = clamped;
            selectedWinIndex = 0;
            ensureCardVisible();
        }
    }

    function jumpToSelected() {
        if (movingAddress) {
            dropMovingWindow(selectedIndex);
            return;
        }
        const list = hypr.currentMonitorWorkspaces;
        const ws = list[selectedIndex];
        const clients = ws ? hypr.clientsForWorkspace(ws.id) : [];
        const win = (selectedWinIndex >= 0 && selectedWinIndex < clients.length) ? clients[selectedWinIndex] : null;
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
            if (overview.movingAddress) {
                overview.movingAddress = "";
                overview.movingLabel = "";
            } else {
                overview.shell.closeOverlays();
            }
        }
        Keys.onReturnPressed: overview.jumpToSelected()
        Keys.onEnterPressed: overview.jumpToSelected()
        Keys.onPressed: event => {
            const n = overview.hypr.currentMonitorWorkspaces.length;
            const shift = !!(event.modifiers & Qt.ShiftModifier);

            // Shift + Arrows / H-L: immediately slide selected window to left/right workspace
            if (shift && (event.key === Qt.Key_Left || event.key === Qt.Key_H)) {
                const win = overview.selectedOrFirstWindow();
                if (win) overview.moveWindowByDelta(win, overview.selectedIndex, -1);
                event.accepted = true;
                return;
            }
            if (shift && (event.key === Qt.Key_Right || event.key === Qt.Key_L)) {
                const win = overview.selectedOrFirstWindow();
                if (win) overview.moveWindowByDelta(win, overview.selectedIndex, 1);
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
                if (overview.movingAddress) {
                    overview.dropMovingWindow(idx);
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
        width: Math.min(parent.width - 80, Math.max(540, cardsRow.implicitWidth + 48))
        height: 336

        MouseArea { anchors.fill: parent }

        Column {
            anchors.fill: parent
            anchors.margins: 22
            spacing: 16

            Row {
                width: parent.width
                spacing: 12

                Text {
                    text: overview.movingAddress
                        ? ("Moving: " + overview.movingLabel)
                        : ("Workspaces · " + (overview.hypr.focusedMonitor || "Display"))
                    font.family: overview.theme.fontFamily
                    font.pixelSize: overview.theme.titleSize
                    font.weight: Font.DemiBold
                    color: overview.movingAddress ? overview.theme.purple : overview.theme.text
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: overview.movingAddress
                        ? "Pick workspace (←/→, h/l, 1-9) · Enter drop · Esc cancel"
                        : "←/→ ws · ↑/↓ win · Shift+←/→ or m move · Enter jump"
                    font.family: overview.theme.fontFamily
                    font.pixelSize: overview.theme.smallSize
                    color: overview.movingAddress ? overview.theme.accentInk : overview.theme.secondary
                }
            }

            Flickable {
                id: wsFlick
                width: parent.width
                height: parent.height - 40
                contentWidth: cardsRow.implicitWidth
                contentHeight: height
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
                            readonly property var wsClients: overview.hypr.clientsForWorkspace(modelData.id)

                            width: 244
                            height: cardsRow.height
                            radius: overview.theme.tileRadius
                            color: isSelected
                                ? (overview.movingAddress ? overview.theme.purpleFill : overview.theme.selectedTop)
                                : overview.theme.controlBg
                            border.width: isActive || isSelected ? 2 : 1
                            border.color: (overview.movingAddress && isSelected)
                                ? overview.theme.purple
                                : isActive
                                    ? overview.theme.accent
                                    : isSelected
                                        ? overview.theme.accentBorder
                                        : overview.theme.rimBorder

                            MouseArea {
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onEntered: overview.selectedIndex = index
                                onClicked: {
                                    if (overview.movingAddress) {
                                        overview.dropMovingWindow(index);
                                    } else {
                                        overview.shell.closeOverlays();
                                        overview.hypr.focusWorkspace(modelData.id);
                                    }
                                }
                            }

                            Column {
                                anchors.fill: parent
                                anchors.margins: 14
                                spacing: 8

                                Row {
                                    width: parent.width
                                    spacing: 8

                                    Rectangle {
                                        width: 24; height: 24; radius: 12
                                        color: wsCard.isActive ? overview.theme.accent : overview.theme.buttonBg

                                        Text {
                                            anchors.centerIn: parent
                                            text: String(index + 1)
                                            font.family: overview.theme.monoFamily
                                            font.pixelSize: overview.theme.smallSize
                                            font.bold: true
                                            color: wsCard.isActive ? overview.theme.inkOnAccent : overview.theme.text
                                        }
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: wsCard.wsClients.length === 0
                                            ? "Empty"
                                            : wsCard.wsClients.length + (wsCard.wsClients.length === 1 ? " window" : " windows")
                                        font.family: overview.theme.fontFamily
                                        font.pixelSize: overview.theme.smallSize
                                        color: wsCard.isActive ? overview.theme.accentInk : overview.theme.secondary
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
                                            readonly property bool isMoving: overview.movingAddress === modelData.address
                                            readonly property bool winFocused: wsCard.isSelected && index === overview.selectedWinIndex
                                            readonly property bool showArrows: winMa.containsMouse || leftBtnMa.containsMouse || rightBtnMa.containsMouse || winFocused
                                            width: parent.width
                                            height: 40
                                            radius: 11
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
                                                cursorShape: Qt.PointingHandCursor
                                                onEntered: {
                                                    overview.selectedIndex = wsCard.index;
                                                    if (!overview.movingAddress) overview.selectedWinIndex = index;
                                                }
                                                onClicked: {
                                                    if (overview.movingAddress) {
                                                        overview.dropMovingWindow(wsCard.index);
                                                    } else {
                                                        overview.shell.closeOverlays();
                                                        overview.hypr.focusWindow(modelData.address, modelData.workspaceId);
                                                    }
                                                }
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

                                            // Quick ‹ / › buttons to move window left/right across workspaces with mouse
                                            Row {
                                                id: moveBtns
                                                visible: winTile.showArrows && !overview.movingAddress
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
            }
        }
    }
}
