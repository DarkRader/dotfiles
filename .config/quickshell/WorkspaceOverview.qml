// Frosted-glass Workspace & Window Overview (Super+Tab).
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

    onVisibleChanged: {
        if (visible) {
            hypr.refreshAll();
            const list = hypr.currentMonitorWorkspaces;
            const idx = list.findIndex(w => w.id === hypr.activeWorkspaceId);
            selectedIndex = idx >= 0 ? idx : 0;
            keyScope.forceActiveFocus();
        }
    }

    function jumpToSelected() {
        const list = hypr.currentMonitorWorkspaces;
        const ws = list[selectedIndex];
        shell.closeOverlays();
        if (ws) hypr.focusWorkspace(ws.id);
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

        Keys.onEscapePressed: overview.shell.closeOverlays()
        Keys.onReturnPressed: overview.jumpToSelected()
        Keys.onEnterPressed: overview.jumpToSelected()
        Keys.onLeftPressed: {
            const n = overview.hypr.currentMonitorWorkspaces.length;
            if (n > 0) overview.selectedIndex = (overview.selectedIndex - 1 + n) % n;
        }
        Keys.onRightPressed: {
            const n = overview.hypr.currentMonitorWorkspaces.length;
            if (n > 0) overview.selectedIndex = (overview.selectedIndex + 1) % n;
        }
        Keys.onPressed: event => {
            const n = overview.hypr.currentMonitorWorkspaces.length;
            if (event.key === Qt.Key_H && n > 0) {
                overview.selectedIndex = (overview.selectedIndex - 1 + n) % n;
                event.accepted = true;
            } else if (event.key === Qt.Key_L && n > 0) {
                overview.selectedIndex = (overview.selectedIndex + 1) % n;
                event.accepted = true;
            } else if (event.key >= Qt.Key_1 && event.key <= Qt.Key_9) {
                const idx = event.key - Qt.Key_1;
                if (idx < n) {
                    overview.selectedIndex = idx;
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
        width: Math.min(parent.width - 80, Math.max(460, cardsRow.implicitWidth + 48))
        height: 332

        MouseArea { anchors.fill: parent }

        Column {
            anchors.fill: parent
            anchors.margins: 22
            spacing: 16

            Row {
                width: parent.width
                spacing: 12

                Text {
                    text: "Workspaces · " + (overview.hypr.focusedMonitor || "Display")
                    font.family: overview.theme.fontFamily
                    font.pixelSize: overview.theme.titleSize
                    font.weight: Font.DemiBold
                    color: overview.theme.text
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Arrows / H-L / 1-9 · Enter to jump · Esc to close"
                    font.family: overview.theme.fontFamily
                    font.pixelSize: overview.theme.smallSize
                    color: overview.theme.secondary
                }
            }

            Flickable {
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
                            color: isSelected ? overview.theme.selectedTop : overview.theme.controlBg
                            border.width: isActive || isSelected ? 2 : 1
                            border.color: isActive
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
                                    overview.shell.closeOverlays();
                                    overview.hypr.focusWorkspace(modelData.id);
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
                                            required property var modelData
                                            width: parent.width
                                            height: 40
                                            radius: 11
                                            color: winMa.containsMouse ? overview.theme.buttonHover : overview.theme.buttonBg
                                            border.width: 1
                                            border.color: overview.theme.rimBorder

                                            Column {
                                                anchors.fill: parent
                                                anchors.leftMargin: 10
                                                anchors.rightMargin: 10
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

                                            MouseArea {
                                                id: winMa
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    overview.shell.closeOverlays();
                                                    overview.hypr.focusWindow(modelData.address, modelData.workspaceId);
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
