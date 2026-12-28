// Floating frosted-glass OSDs:
// - Top: macOS-style Volume pill & full Now Playing card (Super+Ctrl+N)
// - Bottom: Raycast/Vicinae-style compact action toast pill for Play/Pause, Next, Prev, and Seek
import QtQuick
import Quickshell
import Quickshell.Wayland
import "../components"

Scope {
    id: osdRoot

    required property var shell
    required property var theme
    required property var sys

    property string mode: ""        // "", "volume", "nowPlaying", "toast"
    property string mediaAction: "" // "Now Playing" / "Paused" for top card
    property string toastIcon: ""   // icon glyph for bottom toast
    property string toastLabel: ""  // short label for bottom toast
    property bool showing: false
    property bool armed: false

    // Ignore initial PipeWire property hydration right after Quickshell boots
    Timer {
        interval: 1200
        running: true
        onTriggered: osdRoot.armed = true
    }

    Timer {
        id: hideTimer
        interval: 1600
        onTriggered: {
            osdRoot.showing = false;
            osdRoot.mode = "";
        }
    }

    function showVolume() {
        if (!armed) return;
        mode = "volume";
        showing = true;
        hideTimer.interval = 1600;
        hideTimer.restart();
    }

    function showNowPlaying(label) {
        mode = "nowPlaying";
        mediaAction = label || "Now Playing";
        showing = true;
        hideTimer.interval = 2600;
        hideTimer.restart();
    }

    function showToast(icon, label) {
        mode = "toast";
        toastIcon = icon || "󰎈";
        toastLabel = label || "";
        showing = true;
        hideTimer.interval = 1300;
        hideTimer.restart();
    }

    // Automatically pop up Volume OSD whenever volume or mute changes
    Connections {
        target: osdRoot.sys
        function onAudioVolumeChanged() { osdRoot.showVolume(); }
        function onAudioMutedChanged() { osdRoot.showVolume(); }
    }

    function volumeIcon() {
        if (sys.audioMuted || sys.audioVolume <= 0.001) return "󰖁";
        if (sys.audioVolume < 0.34) return "󰕿";
        if (sys.audioVolume < 0.68) return "󰖀";
        return "󰕾";
    }

    // 1. Top OSD: Volume pill + Now Playing card (Super+Ctrl+N)
    PanelWindow {
        screen: osdRoot.shell.primaryScreen
        visible: osdRoot.showing && (osdRoot.mode === "volume" || osdRoot.mode === "nowPlaying")

        anchors { top: true }
        margins { top: osdRoot.theme.barHeight + osdRoot.theme.barTopMargin + 14 }

        exclusiveZone: 0
        color: "transparent"
        implicitWidth: osdRoot.mode === "nowPlaying" ? 344 : 236
        implicitHeight: osdRoot.mode === "nowPlaying" ? 84 : 50

        WlrLayershell.namespace: "darkrader-osd"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        mask: Region {}

        // Volume OSD Pill
        GlassCard {
            visible: osdRoot.mode === "volume"
            theme: osdRoot.theme
            compact: true
            highlighted: true
            anchors.fill: parent
            radius: 25

            Row {
                anchors.fill: parent
                anchors.leftMargin: 16
                anchors.rightMargin: 16
                spacing: 12

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: osdRoot.volumeIcon()
                    font.family: osdRoot.theme.monoFamily
                    font.pixelSize: 17
                    color: osdRoot.sys.audioMuted ? osdRoot.theme.red : osdRoot.theme.accent
                }

                Rectangle {
                    width: parent.width - 78
                    height: 7
                    radius: 3.5
                    anchors.verticalCenter: parent.verticalCenter
                    color: osdRoot.theme.sliderTrack

                    Rectangle {
                        height: parent.height
                        width: osdRoot.sys.audioMuted
                            ? 0
                            : Math.max(7, parent.width * Math.min(1, osdRoot.sys.audioVolume))
                        radius: 3.5
                        color: osdRoot.theme.accent

                        Behavior on width {
                            NumberAnimation { duration: 90; easing.type: Easing.OutCubic }
                        }
                    }
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 38
                    horizontalAlignment: Text.AlignRight
                    text: osdRoot.sys.audioMuted ? "MUTE" : (Math.round(osdRoot.sys.audioVolume * 100) + "%")
                    font.family: osdRoot.theme.monoFamily
                    font.pixelSize: 11
                    font.bold: true
                    color: osdRoot.sys.audioMuted ? osdRoot.theme.red : osdRoot.theme.text
                }
            }
        }

        // Full Now Playing Card (Super+Ctrl+N)
        GlassCard {
            visible: osdRoot.mode === "nowPlaying"
            theme: osdRoot.theme
            warmTile: true
            highlighted: true
            anchors.fill: parent
            radius: 20

            Row {
                anchors.fill: parent
                anchors.margins: 12
                spacing: 12

                Rectangle {
                    width: 56
                    height: 56
                    radius: 13
                    anchors.verticalCenter: parent.verticalCenter
                    color: osdRoot.theme.accentFill
                    border.width: 1
                    border.color: osdRoot.theme.rimBorder
                    clip: true

                    Image {
                        anchors.fill: parent
                        source: osdRoot.sys.mediaArtUrl
                        fillMode: Image.PreserveAspectCrop
                        visible: status === Image.Ready && !!osdRoot.sys.mediaArtUrl
                    }

                    Text {
                        anchors.centerIn: parent
                        text: osdRoot.sys.mediaPlaying ? "󰎈" : "󰏤"
                        font.family: osdRoot.theme.monoFamily
                        font.pixelSize: 22
                        color: osdRoot.theme.accent
                        visible: !osdRoot.sys.mediaArtUrl
                    }
                }

                Column {
                    width: parent.width - 70
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 3

                    Row {
                        width: parent.width
                        spacing: 8

                        Text {
                            text: osdRoot.sys.mediaPlayer
                                ? (osdRoot.mediaAction || (osdRoot.sys.mediaPlaying ? "Playing" : "Paused"))
                                : "No Media"
                            font.family: osdRoot.theme.monoFamily
                            font.pixelSize: 10
                            font.bold: true
                            color: osdRoot.theme.accent
                        }

                        Text {
                            visible: !!osdRoot.sys.mediaPlayerName
                            text: "· " + osdRoot.sys.mediaPlayerName
                            elide: Text.ElideRight
                            font.family: osdRoot.theme.fontFamily
                            font.pixelSize: 10
                            color: osdRoot.theme.muted
                        }
                    }

                    Text {
                        width: parent.width
                        text: osdRoot.sys.mediaPlayer ? osdRoot.sys.mediaTitle : "Nothing is playing"
                        elide: Text.ElideRight
                        font.family: osdRoot.theme.fontFamily
                        font.pixelSize: osdRoot.theme.fontSize
                        font.weight: Font.DemiBold
                        color: osdRoot.theme.text
                    }

                    Text {
                        width: parent.width
                        visible: !!osdRoot.sys.mediaArtist
                        text: osdRoot.sys.mediaArtist
                        elide: Text.ElideRight
                        font.family: osdRoot.theme.fontFamily
                        font.pixelSize: osdRoot.theme.smallSize
                        color: osdRoot.theme.secondary
                    }
                }
            }
        }
    }

    // 2. Bottom Raycast/Vicinae-style Action Toast (Play/Pause, Next, Previous, Seek ±10s)
    PanelWindow {
        screen: osdRoot.shell.primaryScreen
        visible: osdRoot.showing && osdRoot.mode === "toast"

        anchors { bottom: true }
        margins { bottom: 38 }

        exclusiveZone: 0
        color: "transparent"
        implicitWidth: Math.max(132, toastRow.implicitWidth + 36)
        implicitHeight: 40

        WlrLayershell.namespace: "darkrader-osd"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        mask: Region {}

        GlassCard {
            theme: osdRoot.theme
            compact: true
            highlighted: true
            anchors.fill: parent
            radius: 20

            Row {
                id: toastRow
                anchors.centerIn: parent
                spacing: 10

                Rectangle {
                    width: 24
                    height: 24
                    radius: 12
                    anchors.verticalCenter: parent.verticalCenter
                    color: osdRoot.theme.accentFill

                    Text {
                        anchors.centerIn: parent
                        text: osdRoot.toastIcon
                        font.family: osdRoot.theme.monoFamily
                        font.pixelSize: 13
                        color: osdRoot.theme.accent
                    }
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: osdRoot.toastLabel
                    font.family: osdRoot.theme.fontFamily
                    font.pixelSize: osdRoot.theme.fontSize
                    font.weight: Font.Medium
                    color: osdRoot.theme.text
                }
            }
        }
    }
}
