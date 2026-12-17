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

    screen: shell.activeScreen
    visible: shell.activeOverlay === "shortcuts"

    anchors { top: true; bottom: true; left: true; right: true }

    color: "transparent"
    WlrLayershell.namespace: "darkrader-shortcuts"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    property var allBindings: []
    property string query: ""
    property string selectedCategory: "All"
    property int selectedIndex: 0
    property bool searchMode: false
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
            selectedIndex = 0;
            searchMode = false;
            dragged = false;
            dragActive = false;
            bindsProc.running = true;
            sheetKeyScope.forceActiveFocus();
        }
    }

    onFilteredBindingsChanged: {
        if (selectedIndex >= filteredBindings.length) {
            selectedIndex = Math.max(0, filteredBindings.length - 1);
        }
    }

    function nudgeCard(dx, dy) {
        if (!dragged) { cardX = sheetCard.x; cardY = sheetCard.y; }
        dragged = true;
        cardX = Math.max(12, Math.min(sheetWin.width - sheetCard.width - 12, cardX + dx));
        cardY = Math.max(12, Math.min(sheetWin.height - sheetCard.height - 12, cardY + dy));
    }

    function stepRow(delta) {
        const n = filteredBindings.length;
        if (n <= 0) return;
        selectedIndex = Math.max(0, Math.min(n - 1, selectedIndex + delta));
        bindsList.positionViewAtIndex(selectedIndex, ListView.Contain);
    }

    function stepCategory(delta) {
        const cats = availableCategories;
        if (cats.length <= 0) return;
        const idx = cats.indexOf(selectedCategory);
        const next = idx < 0 ? 0 : (idx + delta + cats.length) % cats.length;
        selectedCategory = cats[next];
        selectedIndex = 0;
        bindsList.positionViewAtBeginning();
    }

    function enterSearchMode() {
        searchMode = true;
        searchInput.forceActiveFocus();
    }

    function exitSearchMode() {
        searchMode = false;
        sheetKeyScope.forceActiveFocus();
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
            "bracketright": "]",
            "bracketleft": "[",
            "comma": ",",
            "period": ".",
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
                if (fullDesc.startsWith("hidden:")) continue;

                // Collapse repetitive workspace 1..9 / 1..0 entries into clean summary rows
                if (/^Workspaces: Switch to workspace \d+$/.test(fullDesc)) {
                    if (sawWsSwitch) continue;
                    sawWsSwitch = true;
                    const wsKeys = mods.concat(["1–9"]);
                    items.push({
                        category: "Workspaces",
                        label: "Switch to workspace 1–9",
                        keys: wsKeys,
                        keyText: wsKeys.join(" + "),
                    });
                    continue;
                }
                if (/^Workspaces: Carry window to workspace \d+$/.test(fullDesc)) {
                    if (sawWsCarry) continue;
                    sawWsCarry = true;
                    const carryKeys = mods.concat(["1–0"]);
                    items.push({
                        category: "Workspaces",
                        label: "Carry window to workspace 1–10",
                        keys: carryKeys,
                        keyText: carryKeys.join(" + "),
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

    Item {
        id: sheetKeyScope
        anchors.fill: parent
        focus: !sheetWin.searchMode

        Keys.onEscapePressed: sheetWin.shell.closeOverlays()
        Keys.onPressed: event => {
            const alt = !!(event.modifiers & Qt.AltModifier);
            const ctrl = !!(event.modifiers & (Qt.ControlModifier | Qt.MetaModifier));
            const shift = !!(event.modifiers & Qt.ShiftModifier);
            if (alt) {
                const moveStep = shift ? 16 : 48;
                if (event.key === Qt.Key_Left || event.key === Qt.Key_H) { sheetWin.nudgeCard(-moveStep, 0); event.accepted = true; return; }
                if (event.key === Qt.Key_Right || event.key === Qt.Key_L) { sheetWin.nudgeCard(moveStep, 0); event.accepted = true; return; }
                if (event.key === Qt.Key_Up || event.key === Qt.Key_K) { sheetWin.nudgeCard(0, -moveStep); event.accepted = true; return; }
                if (event.key === Qt.Key_Down || event.key === Qt.Key_J) { sheetWin.nudgeCard(0, moveStep); event.accepted = true; return; }
                if (event.key === Qt.Key_0) { sheetWin.dragged = false; sheetWin.dragActive = false; event.accepted = true; return; }
            }
            if (ctrl && event.key === Qt.Key_D) { sheetWin.stepRow(8); event.accepted = true; }
            else if (ctrl && event.key === Qt.Key_U) { sheetWin.stepRow(-8); event.accepted = true; }
            else if (event.key === Qt.Key_Down || event.key === Qt.Key_J) { sheetWin.stepRow(1); event.accepted = true; }
            else if (event.key === Qt.Key_Up || event.key === Qt.Key_K) { sheetWin.stepRow(-1); event.accepted = true; }
            else if (event.key === Qt.Key_PageDown) { sheetWin.stepRow(8); event.accepted = true; }
            else if (event.key === Qt.Key_PageUp) { sheetWin.stepRow(-8); event.accepted = true; }
            else if (event.key === Qt.Key_Right || event.key === Qt.Key_L || event.key === Qt.Key_Tab) { sheetWin.stepCategory(1); event.accepted = true; }
            else if (event.key === Qt.Key_Left || event.key === Qt.Key_H || event.key === Qt.Key_Backtab) { sheetWin.stepCategory(-1); event.accepted = true; }
            else if (event.key === Qt.Key_G && !shift && sheetWin.filteredBindings.length > 0) { sheetWin.selectedIndex = 0; bindsList.positionViewAtBeginning(); event.accepted = true; }
            else if (event.key === Qt.Key_G && shift && sheetWin.filteredBindings.length > 0) { sheetWin.selectedIndex = sheetWin.filteredBindings.length - 1; bindsList.positionViewAtEnd(); event.accepted = true; }
            else if (event.key === Qt.Key_Slash || event.key === Qt.Key_I) { sheetWin.enterSearchMode(); event.accepted = true; }
            else if (event.key === Qt.Key_Q) { sheetWin.shell.closeOverlays(); event.accepted = true; }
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
                        text: sheetWin.filteredBindings.length + " live"
                        font.family: sheetWin.theme.monoFamily
                        font.pixelSize: 11
                        color: sheetWin.theme.accent
                    }

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        height: 20
                        width: modeHint.implicitWidth + 14
                        radius: 10
                        color: sheetWin.searchMode ? sheetWin.theme.accentFill : sheetWin.theme.buttonBg
                        border.width: 1
                        border.color: sheetWin.searchMode ? sheetWin.theme.accentBorder : sheetWin.theme.rimBorder
                        Text {
                            id: modeHint
                            anchors.centerIn: parent
                            text: sheetWin.searchMode
                                ? "SEARCH · Esc normal"
                                : "NORMAL · j/k · h/l · / search"
                            font.family: sheetWin.theme.monoFamily
                            font.pixelSize: 10
                            color: sheetWin.searchMode ? sheetWin.theme.accentInk : sheetWin.theme.muted
                        }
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
                border.width: sheetWin.searchMode ? 2 : 1
                border.color: sheetWin.searchMode ? sheetWin.theme.accent : sheetWin.theme.rimBorder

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
                        onActiveFocusChanged: { if (activeFocus) sheetWin.searchMode = true; }
                        onTextChanged: { sheetWin.query = text; sheetWin.selectedIndex = 0; }
                        Keys.onEscapePressed: sheetWin.exitSearchMode()
                        Keys.onReturnPressed: sheetWin.exitSearchMode()
                        Keys.onEnterPressed: sheetWin.exitSearchMode()
                        Keys.onPressed: event => {
                            const ctrl = !!(event.modifiers & (Qt.ControlModifier | Qt.MetaModifier));
                            const alt = !!(event.modifiers & Qt.AltModifier);
                            const shift = !!(event.modifiers & Qt.ShiftModifier);
                            if (alt) {
                                const moveStep = shift ? 16 : 48;
                                if (event.key === Qt.Key_Left || event.key === Qt.Key_H) { sheetWin.nudgeCard(-moveStep, 0); event.accepted = true; return; }
                                if (event.key === Qt.Key_Right || event.key === Qt.Key_L) { sheetWin.nudgeCard(moveStep, 0); event.accepted = true; return; }
                                if (event.key === Qt.Key_Up || event.key === Qt.Key_K) { sheetWin.nudgeCard(0, -moveStep); event.accepted = true; return; }
                                if (event.key === Qt.Key_Down || event.key === Qt.Key_J) { sheetWin.nudgeCard(0, moveStep); event.accepted = true; return; }
                                if (event.key === Qt.Key_0) { sheetWin.dragged = false; sheetWin.dragActive = false; event.accepted = true; return; }
                            }
                            if (event.key === Qt.Key_Down || (ctrl && (event.key === Qt.Key_J || event.key === Qt.Key_N))) { sheetWin.stepRow(1); event.accepted = true; }
                            else if (event.key === Qt.Key_Up || (ctrl && (event.key === Qt.Key_K || event.key === Qt.Key_P))) { sheetWin.stepRow(-1); event.accepted = true; }
                            else if (event.key === Qt.Key_Tab) { sheetWin.stepCategory(1); event.accepted = true; }
                            else if (event.key === Qt.Key_Backtab) { sheetWin.stepCategory(-1); event.accepted = true; }
                        }

                        Text {
                            anchors.fill: parent
                            verticalAlignment: Text.AlignVCenter
                            text: "Press / to filter shortcuts (e.g. bluetooth, media, super, ctrl)..."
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
                    required property int index
                    readonly property bool selected: index === sheetWin.selectedIndex
                    width: bindsList.width
                    height: 42
                    radius: sheetWin.theme.itemRadius
                    color: selected ? sheetWin.theme.selectedTop : sheetWin.theme.controlBg
                    border.width: selected ? 2 : 1
                    border.color: selected ? sheetWin.theme.accent : sheetWin.theme.rimBorder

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
