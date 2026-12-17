// Frosted-glass System Statistics popup (click Activity button in Control Center).
import QtQuick
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: statsWin

    required property var shell
    required property var theme
    required property var sys

    screen: shell.activeScreen
    visible: shell.activeOverlay === "stats"

    anchors { top: true; bottom: true; left: true; right: true }

    color: "transparent"
    WlrLayershell.namespace: "darkrader-stats"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    property bool dragged: false
    property bool dragActive: false
    property real cardX: 0
    property real cardY: 76
    property real dragGrabX: 0
    property real dragGrabY: 0

    Region { id: cardMask; item: statsCard }
    Region { id: fullMask; item: statsWin.contentItem }
    mask: Region { regions: !statsWin.visible ? [] : (statsWin.dragged && !statsWin.dragActive) ? [cardMask] : [fullMask] }

    onVisibleChanged: {
        if (visible) {
            dragged = false;
            dragActive = false;
            sys.refreshControls();
            keyScope.forceActiveFocus();
        }
    }

    function nudgeCard(dx, dy) {
        if (!dragged) { cardX = statsCard.x; cardY = statsCard.y; }
        dragged = true;
        cardX = Math.max(12, Math.min(statsWin.width - statsCard.width - 12, cardX + dx));
        cardY = Math.max(12, Math.min(statsWin.height - statsCard.height - 12, cardY + dy));
    }

    Rectangle {
        anchors.fill: parent
        visible: !statsWin.dragged
        color: statsWin.theme.backdrop
        MouseArea {
            anchors.fill: parent
            onClicked: statsWin.shell.closeOverlays()
        }
    }

    Item {
        id: keyScope
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: statsWin.shell.closeOverlays()
        Keys.onPressed: event => {
            const alt = !!(event.modifiers & Qt.AltModifier);
            const shift = !!(event.modifiers & Qt.ShiftModifier);
            if (alt) {
                const moveStep = shift ? 16 : 48;
                if (event.key === Qt.Key_Left || event.key === Qt.Key_H) { statsWin.nudgeCard(-moveStep, 0); event.accepted = true; return; }
                if (event.key === Qt.Key_Right || event.key === Qt.Key_L) { statsWin.nudgeCard(moveStep, 0); event.accepted = true; return; }
                if (event.key === Qt.Key_Up || event.key === Qt.Key_K) { statsWin.nudgeCard(0, -moveStep); event.accepted = true; return; }
                if (event.key === Qt.Key_Down || event.key === Qt.Key_J) { statsWin.nudgeCard(0, moveStep); event.accepted = true; return; }
                if (event.key === Qt.Key_0) { statsWin.dragged = false; statsWin.dragActive = false; event.accepted = true; return; }
            }
            if (event.key === Qt.Key_R) { statsWin.sys.refreshControls(); event.accepted = true; }
        }
    }

    GlassCard {
        id: statsCard
        theme: statsWin.theme
        highlighted: true
        width: 420
        height: statsCol.implicitHeight + 36
        x: statsWin.dragged ? statsWin.cardX : Math.round((parent.width - width) / 2)
        y: statsWin.dragged ? statsWin.cardY : 76

        MouseArea {
            anchors.fill: parent
            cursorShape: statsWin.dragActive ? Qt.ClosedHandCursor : Qt.ArrowCursor
            onPressed: mouse => {
                const pt = mapToItem(statsWin.contentItem, mouse.x, mouse.y);
                if (!statsWin.dragged) { statsWin.cardX = statsCard.x; statsWin.cardY = statsCard.y; }
                statsWin.dragGrabX = pt.x - statsCard.x;
                statsWin.dragGrabY = pt.y - statsCard.y;
                statsWin.dragActive = true;
            }
            onPositionChanged: mouse => {
                if (!pressed) return;
                const pt = mapToItem(statsWin.contentItem, mouse.x, mouse.y);
                statsWin.dragged = true;
                statsWin.cardX = Math.max(12, Math.min(statsWin.width - statsCard.width - 12, pt.x - statsWin.dragGrabX));
                statsWin.cardY = Math.max(12, Math.min(statsWin.height - statsCard.height - 12, pt.y - statsWin.dragGrabY));
            }
            onReleased: statsWin.dragActive = false
            onDoubleClicked: { statsWin.dragged = false; statsWin.dragActive = false; }
        }

        Column {
            id: statsCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 18
            spacing: 12

            Text {
                text: "󰄪  System"
                font.family: statsWin.theme.fontFamily
                font.pixelSize: statsWin.theme.titleSize
                font.weight: Font.DemiBold
                color: statsWin.theme.text
            }

            // CPU bar
            Rectangle {
                width: parent.width; height: 54; radius: statsWin.theme.itemRadius
                color: statsWin.theme.controlBg; border.width: 1; border.color: statsWin.theme.rimBorder
                Column {
                    anchors.fill: parent; anchors.margins: 12; spacing: 6
                    Item {
                        width: parent.width; height: 14
                        Text { anchors.left: parent.left; text: "CPU"; font.family: statsWin.theme.monoFamily; font.pixelSize: 11; color: statsWin.theme.secondary }
                        Text { anchors.right: parent.right; text: statsWin.sys.cpuPercent + "%"; font.family: statsWin.theme.monoFamily; font.pixelSize: 12; font.bold: true; color: statsWin.theme.accent }
                    }
                    Rectangle {
                        width: parent.width; height: 6; radius: 3; color: statsWin.theme.sliderTrack
                        Rectangle { height: parent.height; width: Math.max(6, parent.width * statsWin.sys.cpuPercent / 100); radius: 3; color: statsWin.theme.accent }
                    }
                }
            }

            // RAM bar
            Rectangle {
                width: parent.width; height: 54; radius: statsWin.theme.itemRadius
                color: statsWin.theme.controlBg; border.width: 1; border.color: statsWin.theme.rimBorder
                Column {
                    anchors.fill: parent; anchors.margins: 12; spacing: 6
                    Item {
                        width: parent.width; height: 14
                        Text { anchors.left: parent.left; text: "Memory (" + statsWin.sys.ramUsedText + ")"; font.family: statsWin.theme.monoFamily; font.pixelSize: 11; color: statsWin.theme.secondary }
                        Text { anchors.right: parent.right; text: statsWin.sys.ramPercent + "%"; font.family: statsWin.theme.monoFamily; font.pixelSize: 12; font.bold: true; color: statsWin.theme.purple }
                    }
                    Rectangle {
                        width: parent.width; height: 6; radius: 3; color: statsWin.theme.sliderTrack
                        Rectangle { height: parent.height; width: Math.max(6, parent.width * statsWin.sys.ramPercent / 100); radius: 3; color: statsWin.theme.purple }
                    }
                }
            }

            // Battery bar (if laptop)
            Rectangle {
                visible: statsWin.sys.hasBattery
                width: parent.width; height: 54; radius: statsWin.theme.itemRadius
                color: statsWin.theme.controlBg; border.width: 1; border.color: statsWin.theme.rimBorder
                Column {
                    anchors.fill: parent; anchors.margins: 12; spacing: 6
                    Item {
                        width: parent.width; height: 14
                        Text { anchors.left: parent.left; text: statsWin.sys.batteryCharging ? "Battery (Charging)" : "Battery"; font.family: statsWin.theme.monoFamily; font.pixelSize: 11; color: statsWin.theme.secondary }
                        Text { anchors.right: parent.right; text: Math.round(statsWin.sys.batteryPercent) + "%"; font.family: statsWin.theme.monoFamily; font.pixelSize: 12; font.bold: true; color: statsWin.theme.green }
                    }
                    Rectangle {
                        width: parent.width; height: 6; radius: 3; color: statsWin.theme.sliderTrack
                        Rectangle { height: parent.height; width: Math.max(6, parent.width * statsWin.sys.batteryPercent / 100); radius: 3; color: statsWin.theme.green }
                    }
                }
            }

            // Load + Uptime footer
            Row {
                width: parent.width
                spacing: 12
                Text {
                    text: "Load: " + (statsWin.sys.loadAvgText || "—")
                    font.family: statsWin.theme.monoFamily
                    font.pixelSize: 11
                    color: statsWin.theme.muted
                }
                Text {
                    text: "·  Up: " + (statsWin.sys.uptimeText || "—")
                    font.family: statsWin.theme.monoFamily
                    font.pixelSize: 11
                    color: statsWin.theme.muted
                }
            }
        }
    }
}
