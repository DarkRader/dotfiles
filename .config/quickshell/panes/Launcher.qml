// Frosted-glass App, Window, Calculator, and Command Launcher (replaces Vicinae on Linux).
// Features: real app icons, persistent usage frequency ranking, open windows,
// "=" calculator, and ">" quick system commands.
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "../components"

PanelWindow {
    id: launcher

    required property var shell
    required property var theme
    required property var hypr
    required property var snippetsState

    screen: shell.activeScreen
    visible: shell.activeOverlay === "launcher"

    anchors { top: true; bottom: true; left: true; right: true }

    color: "transparent"
    WlrLayershell.namespace: "darkrader-launcher"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    property string query: ""
    property int selectedIndex: 0
    property var usage: ({})
    property bool dragged: false
    property real cardX: 0
    property real cardY: 76
    property bool dragActive: false
    property real dragGrabX: 0
    property real dragGrabY: 0

    Region { id: cardMask; item: card }
    Region { id: fullMask; item: launcher.contentItem }
    // Once dragged, pin the launcher where you dropped it and let clicks pass through outside
    mask: Region { regions: !launcher.visible ? [] : (launcher.dragged && !launcher.dragActive) ? [cardMask] : [fullMask] }

    // Persistent app launch frequency (same pattern as ExposedCat Applications.qml)
    FileView {
        id: usageFile
        path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/quickshell/launcher-usage.json"
        blockLoading: true
        printErrors: false
        atomicWrites: true
    }

    Timer {
        id: saveUsageTimer
        interval: 250
        onTriggered: {
            Quickshell.execDetached(["mkdir", "-p", (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/quickshell"]);
            usageFile.setText(JSON.stringify({ version: 1, usage: launcher.usage }));
        }
    }

    function recordUsage(id) {
        if (!id) return;
        const next = Object.assign({}, usage);
        next[id] = (Number(next[id]) || 0) + 1;
        usage = next;
        saveUsageTimer.restart();
    }

    Component.onCompleted: {
        try {
            const parsed = JSON.parse(usageFile.text());
            if (parsed && parsed.usage) usage = parsed.usage;
        } catch (e) {}
    }

    function nudgeCard(dx, dy) {
        if (!dragged) { cardX = card.x; cardY = card.y; }
        dragged = true;
        cardX = Math.max(12, Math.min(launcher.width - card.width - 12, cardX + dx));
        cardY = Math.max(12, Math.min(launcher.height - card.height - 12, cardY + dy));
    }

    onVisibleChanged: {
        if (visible) {
            query = "";
            selectedIndex = 0;
            dragged = false;
            dragActive = false;
            hypr.refreshAll();
            searchInput.forceActiveFocus();
        }
    }

    function evalMath(expr) {
        const cleaned = expr.trim();
        if (!cleaned || !/^[0-9+\-*/().%\s]+$/.test(cleaned)) return null;
        try {
            const value = Function("\"use strict\"; return (" + cleaned + ");")();
            if (typeof value === "number" && Number.isFinite(value)) {
                return String(Math.round(value * 1e8) / 1e8);
            }
        } catch (e) {}
        return null;
    }

    readonly property var quickCommands: [
        { id: "displays",    title: "Displays & Monitors",   subtitle: "Arrange screens, main display, scale & mirror", icon: "󰍹", action: () => shell.toggleOverlay("displays") },
        { id: "calendar",    title: "Google Calendar",       subtitle: "My Schedule, join meetings & add events", icon: "󰃭", action: () => shell.toggleOverlay("calendar") },
        { id: "shortcuts",   title: "Keyboard Shortcuts",    subtitle: "Live Hyprland & Quickshell sheet", icon: "󰌌", action: () => shell.toggleOverlay("shortcuts") },
        { id: "speedtest",   title: "Speedtest",             subtitle: "Measure Ping, Download & Upload", icon: "󰓅", action: () => shell.toggleOverlay("speedtest") },
        { id: "overview",    title: "Workspace Overview",    subtitle: "View all workspaces and windows", icon: "󰕰", action: () => shell.toggleOverlay("overview") },
        { id: "clipboard",   title: "Clipboard History",     subtitle: "Search recent clipboard entries", icon: "󰅌", action: () => shell.toggleOverlay("clipboard") },
        { id: "snippets",    title: "Text Snippets",         subtitle: "Auto-expanding triggers (!gmail, !phone) & manager", icon: "󰅍", action: () => shell.toggleOverlay("snippets") },
        { id: "bluetooth",   title: "Bluetooth Devices",     subtitle: "Scan, pair, and connect devices", icon: "󰂯", action: () => shell.toggleOverlay("bluetooth") },
        { id: "mixer",       title: "Sound Mixer",           subtitle: "Volume sliders & output device",  icon: "󰕾", action: () => shell.toggleOverlay("mixer") },
        { id: "stats",       title: "System Stats",          subtitle: "CPU, RAM, battery & uptime",      icon: "󰄪", action: () => shell.toggleOverlay("stats") },
        { id: "notifs",      title: "Notification Center",   subtitle: "Open notification history",       icon: "󰂚", action: () => shell.toggleOverlay("notifications") },
        { id: "screenshot",  title: "Screenshot Region",     subtitle: "Select area -> clipboard & file", icon: "󰹑", action: () => shell.screenshotRegion() },
        { id: "color",       title: "Color Picker",          subtitle: "Pick screen pixel hex color",     icon: "󰈋", action: () => shell.pickColor() },
        { id: "reload",      title: "Reload Hyprland",       subtitle: "Apply .config/hypr changes",      icon: "󰑓", action: () => shell.runCommand(["hyprctl", "reload"]) },
        { id: "power",       title: "Power Menu",            subtitle: "Log out, suspend, reboot, power", icon: "⏻", action: () => shell.toggleOverlay("power") },
    ]

    readonly property var results: {
        const raw = query.trim();
        const q = raw.toLowerCase();
        const items = [];

        // 1. Quick commands when prefixed with ">"
        if (q.startsWith(">")) {
            const cq = q.slice(1).trim();
            for (const cmd of quickCommands) {
                if (!cq || cmd.title.toLowerCase().includes(cq) || cmd.id.includes(cq)) {
                    items.push({
                        kind: "cmd",
                        title: cmd.title,
                        subtitle: cmd.subtitle,
                        glyph: cmd.icon,
                        badge: "CMD",
                        action: cmd.action,
                    });
                }
            }
            return items;
        }

        // 2. Quick calculator when prefixed with "=" (or pure math expression)
        if (q.startsWith("=") || /^[0-9(][0-9+\-*/().%\s]+[0-9)]$/.test(raw)) {
            const ans = evalMath(q.startsWith("=") ? raw.slice(1) : raw);
            if (ans !== null) {
                items.push({
                    kind: "calc",
                    title: ans,
                    subtitle: "Press Enter to copy result",
                    glyph: "󰪚",
                    badge: "CALC",
                    value: ans,
                });
            }
        }

        // 2a. Matching text snippets when typing "!" prefix or >= 2 chars
        if (snippetsState && snippetsState.snippets && (q.startsWith("!") || q.length >= 2)) {
            for (const s of snippetsState.snippets) {
                const hay = (s.trigger + " " + (s.name || "") + " " + s.content).toLowerCase();
                if (q === "!" || hay.includes(q)) {
                    items.push({
                        kind: "snippet",
                        title: s.content.replace(/\n/g, " ↵ "),
                        subtitle: (s.name ? s.name + " · " : "") + "Enter copy · Shift+Enter type",
                        glyph: "󰅍",
                        badge: s.trigger,
                        trigger: s.trigger,
                        value: s.content,
                    });
                }
            }
            if (q.startsWith("!")) return items;
        }

        // 2b. Direct command matching without ">" prefix (Raycast/Vicinae style, e.g. type "speed", "cal", "sched")
        if (q.length >= 2) {
            for (const cmd of quickCommands) {
                if (cmd.title.toLowerCase().includes(q) || cmd.id.includes(q) || cmd.subtitle.toLowerCase().includes(q)) {
                    items.push({
                        kind: "cmd",
                        title: cmd.title,
                        subtitle: cmd.subtitle,
                        glyph: cmd.icon,
                        badge: "CMD",
                        action: cmd.action,
                    });
                }
            }
        }

        // 3. Open windows
        const wins = hypr.clients.filter(c => {
            if (!q) return true;
            return c.title.toLowerCase().includes(q) || c.appClass.toLowerCase().includes(q);
        });
        const winLimit = q ? 6 : 3;
        for (let i = 0; i < Math.min(wins.length, winLimit); i++) {
            const w = wins[i];
            items.push({
                kind: "window",
                title: w.title,
                subtitle: (w.appClass ? w.appClass + " · " : "") + "Workspace " + w.workspaceId,
                iconPath: shell.resolveAppIcon(w.appClass),
                glyph: "󰖯",
                badge: "WS " + w.workspaceId,
                address: w.address,
                workspaceId: w.workspaceId,
            });
        }

        // 4. Installed apps ranked by usage frequency + prefix match
        const apps = DesktopEntries.applications.values
            .filter(entry => entry && !entry.noDisplay && entry.name)
            .filter(entry => {
                if (!q) return true;
                const hay = (entry.name + " " + (entry.genericName || "") + " " + (entry.comment || "") + " " + (entry.id || "")).toLowerCase();
                return hay.includes(q);
            })
            .sort((a, b) => {
                if (q) {
                    const aStarts = a.name.toLowerCase().startsWith(q) ? 0 : 1;
                    const bStarts = b.name.toLowerCase().startsWith(q) ? 0 : 1;
                    if (aStarts !== bStarts) return aStarts - bStarts;
                }
                const ua = Number(usage[a.id || a.name]) || 0;
                const ub = Number(usage[b.id || b.name]) || 0;
                if (ua !== ub) return ub - ua;
                return a.name.localeCompare(b.name);
            });

        const appLimit = q ? 20 : 14;
        for (let i = 0; i < Math.min(apps.length, appLimit); i++) {
            const app = apps[i];
            const iconPath = shell.resolveAppIcon(app.icon || app.id || app.name);
            items.push({
                kind: "app",
                title: app.name,
                subtitle: app.genericName || app.comment || "Application",
                iconPath: iconPath,
                glyph: "󰣆",
                badge: "APP",
                entry: app,
            });
        }

        return items;
    }

    onResultsChanged: {
        if (selectedIndex >= results.length) selectedIndex = Math.max(0, results.length - 1);
    }

    function activateItem(item, shiftPressed) {
        if (!item) return;
        shell.closeOverlays();
        if (item.kind === "app" && item.entry) {
            recordUsage(item.entry.id || item.entry.name);
            item.entry.execute();
        } else if (item.kind === "window") {
            hypr.focusWindow(item.address, item.workspaceId);
        } else if (item.kind === "calc") {
            shell.copyText(item.value);
        } else if (item.kind === "snippet") {
            if (shiftPressed) {
                snippetsState.typeIntoFocusedWindow(item.value);
            } else {
                shell.copyText(item.value);
                shell.showToast("󰅌", "Copied " + item.trigger);
            }
        } else if (item.kind === "cmd" && item.action) {
            item.action();
        }
    }

    // Soft dim backdrop (hidden once dragged & pinned so you can see/click windows behind)
    Rectangle {
        anchors.fill: parent
        visible: !launcher.dragged
        color: launcher.theme.backdrop
        MouseArea {
            anchors.fill: parent
            onClicked: launcher.shell.closeOverlays()
        }
    }

    // Floating frosted-glass launcher card (drag top bar to move & pin anywhere on screen)
    GlassCard {
        id: card
        theme: launcher.theme
        highlighted: true
        width: Math.min(620, parent.width - 48)
        height: Math.min(540, dragBar.height + searchBox.height + resultsList.contentHeight + 60)
        x: launcher.dragged ? launcher.cardX : Math.round((parent.width - width) / 2)
        y: launcher.dragged ? launcher.cardY : 76

        // Drag anywhere on the launcher card background/edges to move & pin it
        MouseArea {
            anchors.fill: parent
            cursorShape: launcher.dragActive ? Qt.ClosedHandCursor : Qt.ArrowCursor
            onPressed: mouse => {
                const pt = mapToItem(launcher.contentItem, mouse.x, mouse.y);
                if (!launcher.dragged) {
                    launcher.cardX = card.x;
                    launcher.cardY = card.y;
                }
                launcher.dragGrabX = pt.x - card.x;
                launcher.dragGrabY = pt.y - card.y;
                launcher.dragActive = true;
            }
            onPositionChanged: mouse => {
                if (!pressed) return;
                const pt = mapToItem(launcher.contentItem, mouse.x, mouse.y);
                launcher.dragged = true;
                launcher.cardX = Math.max(12, Math.min(launcher.width - card.width - 12, pt.x - launcher.dragGrabX));
                launcher.cardY = Math.max(12, Math.min(launcher.height - card.height - 12, pt.y - launcher.dragGrabY));
            }
            onReleased: launcher.dragActive = false
            onDoubleClicked: {
                launcher.dragged = false;
                launcher.dragActive = false;
            }
        }

        Column {
            anchors.fill: parent
            anchors.leftMargin: 18
            anchors.rightMargin: 18
            anchors.bottomMargin: 18
            anchors.topMargin: 8
            spacing: 10

            // Visible drag handle bar (grab to move anywhere on screen; double-click to recenter)
            Item {
                id: dragBar
                width: parent.width
                height: 22

                Rectangle {
                    anchors.centerIn: parent
                    width: 56
                    height: 4
                    radius: 2
                    color: dragMa.containsMouse || launcher.dragActive
                        ? launcher.theme.accent : launcher.theme.rimBorder
                }

                // Close button when pinned
                Text {
                    visible: launcher.dragged
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    text: "✕"
                    font.family: launcher.theme.monoFamily
                    font.pixelSize: 11
                    color: closeMa.containsMouse ? launcher.theme.red : launcher.theme.muted
                    MouseArea {
                        id: closeMa
                        anchors.fill: parent
                        anchors.margins: -4
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: launcher.shell.closeOverlays()
                    }
                }

                MouseArea {
                    id: dragMa
                    anchors.fill: parent
                    anchors.rightMargin: launcher.dragged ? 20 : 0
                    hoverEnabled: true
                    cursorShape: launcher.dragActive ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                    onPressed: mouse => {
                        const pt = mapToItem(launcher.contentItem, mouse.x, mouse.y);
                        if (!launcher.dragged) {
                            launcher.cardX = card.x;
                            launcher.cardY = card.y;
                        }
                        launcher.dragGrabX = pt.x - card.x;
                        launcher.dragGrabY = pt.y - card.y;
                        launcher.dragActive = true;
                    }
                    onPositionChanged: mouse => {
                        if (!pressed) return;
                        const pt = mapToItem(launcher.contentItem, mouse.x, mouse.y);
                        launcher.dragged = true;
                        launcher.cardX = Math.max(12, Math.min(launcher.width - card.width - 12, pt.x - launcher.dragGrabX));
                        launcher.cardY = Math.max(12, Math.min(launcher.height - card.height - 12, pt.y - launcher.dragGrabY));
                    }
                    onReleased: launcher.dragActive = false
                    onDoubleClicked: {
                        launcher.dragged = false;
                        launcher.dragActive = false;
                    }
                }
            }

            // Search input pill
            Rectangle {
                id: searchBox
                width: parent.width
                height: 46
                radius: launcher.theme.controlRadius
                color: launcher.theme.controlBg
                border.width: 1
                border.color: launcher.theme.rimBorder

                Row {
                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 16
                    spacing: 12

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "󰍉"
                        font.family: launcher.theme.monoFamily
                        font.pixelSize: 16
                        color: launcher.theme.accent
                    }

                    TextInput {
                        id: searchInput
                        width: parent.width - 36
                        anchors.verticalCenter: parent.verticalCenter
                        font.family: launcher.theme.fontFamily
                        font.pixelSize: launcher.theme.titleSize
                        color: launcher.theme.text
                        selectionColor: launcher.theme.accent
                        selectedTextColor: launcher.theme.inkOnAccent
                        clip: true
                        text: launcher.query
                        onTextChanged: {
                            launcher.query = text;
                            launcher.selectedIndex = 0;
                        }

                        Keys.onEscapePressed: launcher.shell.closeOverlays()
                        Keys.onReturnPressed: event => launcher.activateItem(launcher.results[launcher.selectedIndex], !!(event.modifiers & Qt.ShiftModifier))
                        Keys.onEnterPressed: event => launcher.activateItem(launcher.results[launcher.selectedIndex], !!(event.modifiers & Qt.ShiftModifier))
                        Keys.onPressed: event => {
                            const alt = !!(event.modifiers & Qt.AltModifier);
                            const ctrl = !!(event.modifiers & (Qt.ControlModifier | Qt.MetaModifier));
                            const shift = !!(event.modifiers & Qt.ShiftModifier);
                            if (alt) {
                                const moveStep = shift ? 16 : 48;
                                if (event.key === Qt.Key_Left || event.key === Qt.Key_H) { launcher.nudgeCard(-moveStep, 0); event.accepted = true; return; }
                                if (event.key === Qt.Key_Right || event.key === Qt.Key_L) { launcher.nudgeCard(moveStep, 0); event.accepted = true; return; }
                                if (event.key === Qt.Key_Up || event.key === Qt.Key_K) { launcher.nudgeCard(0, -moveStep); event.accepted = true; return; }
                                if (event.key === Qt.Key_Down || event.key === Qt.Key_J) { launcher.nudgeCard(0, moveStep); event.accepted = true; return; }
                                if (event.key === Qt.Key_0) { launcher.dragged = false; launcher.dragActive = false; event.accepted = true; return; }
                            }
                            if (event.key === Qt.Key_Down || (ctrl && (event.key === Qt.Key_N || event.key === Qt.Key_J))) {
                                if (launcher.results.length > 0) {
                                    launcher.selectedIndex = (launcher.selectedIndex + 1) % launcher.results.length;
                                    resultsList.positionViewAtIndex(launcher.selectedIndex, ListView.Contain);
                                }
                                event.accepted = true;
                            } else if (event.key === Qt.Key_Up || (ctrl && (event.key === Qt.Key_P || event.key === Qt.Key_K))) {
                                if (launcher.results.length > 0) {
                                    launcher.selectedIndex = (launcher.selectedIndex - 1 + launcher.results.length) % launcher.results.length;
                                    resultsList.positionViewAtIndex(launcher.selectedIndex, ListView.Contain);
                                }
                                event.accepted = true;
                            }
                        }

                        Text {
                            anchors.fill: parent
                            verticalAlignment: Text.AlignVCenter
                            text: "Search apps, windows, !snippets, =math, or >commands..."
                            font: parent.font
                            color: launcher.theme.muted
                            visible: parent.text.length === 0
                        }
                    }
                }
            }

            // Results list
            ListView {
                id: resultsList
                width: parent.width
                height: Math.max(52, parent.height - dragBar.height - searchBox.height - 20)
                clip: true
                spacing: 4
                model: launcher.results

                delegate: Rectangle {
                    required property var modelData
                    required property int index
                    readonly property bool selected: index === launcher.selectedIndex

                    width: resultsList.width
                    height: 50
                    radius: launcher.theme.itemRadius
                    color: selected
                        ? launcher.theme.selectedTop
                        : itemMa.containsMouse
                            ? launcher.theme.buttonBg
                            : "transparent"
                    border.width: selected ? 1 : 0
                    border.color: launcher.theme.accentBorder

                    Row {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 14
                        spacing: 12

                        // App Icon or Glyph tile
                        Rectangle {
                            readonly property bool hasIcon: appIconImg.status === Image.Ready && !!modelData.iconPath
                            width: 36; height: 36; radius: 10
                            anchors.verticalCenter: parent.verticalCenter
                            color: hasIcon ? "transparent" : (selected ? launcher.theme.buttonHover : launcher.theme.buttonBg)

                            Image {
                                id: appIconImg
                                anchors.centerIn: parent
                                width: 34; height: 34
                                sourceSize.width: 68
                                sourceSize.height: 68
                                source: modelData.iconPath || ""
                                smooth: true
                                mipmap: true
                                visible: parent.hasIcon
                            }

                            Text {
                                anchors.centerIn: parent
                                text: modelData.glyph || "󰣆"
                                font.family: launcher.theme.monoFamily
                                font.pixelSize: 16
                                color: modelData.kind === "calc"
                                    ? launcher.theme.green
                                    : modelData.kind === "window"
                                        ? launcher.theme.blue
                                        : launcher.theme.accent
                                visible: !parent.hasIcon
                            }
                        }

                        Column {
                            width: parent.width - 110
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 1

                            Text {
                                width: parent.width
                                text: modelData.title
                                elide: Text.ElideRight
                                font.family: launcher.theme.fontFamily
                                font.pixelSize: launcher.theme.fontSize
                                font.weight: selected ? Font.DemiBold : Font.Normal
                                color: selected ? launcher.theme.accentInk : launcher.theme.text
                            }

                            Text {
                                width: parent.width
                                text: modelData.subtitle
                                elide: Text.ElideRight
                                font.family: launcher.theme.fontFamily
                                font.pixelSize: launcher.theme.smallSize
                                color: launcher.theme.secondary
                            }
                        }

                        // Compact tag pill on right
                        Rectangle {
                            width: 48; height: 20; radius: 10
                            anchors.verticalCenter: parent.verticalCenter
                            color: launcher.theme.controlBg

                            Text {
                                anchors.centerIn: parent
                                text: modelData.badge
                                font.family: launcher.theme.monoFamily
                                font.pixelSize: 9
                                font.bold: true
                                color: modelData.kind === "window"
                                    ? launcher.theme.blue
                                    : modelData.kind === "calc"
                                        ? launcher.theme.green
                                        : launcher.theme.accent
                            }
                        }
                    }

                    MouseArea {
                        id: itemMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: launcher.selectedIndex = index
                        onClicked: launcher.activateItem(modelData)
                    }
                }
            }
        }
    }
}
