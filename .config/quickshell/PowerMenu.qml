// Frosted-glass Power & Session Menu (Super+M).
import QtQuick
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: power

    required property var shell
    required property var theme

    screen: shell.activeScreen
    visible: shell.activeOverlay === "power"

    anchors { top: true; bottom: true; left: true; right: true }

    color: "transparent"
    WlrLayershell.namespace: "darkrader-power"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    property int selectedIndex: 0

    onVisibleChanged: {
        if (visible) {
            selectedIndex = 0;
            keyScope.forceActiveFocus();
        }
    }

    readonly property var actions: [
        { label: "Lock",     icon: "󰌾", accent: theme.accent, cmd: ["loginctl", "lock-session"] },
        { label: "Log Out",  icon: "󰍃", accent: theme.accent, cmd: ["sh", "-c", "uwsm stop || hyprctl dispatch exit"] },
        { label: "Suspend",  icon: "󰤄", accent: theme.purple, cmd: ["systemctl", "suspend"] },
        { label: "Reboot",   icon: "󰜉", accent: theme.amber,  cmd: ["systemctl", "reboot"] },
        { label: "Shutdown", icon: "⏻", accent: theme.red,    cmd: ["systemctl", "poweroff"] },
    ]

    function triggerSelected() {
        const act = actions[selectedIndex];
        if (!act) return;
        shell.closeOverlays();
        shell.runCommand(act.cmd);
    }

    Rectangle {
        anchors.fill: parent
        color: power.theme.backdropStrong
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
        Keys.onReturnPressed: power.triggerSelected()
        Keys.onEnterPressed: power.triggerSelected()
        Keys.onPressed: event => {
            const n = power.actions.length;
            if (event.key === Qt.Key_Left || event.key === Qt.Key_H || event.key === Qt.Key_Backtab) {
                power.selectedIndex = (power.selectedIndex - 1 + n) % n;
                event.accepted = true;
            } else if (event.key === Qt.Key_Right || event.key === Qt.Key_L || event.key === Qt.Key_Tab) {
                power.selectedIndex = (power.selectedIndex + 1) % n;
                event.accepted = true;
            } else if (event.key === Qt.Key_Space) {
                power.triggerSelected();
                event.accepted = true;
            }
        }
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
                    required property int index
                    readonly property bool selected: index === power.selectedIndex
                    width: 106
                    height: 86
                    radius: power.theme.tileRadius
                    color: btnMa.containsMouse || selected
                        ? power.theme.buttonHover
                        : modelData.label === "Shutdown"
                            ? power.theme.powerFill
                            : power.theme.controlBg
                    border.width: selected ? 2 : 1
                    border.color: btnMa.containsMouse || selected ? modelData.accent : power.theme.rimBorder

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
                        onEntered: power.selectedIndex = index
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
