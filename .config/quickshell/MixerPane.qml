// Frosted-glass Audio Mixer & Output Device Switcher (click Sound button in Control Center).
import QtQuick
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: mixerWin

    required property var shell
    required property var theme
    required property var sys

    visible: shell.activeOverlay === "mixer"

    anchors { top: true; bottom: true; left: true; right: true }

    color: "transparent"
    WlrLayershell.namespace: "darkrader-mixer"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    onVisibleChanged: {
        if (visible) keyScope.forceActiveFocus();
    }

    Rectangle {
        anchors.fill: parent
        color: mixerWin.theme.backdrop
        MouseArea {
            anchors.fill: parent
            onClicked: mixerWin.shell.closeOverlays()
        }
    }

    Item {
        id: keyScope
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: mixerWin.shell.closeOverlays()
    }

    GlassCard {
        theme: mixerWin.theme
        highlighted: true
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: 76
        width: 440
        height: mixerCol.implicitHeight + 36

        MouseArea { anchors.fill: parent }

        Column {
            id: mixerCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 18
            spacing: 14

            // Header
            Row {
                width: parent.width
                spacing: 8

                Text {
                    text: "󰕾  Sound"
                    font.family: mixerWin.theme.fontFamily
                    font.pixelSize: mixerWin.theme.titleSize
                    font.weight: Font.DemiBold
                    color: mixerWin.theme.text
                }
            }

            // Output Volume Slider
            Rectangle {
                width: parent.width
                height: 46
                radius: mixerWin.theme.controlRadius
                color: mixerWin.theme.controlBg
                border.width: 1
                border.color: mixerWin.theme.rimBorder

                Row {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    spacing: 12

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: mixerWin.sys.audioMuted ? "󰖁" : "󰕾"
                        font.family: mixerWin.theme.monoFamily
                        font.pixelSize: 16
                        color: mixerWin.sys.audioMuted ? mixerWin.theme.red : mixerWin.theme.accent

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: mixerWin.sys.toggleAudioMute()
                        }
                    }

                    Item {
                        width: parent.width - 78
                        height: 24
                        anchors.verticalCenter: parent.verticalCenter

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width
                            height: 8
                            radius: 4
                            color: mixerWin.theme.sliderTrack

                            Rectangle {
                                height: parent.height
                                width: mixerWin.sys.audioMuted
                                    ? 0
                                    : Math.max(8, parent.width * Math.min(1, mixerWin.sys.audioVolume))
                                radius: 4
                                color: mixerWin.theme.accent
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onPressed: mouse => mixerWin.sys.setAudioVolume(mouse.x / width)
                            onPositionChanged: mouse => { if (pressed) mixerWin.sys.setAudioVolume(mouse.x / width); }
                        }
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 38
                        horizontalAlignment: Text.AlignRight
                        text: mixerWin.sys.audioMuted ? "MUTE" : (Math.round(mixerWin.sys.audioVolume * 100) + "%")
                        font.family: mixerWin.theme.monoFamily
                        font.pixelSize: 11
                        color: mixerWin.sys.audioMuted ? mixerWin.theme.red : mixerWin.theme.secondary
                    }
                }
            }

            // Microphone Volume Slider
            Rectangle {
                visible: mixerWin.sys.micReady
                width: parent.width
                height: 46
                radius: mixerWin.theme.controlRadius
                color: mixerWin.theme.controlBg
                border.width: 1
                border.color: mixerWin.theme.rimBorder

                Row {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    spacing: 12

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: mixerWin.sys.micMuted ? "󰍭" : "󰍬"
                        font.family: mixerWin.theme.monoFamily
                        font.pixelSize: 16
                        color: mixerWin.sys.micMuted ? mixerWin.theme.red : mixerWin.theme.purple

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: mixerWin.sys.toggleMicMute()
                        }
                    }

                    Item {
                        width: parent.width - 78
                        height: 24
                        anchors.verticalCenter: parent.verticalCenter

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width
                            height: 8
                            radius: 4
                            color: mixerWin.theme.sliderTrack

                            Rectangle {
                                height: parent.height
                                width: mixerWin.sys.micMuted
                                    ? 0
                                    : Math.max(8, parent.width * Math.min(1, mixerWin.sys.micVolume))
                                radius: 4
                                color: mixerWin.theme.purple
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onPressed: mouse => mixerWin.sys.setMicVolume(mouse.x / width)
                            onPositionChanged: mouse => { if (pressed) mixerWin.sys.setMicVolume(mouse.x / width); }
                        }
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 38
                        horizontalAlignment: Text.AlignRight
                        text: mixerWin.sys.micMuted ? "MUTE" : (Math.round(mixerWin.sys.micVolume * 100) + "%")
                        font.family: mixerWin.theme.monoFamily
                        font.pixelSize: 11
                        color: mixerWin.sys.micMuted ? mixerWin.theme.red : mixerWin.theme.secondary
                    }
                }
            }

            // Output Device Picker (switch between Speakers, AirPods, HDMI, etc.)
            Column {
                visible: mixerWin.sys.audioOutputs.length > 0
                width: parent.width
                spacing: 6

                Text {
                    text: "Output Device"
                    font.family: mixerWin.theme.fontFamily
                    font.pixelSize: mixerWin.theme.smallSize
                    color: mixerWin.theme.muted
                }

                Repeater {
                    model: mixerWin.sys.audioOutputs

                    Rectangle {
                        required property var modelData
                        readonly property bool isCurrent: mixerWin.sys.audioSink && modelData.id === mixerWin.sys.audioSink.id

                        width: parent.width
                        height: 38
                        radius: mixerWin.theme.itemRadius
                        color: isCurrent
                            ? mixerWin.theme.selectedTop
                            : outMa.containsMouse
                                ? mixerWin.theme.buttonHover
                                : mixerWin.theme.controlBg
                        border.width: 1
                        border.color: isCurrent ? mixerWin.theme.accentBorder : mixerWin.theme.rimBorder

                        Row {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            spacing: 10

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: isCurrent ? "󰄬" : "󰓃"
                                font.family: mixerWin.theme.monoFamily
                                font.pixelSize: 13
                                color: isCurrent ? mixerWin.theme.accent : mixerWin.theme.muted
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width - 28
                                text: modelData.description || modelData.name || "Audio Output"
                                elide: Text.ElideRight
                                font.family: mixerWin.theme.fontFamily
                                font.pixelSize: mixerWin.theme.fontSize
                                font.weight: isCurrent ? Font.DemiBold : Font.Normal
                                color: isCurrent ? mixerWin.theme.accentInk : mixerWin.theme.text
                            }
                        }

                        MouseArea {
                            id: outMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: mixerWin.sys.selectAudioOutput(modelData)
                        }
                    }
                }
            }
        }
    }
}
