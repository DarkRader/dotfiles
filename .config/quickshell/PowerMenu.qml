// ExposedCat-inspired warm-glass Power & Session Menu (Super+M).
import QtQuick
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: power

    required property var shell
    required property var theme

    visible: shell.activeOverlay === "power"

    anchors { top: true; bottom: true; left: true; right: true }

    color: "transparent"
    WlrLayershell.namespace: "darkrader-power"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    onVisibleChanged: {
        if (visible) keyScope.forceActiveFocus();
    }

    readonly property var actions: [
        { label: "Log Out",  icon: "󰍃", accent: theme.accent, cmd: ["sh", "-c", "uwsm stop || hyprctl dispatch exit"] },
        { label: "Suspend",  icon: "󰤄", accent: theme.blue,   cmd: ["systemctl", "suspend"] },
        { label: "Reboot",   icon: "󰜉", accent: theme.amber,  cmd: ["systemctl", "reboot"] },
        { label: "Shutdown", icon: "⏻", accent: theme.red,    cmd: ["systemctl", "poweroff"] },
    ]

    Rectangle {
        anchors.fill: parent
        color: "#55120d0a"
        MouseArea {
            anchors.fill: parent
            onClicked: power.shell.closeOverlays()
        }
    }

    Item {
        id: keyScope
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: power.shell.closeOverlays()
    }

    GlassCard {
        theme: power.theme
        highlighted: true
        anchors.centerIn: parent
        width: buttonsRow.implicitWidth + 44
        height: 128

        MouseArea { anchors.fill: parent }

        Row {
            id: buttonsRow
            anchors.centerIn: parent
            spacing: 14

            Repeater {
                model: power.actions

                Rectangle {
                    required property var modelData
                    width: 106
                    height: 86
                    radius: power.theme.tileRadius
                    color: btnMa.containsMouse
                        ? power.theme.buttonHover
                        : modelData.label === "Shutdown"
                            ? power.theme.powerFill
                            : power.theme.controlBg
                    border.width: 1
                    border.color: btnMa.containsMouse ? modelData.accent : power.theme.rimBorder

                    Column {
                        anchors.centerIn: parent
                        spacing: 6

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: modelData.icon
                            font.family: power.theme.monoFamily
                            font.pixelSize: 22
                            color: modelData.accent
                        }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: modelData.label
                            font.family: power.theme.fontFamily
                            font.pixelSize: power.theme.smallSize
                            color: power.theme.text
                        }
                    }

                    MouseArea {
                        id: btnMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            power.shell.closeOverlays();
                            power.shell.runCommand(modelData.cmd);
                        }
                    }
                }
            }
        }
    }
}
