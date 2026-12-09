// Frosted-glass System Statistics popup (click Activity button in Control Center).
import QtQuick
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: statsWin

    required property var shell
    required property var theme
    required property var sys

    visible: shell.activeOverlay === "stats"

    anchors { top: true; bottom: true; left: true; right: true }

    color: "transparent"
    WlrLayershell.namespace: "darkrader-stats"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    onVisibleChanged: {
        if (visible) {
            sys.refreshControls();
            keyScope.forceActiveFocus();
        }
    }

    Rectangle {
        anchors.fill: parent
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
    }

    GlassCard {
        theme: statsWin.theme
        highlighted: true
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: 76
        width: 420
        height: statsCol.implicitHeight + 36

        MouseArea { anchors.fill: parent }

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
