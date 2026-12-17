// Frosted-glass Audio Mixer & Output Device Switcher (click Sound button in Control Center).
import QtQuick
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: mixerWin

    required property var shell
    required property var theme
    required property var sys

    screen: shell.activeScreen
    visible: shell.activeOverlay === "mixer"

    anchors { top: true; bottom: true; left: true; right: true }

    color: "transparent"
    WlrLayershell.namespace: "darkrader-mixer"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    property int selectedIndex: 0
    property bool dragged: false
    property bool dragActive: false
    property real cardX: 0
    property real cardY: 76
    property real dragGrabX: 0
    property real dragGrabY: 0

    readonly property int micRowIndex: sys.micReady ? 1 : -1
    readonly property int outputStartIndex: sys.micReady ? 2 : 1
    readonly property int totalRows: outputStartIndex + sys.audioOutputs.length

    Region { id: cardMask; item: mixerCard }
    Region { id: fullMask; item: mixerWin.contentItem }
    mask: Region { regions: !mixerWin.visible ? [] : (mixerWin.dragged && !mixerWin.dragActive) ? [cardMask] : [fullMask] }

    onVisibleChanged: {
        if (visible) {
            selectedIndex = 0;
            dragged = false;
            dragActive = false;
            keyScope.forceActiveFocus();
        }
    }

    onTotalRowsChanged: {
        if (selectedIndex >= totalRows) selectedIndex = Math.max(0, totalRows - 1);
    }

    function nudgeCard(dx, dy) {
        if (!dragged) { cardX = mixerCard.x; cardY = mixerCard.y; }
        dragged = true;
        cardX = Math.max(12, Math.min(mixerWin.width - mixerCard.width - 12, cardX + dx));
        cardY = Math.max(12, Math.min(mixerWin.height - mixerCard.height - 12, cardY + dy));
    }

    function stepRow(delta) {
        if (totalRows <= 0) return;
        selectedIndex = (selectedIndex + delta + totalRows) % totalRows;
    }

    function adjustSlider(delta) {
        if (selectedIndex === 0) {
            sys.adjustAudioVolume(delta);
        } else if (selectedIndex === micRowIndex) {
            sys.setMicVolume(Math.max(0, Math.min(1, sys.micVolume + delta)));
        }
    }

    function activateRow() {
        if (selectedIndex === 0) {
            sys.toggleAudioMute();
        } else if (selectedIndex === micRowIndex) {
            sys.toggleMicMute();
        } else {
            const dev = sys.audioOutputs[selectedIndex - outputStartIndex];
            if (dev) sys.selectAudioOutput(dev);
        }
    }

    Rectangle {
        anchors.fill: parent
        visible: !mixerWin.dragged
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
        Keys.onReturnPressed: mixerWin.activateRow()
        Keys.onEnterPressed: mixerWin.activateRow()
        Keys.onPressed: event => {
            const alt = !!(event.modifiers & Qt.AltModifier);
            const shift = !!(event.modifiers & Qt.ShiftModifier);
            if (alt) {
                const moveStep = shift ? 16 : 48;
                if (event.key === Qt.Key_Left || event.key === Qt.Key_H) { mixerWin.nudgeCard(-moveStep, 0); event.accepted = true; return; }
                if (event.key === Qt.Key_Right || event.key === Qt.Key_L) { mixerWin.nudgeCard(moveStep, 0); event.accepted = true; return; }
                if (event.key === Qt.Key_Up || event.key === Qt.Key_K) { mixerWin.nudgeCard(0, -moveStep); event.accepted = true; return; }
                if (event.key === Qt.Key_Down || event.key === Qt.Key_J) { mixerWin.nudgeCard(0, moveStep); event.accepted = true; return; }
                if (event.key === Qt.Key_0) { mixerWin.dragged = false; mixerWin.dragActive = false; event.accepted = true; return; }
            }
            const volStep = shift ? 0.02 : 0.05;
            if (event.key === Qt.Key_Down || event.key === Qt.Key_J || event.key === Qt.Key_Tab) { mixerWin.stepRow(1); event.accepted = true; }
            else if (event.key === Qt.Key_Up || event.key === Qt.Key_K || event.key === Qt.Key_Backtab) { mixerWin.stepRow(-1); event.accepted = true; }
            else if (event.key === Qt.Key_Left || event.key === Qt.Key_H || event.key === Qt.Key_Minus) { mixerWin.adjustSlider(-volStep); event.accepted = true; }
            else if (event.key === Qt.Key_Right || event.key === Qt.Key_L || event.key === Qt.Key_Plus || event.key === Qt.Key_Equal) { mixerWin.adjustSlider(volStep); event.accepted = true; }
            else if (event.key === Qt.Key_Space) { mixerWin.activateRow(); event.accepted = true; }
            else if (event.key === Qt.Key_M) {
                if (mixerWin.selectedIndex === mixerWin.micRowIndex) mixerWin.sys.toggleMicMute();
                else mixerWin.sys.toggleAudioMute();
                event.accepted = true;
            }
        }
    }

    GlassCard {
        id: mixerCard
        theme: mixerWin.theme
        highlighted: true
        width: 440
        height: mixerCol.implicitHeight + 36
        x: mixerWin.dragged ? mixerWin.cardX : Math.round((parent.width - width) / 2)
        y: mixerWin.dragged ? mixerWin.cardY : 76

        MouseArea {
            anchors.fill: parent
            cursorShape: mixerWin.dragActive ? Qt.ClosedHandCursor : Qt.ArrowCursor
            onPressed: mouse => {
                const pt = mapToItem(mixerWin.contentItem, mouse.x, mouse.y);
                if (!mixerWin.dragged) { mixerWin.cardX = mixerCard.x; mixerWin.cardY = mixerCard.y; }
                mixerWin.dragGrabX = pt.x - mixerCard.x;
                mixerWin.dragGrabY = pt.y - mixerCard.y;
                mixerWin.dragActive = true;
            }
            onPositionChanged: mouse => {
                if (!pressed) return;
                const pt = mapToItem(mixerWin.contentItem, mouse.x, mouse.y);
                mixerWin.dragged = true;
                mixerWin.cardX = Math.max(12, Math.min(mixerWin.width - mixerCard.width - 12, pt.x - mixerWin.dragGrabX));
                mixerWin.cardY = Math.max(12, Math.min(mixerWin.height - mixerCard.height - 12, pt.y - mixerWin.dragGrabY));
            }
            onReleased: mixerWin.dragActive = false
            onDoubleClicked: { mixerWin.dragged = false; mixerWin.dragActive = false; }
        }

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
                readonly property bool focused: mixerWin.selectedIndex === 0
                width: parent.width
                height: 46
                radius: mixerWin.theme.controlRadius
                color: focused ? mixerWin.theme.selectedTop : mixerWin.theme.controlBg
                border.width: focused ? 2 : 1
                border.color: focused ? mixerWin.theme.accent : mixerWin.theme.rimBorder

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
                readonly property bool focused: mixerWin.selectedIndex === mixerWin.micRowIndex
                visible: mixerWin.sys.micReady
                width: parent.width
                height: 46
                radius: mixerWin.theme.controlRadius
                color: focused ? mixerWin.theme.selectedTop : mixerWin.theme.controlBg
                border.width: focused ? 2 : 1
                border.color: focused ? mixerWin.theme.purple : mixerWin.theme.rimBorder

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
                        required property int index
                        readonly property bool isCurrent: mixerWin.sys.audioSink && modelData.id === mixerWin.sys.audioSink.id
                        readonly property bool focused: mixerWin.selectedIndex === (mixerWin.outputStartIndex + index)

                        width: parent.width
                        height: 38
                        radius: mixerWin.theme.itemRadius
                        color: isCurrent || focused
                            ? mixerWin.theme.selectedTop
                            : outMa.containsMouse
                                ? mixerWin.theme.buttonHover
                                : mixerWin.theme.controlBg
                        border.width: focused ? 2 : 1
                        border.color: focused
                            ? mixerWin.theme.accent
                            : isCurrent ? mixerWin.theme.accentBorder : mixerWin.theme.rimBorder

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
