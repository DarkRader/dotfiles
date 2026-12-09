// Live auto-updating Keyboard Shortcuts Cheat Sheet (Super+? or Launcher "shortcuts").
// Queries `hyprctl -j binds` on every open, so any new shortcut added in keybindings.lua
// automatically appears here with zero manual duplication.
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

PanelWindow {
    id: sheetWin

    required property var shell
    required property var theme

    visible: shell.activeOverlay === "shortcuts"

    anchors { top: true; bottom: true; left: true; right: true }

    color: "transparent"
    WlrLayershell.namespace: "darkrader-shortcuts"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    property var allBindings: []
    property string query: ""
    property string selectedCategory: "All"
    property bool dragged: false
    property bool dragActive: false
    property real cardX: 0
    property real cardY: 60
    property real dragGrabX: 0
    property real dragGrabY: 0

    readonly property var categoryOrder: ["All", "Shell", "Windows", "Workspaces", "Media", "Capture", "Apps", "Other"]

    Region { id: cardMask; item: sheetCard }
    Region { id: fullMask; item: sheetWin.contentItem }
    mask: Region { regions: !sheetWin.visible ? [] : (sheetWin.dragged && !sheetWin.dragActive) ? [cardMask] : [fullMask] }

    onVisibleChanged: {
        if (visible) {
            query = "";
            selectedCategory = "All";
            dragged = false;
            dragActive = false;
            bindsProc.running = true;
            searchInput.forceActiveFocus();
        }
    }

    function decodeMods(modmask) {
        const mods = [];
        if (modmask & 64) mods.push("Super");
        if (modmask & 4)  mods.push("Ctrl");
        if (modmask & 8)  mods.push("Alt");
        if (modmask & 1)  mods.push("Shift");
        return mods;
    }

    function prettyKey(raw) {
        const map = {
            "Return": "Enter",
            "space": "Space",
            "slash": "/",
            "left": "←",
            "right": "→",
            "up": "↑",
            "down": "↓",
            "Page_Up": "PgUp",
            "Page_Down": "PgDn",
            "mouse:272": "LMB",
            "mouse:273": "RMB",
            "mouse_up": "Scroll ↑",
            "mouse_down": "Scroll ↓",
            "XF86AudioRaiseVolume": "Vol+",
            "XF86AudioLowerVolume": "Vol−",
            "XF86AudioMute": "Mute",
            "XF86AudioMicMute": "MicMute",
            "XF86MonBrightnessUp": "Bright+",
            "XF86MonBrightnessDown": "Bright−",
            "XF86AudioPlay": "Play",
            "XF86AudioNext": "Next",
            "XF86AudioPrev": "Prev",
        };
        return map[raw] || raw;
    }

    function parseBinds(jsonText) {
        try {
            const raw = JSON.parse(jsonText);
            const items = [];
            const seenKeys = {};
            let sawWsSwitch = false;
            let sawWsCarry = false;

            for (const b of raw) {
                if (!b || !b.key) continue;
                // Skip internal switch/release/long-press/non-consuming helper duplicates
                if (b.key.startsWith("switch:")) continue;
                if (b.release || b.longPress || b.non_consuming) continue;
                if (b.key === "XF86AudioPause" && !b.has_description) continue;

                const mods = decodeMods(b.modmask || 0);
                const key = prettyKey(b.key);
                const fullDesc = (b.description || "").trim();

                // Collapse repetitive workspace 1..9 / 1..0 entries into clean summary rows
                if (/^Workspaces: Switch to workspace \d+$/.test(fullDesc)) {
                    if (sawWsSwitch) continue;
                    sawWsSwitch = true;
                    items.push({
                        category: "Workspaces",
                        label: "Switch to workspace 1–9",
                        keys: ["Super", "1–9"],
                        keyText: "Super + 1–9",
                    });
                    continue;
                }
                if (/^Workspaces: Carry window to workspace \d+$/.test(fullDesc)) {
                    if (sawWsCarry) continue;
                    sawWsCarry = true;
                    items.push({
                        category: "Workspaces",
                        label: "Carry window to workspace 1–10",
                        keys: ["Super", "Shift", "1–0"],
                        keyText: "Super + Shift + 1–0",
                    });
                    continue;
                }

                let category = "Other";
                let label = fullDesc;
                const colon = fullDesc.indexOf(":");
                if (colon > 0) {
                    category = fullDesc.slice(0, colon).trim();
                    label = fullDesc.slice(colon + 1).trim();
                } else if (!label) {
                    // Fallback for any future shortcut added without a description
                    label = (b.dispatcher || "Custom bind") + (b.arg ? (" " + b.arg) : "");
                }

                // Pretty display for Super+Shift+/ -> Super+?
                const keysArr = (b.key === "slash" && (b.modmask & 1) && (b.modmask & 64))
                    ? ["Super", "?"]
                    : mods.concat([key]);
                const keyText = keysArr.join(" + ");

                const dedupeId = keyText + "|" + label;
                if (seenKeys[dedupeId]) continue;
                seenKeys[dedupeId] = true;

                items.push({
                    category: category,
                    label: label,
                    keys: keysArr,
                    keyText: keyText,
                });
            }

            // Sort by categoryOrder, then alphabetically by label
            const order = sheetWin.categoryOrder;
            items.sort((a, b) => {
                const ia = order.indexOf(a.category);
                const ib = order.indexOf(b.category);
                const ra = ia >= 0 ? ia : 99;
                const rb = ib >= 0 ? ib : 99;
                if (ra !== rb) return ra - rb;
                return a.label.localeCompare(b.label);
            });

            sheetWin.allBindings = items;
        } catch (e) {}
    }

    readonly property var availableCategories: {
        const present = new Set(allBindings.map(i => i.category));
        return categoryOrder.filter(c => c === "All" || present.has(c));
    }

    readonly property var filteredBindings: {
        const q = query.trim().toLowerCase();
        return allBindings.filter(item => {
            if (selectedCategory !== "All" && item.category !== selectedCategory) return false;
            if (!q) return true;
            return item.label.toLowerCase().includes(q)
                || item.keyText.toLowerCase().includes(q)
                || item.category.toLowerCase().includes(q);
        });
    }

    Process {
        id: bindsProc
        command: ["hyprctl", "-j", "binds"]
        stdout: StdioCollector {
            onStreamFinished: sheetWin.parseBinds(text)
        }
    }

    Rectangle {
        anchors.fill: parent
        visible: !sheetWin.dragged
        color: sheetWin.theme.backdropStrong
        MouseArea {
            anchors.fill: parent
            onClicked: sheetWin.shell.closeOverlays()
        }
    }

    GlassCard {
        id: sheetCard
        theme: sheetWin.theme
        highlighted: true
        width: Math.min(780, parent.width - 48)
        height: Math.min(580, parent.height - 96)
        x: sheetWin.dragged ? sheetWin.cardX : Math.round((parent.width - width) / 2)
        y: sheetWin.dragged ? sheetWin.cardY : 60

        MouseArea {
            anchors.fill: parent
            cursorShape: sheetWin.dragActive ? Qt.ClosedHandCursor : Qt.ArrowCursor
            onPressed: mouse => {
                const pt = mapToItem(sheetWin.contentItem, mouse.x, mouse.y);
                if (!sheetWin.dragged) { sheetWin.cardX = sheetCard.x; sheetWin.cardY = sheetCard.y; }
                sheetWin.dragGrabX = pt.x - sheetCard.x;
                sheetWin.dragGrabY = pt.y - sheetCard.y;
                sheetWin.dragActive = true;
            }
            onPositionChanged: mouse => {
                if (!pressed) return;
                const pt = mapToItem(sheetWin.contentItem, mouse.x, mouse.y);
                sheetWin.dragged = true;
                sheetWin.cardX = Math.max(12, Math.min(sheetWin.width - sheetCard.width - 12, pt.x - sheetWin.dragGrabX));
                sheetWin.cardY = Math.max(12, Math.min(sheetWin.height - sheetCard.height - 12, pt.y - sheetWin.dragGrabY));
            }
            onReleased: sheetWin.dragActive = false
            onDoubleClicked: { sheetWin.dragged = false; sheetWin.dragActive = false; }
        }

        Column {
            anchors.fill: parent
            anchors.margins: 20
            spacing: 12

            // Header
            Item {
                width: parent.width
                height: 28

                Row {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 10

                    Text {
                        text: "󰌌  Keyboard Shortcuts"
                        font.family: sheetWin.theme.fontFamily
                        font.pixelSize: sheetWin.theme.titleSize
                        font.weight: Font.DemiBold
                        color: sheetWin.theme.text
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: sheetWin.filteredBindings.length + " live bindings"
                        font.family: sheetWin.theme.monoFamily
                        font.pixelSize: 11
                        color: sheetWin.theme.accent
                    }
                }

                Rectangle {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    width: 24; height: 24; radius: 12
                    color: closeShMa.containsMouse ? sheetWin.theme.buttonHover : sheetWin.theme.buttonBg
                    Text {
                        anchors.centerIn: parent
                        text: "✕"
                        font.family: sheetWin.theme.monoFamily
                        font.pixelSize: 10
                        color: sheetWin.theme.text
                    }
                    MouseArea {
                        id: closeShMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: sheetWin.shell.closeOverlays()
                    }
                }
            }

            // Search bar
            Rectangle {
                width: parent.width
                height: 40
                radius: sheetWin.theme.controlRadius
                color: sheetWin.theme.controlBg
                border.width: 1
                border.color: sheetWin.theme.rimBorder

                Row {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    spacing: 10

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "󰍉"
                        font.family: sheetWin.theme.monoFamily
                        font.pixelSize: 14
                        color: sheetWin.theme.accent
                    }

                    TextInput {
                        id: searchInput
                        width: parent.width - 28
                        anchors.verticalCenter: parent.verticalCenter
                        font.family: sheetWin.theme.fontFamily
                        font.pixelSize: sheetWin.theme.fontSize
                        color: sheetWin.theme.text
                        selectionColor: sheetWin.theme.accent
                        selectedTextColor: sheetWin.theme.inkOnAccent
                        clip: true
                        text: sheetWin.query
                        onTextChanged: sheetWin.query = text
                        Keys.onEscapePressed: sheetWin.shell.closeOverlays()

                        Text {
                            anchors.fill: parent
                            verticalAlignment: Text.AlignVCenter
                            text: "Filter shortcuts by key or action (e.g. bluetooth, media, super, ctrl)..."
                            font: parent.font
                            color: sheetWin.theme.muted
                            visible: parent.text.length === 0
                        }
                    }
                }
            }

            // Category filter pills
            Row {
                width: parent.width
                spacing: 6

                Repeater {
                    model: sheetWin.availableCategories

                    Rectangle {
                        required property string modelData
                        readonly property bool active: sheetWin.selectedCategory === modelData
                        height: 26
                        width: catLbl.implicitWidth + 20
                        radius: 13
                        color: active
                            ? sheetWin.theme.accentFill
                            : catMa.containsMouse ? sheetWin.theme.buttonHover : sheetWin.theme.buttonBg
                        border.width: active ? 1 : 0
                        border.color: sheetWin.theme.accentBorder

                        Text {
                            id: catLbl
                            anchors.centerIn: parent
                            text: modelData
                            font.family: sheetWin.theme.fontFamily
                            font.pixelSize: 11
                            font.weight: active ? Font.DemiBold : Font.Normal
                            color: active ? sheetWin.theme.accentInk : sheetWin.theme.secondary
                        }

                        MouseArea {
                            id: catMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: sheetWin.selectedCategory = modelData
                        }
                    }
                }
            }

            // Shortcuts list
            ListView {
                id: bindsList
                width: parent.width
                height: parent.height - 134
                clip: true
                spacing: 6
                model: sheetWin.filteredBindings

                delegate: Rectangle {
                    required property var modelData
                    width: bindsList.width
                    height: 42
                    radius: sheetWin.theme.itemRadius
                    color: sheetWin.theme.controlBg
                    border.width: 1
                    border.color: sheetWin.theme.rimBorder

                    // Left: Category pill + Description
                    Row {
                        anchors.left: parent.left
                        anchors.right: keycapsRow.left
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 10

                        Rectangle {
                            width: 78
                            height: 20
                            radius: 10
                            anchors.verticalCenter: parent.verticalCenter
                            color: modelData.category === "Shell"
                                ? sheetWin.theme.accentFill
                                : modelData.category === "Media"
                                    ? sheetWin.theme.purpleFill
                                    : sheetWin.theme.buttonBg

                            Text {
                                anchors.centerIn: parent
                                text: modelData.category
                                font.family: sheetWin.theme.monoFamily
                                font.pixelSize: 9
                                font.bold: true
                                color: modelData.category === "Shell"
                                    ? sheetWin.theme.accentInk
                                    : modelData.category === "Media"
                                        ? sheetWin.theme.purple
                                        : sheetWin.theme.secondary
                            }
                        }

                        Text {
                            width: parent.width - 90
                            anchors.verticalCenter: parent.verticalCenter
                            text: modelData.label
                            elide: Text.ElideRight
                            font.family: sheetWin.theme.fontFamily
                            font.pixelSize: sheetWin.theme.fontSize
                            color: sheetWin.theme.text
                        }
                    }

                    // Right: Styled Keycap badges
                    Row {
                        id: keycapsRow
                        anchors.right: parent.right
                        anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 4

                        Repeater {
                            model: modelData.keys

                            Rectangle {
                                required property string modelData
                                height: 24
                                width: Math.max(26, capText.implicitWidth + 14)
                                radius: 7
                                color: sheetWin.theme.buttonBg
                                border.width: 1
                                border.color: sheetWin.theme.rimBorder

                                Text {
                                    id: capText
                                    anchors.centerIn: parent
                                    text: modelData
                                    font.family: sheetWin.theme.monoFamily
                                    font.pixelSize: 11
                                    font.bold: true
                                    color: sheetWin.theme.accentInk
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
