// Frosted-glass Clipboard History overlay (Super+Shift+V).
// Backed by cliphist + wl-copy (managed declaratively in nix/linux/modules/hyprland.nix).
import QtQuick
import Quickshell
import Quickshell.Io
import "../components"

OverlayWindow {
    id: clipWin

    overlayName: "clipboard"
    cardWidth: Math.min(580, width - 48)
    cardHeight: 480

    property var entries: []
    property string query: ""
    property int selectedIndex: 0

    onVisibleChanged: {
        if (visible) {
            query = "";
            selectedIndex = 0;
            listProc.running = true;
            filterInput.forceActiveFocus();
        }
    }

    readonly property var filtered: {
        const q = query.trim().toLowerCase();
        if (!q) return entries;
        return entries.filter(e => e.preview.toLowerCase().includes(q));
    }

    onFilteredChanged: {
        if (selectedIndex >= filtered.length) selectedIndex = Math.max(0, filtered.length - 1);
    }

    function selectEntry(entry) {
        if (!entry) return;
        shell.closeOverlays();
        Quickshell.execDetached(["sh", "-c", "printf '%s\\n' \"$1\" | cliphist decode | wl-copy", "--", entry.raw]);
    }

    Process {
        id: listProc
        command: ["sh", "-c", "cliphist list | head -n 60"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split("\n").filter(l => l.trim().length > 0);
                clipWin.entries = lines.map(line => {
                    const tab = line.indexOf("\t");
                    return {
                        raw: line,
                        id: tab >= 0 ? line.slice(0, tab) : "",
                        preview: tab >= 0 ? line.slice(tab + 1) : line,
                    };
                });
            }
        }
    }

    Column {
        anchors.fill: parent
        anchors.margins: 18
        spacing: 12

        // Header
        Item {
            width: parent.width
            height: 28

                Text {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    text: "󰅌  Clipboard History"
                    font.family: clipWin.theme.fontFamily
                    font.pixelSize: clipWin.theme.titleSize
                    font.weight: Font.DemiBold
                    color: clipWin.theme.text
                }

                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    Rectangle {
                        width: 64; height: 24; radius: 12
                        color: clearMa.containsMouse ? clipWin.theme.powerFillHover : clipWin.theme.powerFill
                        Text {
                            anchors.centerIn: parent
                            text: "Clear"
                            font.family: clipWin.theme.fontFamily
                            font.pixelSize: 11
                            color: clipWin.theme.red
                        }
                        MouseArea {
                            id: clearMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                Quickshell.execDetached(["cliphist", "wipe"]);
                                clipWin.entries = [];
                            }
                        }
                    }

                    Rectangle {
                        visible: clipWin.dragged
                        width: 24; height: 24; radius: 12
                        color: closeBtnMa.containsMouse ? clipWin.theme.buttonHover : clipWin.theme.buttonBg
                        Text {
                            anchors.centerIn: parent
                            text: "✕"
                            font.family: clipWin.theme.monoFamily
                            font.pixelSize: 10
                            color: clipWin.theme.text
                        }
                        MouseArea {
                            id: closeBtnMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: clipWin.shell.closeOverlays()
                        }
                    }
                }
            }

            Rectangle {
                width: parent.width
                height: 40
                radius: clipWin.theme.controlRadius
                color: clipWin.theme.controlBg
                border.width: 1
                border.color: clipWin.theme.rimBorder

                TextInput {
                    id: filterInput
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    verticalAlignment: Text.AlignVCenter
                    font.family: clipWin.theme.fontFamily
                    font.pixelSize: clipWin.theme.fontSize
                    color: clipWin.theme.text
                    selectionColor: clipWin.theme.accent
                    selectedTextColor: clipWin.theme.inkOnAccent
                    clip: true
                    text: clipWin.query
                    onTextChanged: { clipWin.query = text; clipWin.selectedIndex = 0; }

                    Keys.onEscapePressed: clipWin.shell.closeOverlays()
                    Keys.onReturnPressed: clipWin.selectEntry(clipWin.filtered[clipWin.selectedIndex])
                    Keys.onEnterPressed: clipWin.selectEntry(clipWin.filtered[clipWin.selectedIndex])
                    Keys.onPressed: event => {
                        const alt = !!(event.modifiers & Qt.AltModifier);
                        const ctrl = !!(event.modifiers & (Qt.ControlModifier | Qt.MetaModifier));
                        const shift = !!(event.modifiers & Qt.ShiftModifier);
                        if (alt) {
                            const moveStep = shift ? 16 : 48;
                            if (event.key === Qt.Key_Left || event.key === Qt.Key_H) { clipWin.nudgeCard(-moveStep, 0); event.accepted = true; return; }
                            if (event.key === Qt.Key_Right || event.key === Qt.Key_L) { clipWin.nudgeCard(moveStep, 0); event.accepted = true; return; }
                            if (event.key === Qt.Key_Up || event.key === Qt.Key_K) { clipWin.nudgeCard(0, -moveStep); event.accepted = true; return; }
                            if (event.key === Qt.Key_Down || event.key === Qt.Key_J) { clipWin.nudgeCard(0, moveStep); event.accepted = true; return; }
                            if (event.key === Qt.Key_0) { clipWin.dragged = false; clipWin.dragActive = false; event.accepted = true; return; }
                        }
                        if (event.key === Qt.Key_Down || (ctrl && (event.key === Qt.Key_J || event.key === Qt.Key_N))) {
                            if (clipWin.filtered.length > 0) {
                                clipWin.selectedIndex = (clipWin.selectedIndex + 1) % clipWin.filtered.length;
                                clipList.positionViewAtIndex(clipWin.selectedIndex, ListView.Contain);
                            }
                            event.accepted = true;
                        } else if (event.key === Qt.Key_Up || (ctrl && (event.key === Qt.Key_K || event.key === Qt.Key_P))) {
                            if (clipWin.filtered.length > 0) {
                                clipWin.selectedIndex = (clipWin.selectedIndex - 1 + clipWin.filtered.length) % clipWin.filtered.length;
                                clipList.positionViewAtIndex(clipWin.selectedIndex, ListView.Contain);
                            }
                            event.accepted = true;
                        }
                    }

                    Text {
                        anchors.fill: parent
                        verticalAlignment: Text.AlignVCenter
                        text: "Filter clipboard entries..."
                        font: parent.font
                        color: clipWin.theme.muted
                        visible: parent.text.length === 0
                    }
                }
            }

            // Empty state
            Text {
                visible: clipWin.filtered.length === 0
                width: parent.width
                height: parent.height - 104
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                text: "No clipboard entries"
                font.family: clipWin.theme.fontFamily
                font.pixelSize: clipWin.theme.fontSize
                color: clipWin.theme.muted
            }

            ListView {
                id: clipList
                visible: clipWin.filtered.length > 0
                width: parent.width
                height: parent.height - 104
                clip: true
                spacing: 6
                model: clipWin.filtered

                delegate: Rectangle {
                    required property var modelData
                    required property int index
                    readonly property bool selected: index === clipWin.selectedIndex

                    width: clipList.width
                    height: 44
                    radius: clipWin.theme.itemRadius
                    color: selected
                        ? clipWin.theme.selectedTop
                        : rowMa.containsMouse
                            ? clipWin.theme.buttonHover
                            : clipWin.theme.controlBg
                    border.width: 1
                    border.color: selected ? clipWin.theme.accentBorder : clipWin.theme.rimBorder

                    Text {
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        verticalAlignment: Text.AlignVCenter
                        text: modelData.preview
                        elide: Text.ElideRight
                        font.family: clipWin.theme.monoFamily
                        font.pixelSize: 12
                        color: selected ? clipWin.theme.accentInk : clipWin.theme.text
                    }

                    MouseArea {
                        id: rowMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: clipWin.selectedIndex = index
                        onClicked: clipWin.selectEntry(modelData)
                    }
                }
            }
        }
}
