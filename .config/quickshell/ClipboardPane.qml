// Frosted-glass Clipboard History overlay (Super+Shift+V).
// Backed by cliphist + wl-copy (managed declaratively in nix/linux/modules/hyprland.nix).
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

PanelWindow {
    id: clip

    required property var shell
    required property var theme

    visible: shell.activeOverlay === "clipboard"

    anchors { top: true; bottom: true; left: true; right: true }

    color: "transparent"
    WlrLayershell.namespace: "darkrader-clipboard"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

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
        // Decode exact entry from cliphist and copy into Wayland clipboard
        Quickshell.execDetached(["sh", "-c", "printf '%s\\n' \"$1\" | cliphist decode | wl-copy", "--", entry.raw]);
    }

    Process {
        id: listProc
        command: ["sh", "-c", "cliphist list | head -n 60"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split("\n").filter(l => l.trim().length > 0);
                clip.entries = lines.map(line => {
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

    Rectangle {
        anchors.fill: parent
        color: clip.theme.backdrop
        MouseArea {
            anchors.fill: parent
            onClicked: clip.shell.closeOverlays()
        }
    }

    GlassCard {
        theme: clip.theme
        highlighted: true
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: 76
        width: Math.min(580, parent.width - 48)
        height: 480

        MouseArea { anchors.fill: parent }

        Column {
            anchors.fill: parent
            anchors.margins: 18
            spacing: 12

            Row {
                width: parent.width
                spacing: 10

                Text {
                    text: "󰅌  Clipboard History"
                    font.family: clip.theme.fontFamily
                    font.pixelSize: clip.theme.titleSize
                    font.weight: Font.DemiBold
                    color: clip.theme.text
                }

                Item { width: parent.width - 230; height: 1 }

                Rectangle {
                    width: 68; height: 24; radius: 12
                    color: clearMa.containsMouse ? clip.theme.powerFillHover : clip.theme.powerFill
                    Text {
                        anchors.centerIn: parent
                        text: "Clear"
                        font.family: clip.theme.fontFamily
                        font.pixelSize: 11
                        color: clip.theme.red
                    }
                    MouseArea {
                        id: clearMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            Quickshell.execDetached(["cliphist", "wipe"]);
                            clip.entries = [];
                        }
                    }
                }
            }

            Rectangle {
                width: parent.width
                height: 40
                radius: clip.theme.controlRadius
                color: clip.theme.controlBg
                border.width: 1
                border.color: clip.theme.rimBorder

                TextInput {
                    id: filterInput
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    verticalAlignment: Text.AlignVCenter
                    font.family: clip.theme.fontFamily
                    font.pixelSize: clip.theme.fontSize
                    color: clip.theme.text
                    selectionColor: clip.theme.accent
                    selectedTextColor: clip.theme.inkOnAccent
                    clip: true
                    text: clip.query
                    onTextChanged: { clip.query = text; clip.selectedIndex = 0; }

                    Keys.onEscapePressed: clip.shell.closeOverlays()
                    Keys.onDownPressed: {
                        if (clip.filtered.length > 0) {
                            clip.selectedIndex = (clip.selectedIndex + 1) % clip.filtered.length;
                            clipList.positionViewAtIndex(clip.selectedIndex, ListView.Contain);
                        }
                    }
                    Keys.onUpPressed: {
                        if (clip.filtered.length > 0) {
                            clip.selectedIndex = (clip.selectedIndex - 1 + clip.filtered.length) % clip.filtered.length;
                            clipList.positionViewAtIndex(clip.selectedIndex, ListView.Contain);
                        }
                    }
                    Keys.onReturnPressed: clip.selectEntry(clip.filtered[clip.selectedIndex])
                    Keys.onEnterPressed: clip.selectEntry(clip.filtered[clip.selectedIndex])

                    Text {
                        anchors.fill: parent
                        verticalAlignment: Text.AlignVCenter
                        text: "Filter clipboard entries..."
                        font: parent.font
                        color: clip.theme.muted
                        visible: parent.text.length === 0
                    }
                }
            }

            ListView {
                id: clipList
                width: parent.width
                height: parent.height - 102
                clip: true
                spacing: 4
                model: clip.filtered

                delegate: Rectangle {
                    required property var modelData
                    required property int index
                    readonly property bool selected: index === clip.selectedIndex

                    width: clipList.width
                    height: 42
                    radius: clip.theme.itemRadius
                    color: selected
                        ? clip.theme.selectedTop
                        : rowMa.containsMouse
                            ? clip.theme.buttonBg
                            : "transparent"
                    border.width: selected ? 1 : 0
                    border.color: clip.theme.accentBorder

                    Text {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        verticalAlignment: Text.AlignVCenter
                        text: modelData.preview
                        elide: Text.ElideRight
                        font.family: clip.theme.monoFamily
                        font.pixelSize: 12
                        color: selected ? clip.theme.accentInk : clip.theme.text
                    }

                    MouseArea {
                        id: rowMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: clip.selectedIndex = index
                        onClicked: clip.selectEntry(modelData)
                    }
                }
            }
        }
    }
}
