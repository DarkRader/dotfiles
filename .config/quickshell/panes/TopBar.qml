// Minimal frosted-glass floating top pill (`HH:mm EN ●`) with hover / Super+D Control Center.
// Supports 2D drag anywhere on screen, double-click to reset top-center, and pinning when bar is hidden.
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.SystemTray
import "../components"

PanelWindow {
    id: bar

    required property var shell
    required property var theme
    required property var hypr
    required property var sys
    required property var cal
    required property var notifs

    screen: shell.primaryScreen

    property bool hoverExpanded: false
    property bool pinnedExpanded: false
    property bool remapping: false
    property string lastScreenName: ""
    property string focusId: "wifi"
    property bool pillDragging: false
    property bool overviewDragging: false
    property bool customPos: false
    property real pillX: 0
    property real pillY: 8
    property real dragGrabX: 0
    property real dragGrabY: 0
    property real dragPressX: 0
    property real dragPressY: 0

    readonly property bool expanded: (hoverExpanded || pinnedExpanded || overviewDragging) && !pillDragging && shell.activeOverlay === ""

    onPinnedExpandedChanged: {
        if (pinnedExpanded) {
            focusId = "wifi";
            barKeyScope.forceActiveFocus();
        }
    }

    function togglePinned() {
        if (pinnedExpanded) {
            pinnedExpanded = false;
            hoverExpanded = false;
        } else {
            shell.closeOverlays();
            sys.refreshControls();
            pinnedExpanded = true;
        }
    }

    function openOverlayFromBar(name) {
        hoverExpanded = false;
        pinnedExpanded = false;
        shell.toggleOverlay(name);
    }

    function nudgePosition(dx, dy) {
        const w = bar.expanded ? overviewCard.width : compactPill.width;
        const h = bar.expanded ? overviewCard.height : compactPill.height;
        const curX = bar.customPos ? bar.pillX : Math.round((bar.width - w) / 2);
        const curY = bar.customPos ? bar.pillY : bar.theme.barTopMargin;
        bar.customPos = true;
        bar.pillX = Math.max(12, Math.min(bar.width - w - 12, curX + dx));
        bar.pillY = Math.max(8, Math.min(bar.height - h - 12, curY + dy));
    }

    function focusNodes() {
        const nodes = ["dnd", "bell", "weather", "wifi", "sound", "stats", "clip", "bt", "power", "cal"];
        if (bar.sys.mediaPlayer) nodes.push("prev", "play", "next");
        return nodes;
    }

    function cycleFocus(step) {
        const nodes = focusNodes();
        const idx = nodes.indexOf(focusId);
        const next = idx < 0 ? 0 : (idx + step + nodes.length) % nodes.length;
        focusId = nodes[next];
    }

    function moveFocus(dir) {
        const hasMedia = !!bar.sys.mediaPlayer;
        const map = {
            dnd:     { right: "bell",  down: "weather" },
            bell:    { left: "dnd",    down: "stats" },
            weather: { up: "dnd",      right: "wifi",   down: "cal" },
            wifi:    { up: "dnd",      left: "weather", right: "sound", down: "clip" },
            sound:   { up: "bell",     left: "wifi",    right: "stats", down: "bt" },
            stats:   { up: "bell",     left: "sound",   down: "power" },
            clip:    { up: "wifi",     left: "weather", right: "bt",    down: "cal" },
            bt:      { up: "sound",    left: "clip",    right: "power", down: "cal" },
            power:   { up: "stats",    left: "bt",      down: "cal" },
            cal:     { up: "clip",     down: hasMedia ? "play" : "dnd" },
            prev:    { up: "cal",      right: "play" },
            play:    { up: "cal",      left: "prev",    right: "next" },
            next:    { up: "cal",      left: "play" },
        };
        const cur = map[focusId];
        if (cur && cur[dir]) focusId = cur[dir];
    }

    function activateFocused(secondary) {
        if (focusId === "dnd") bar.notifs.dnd = !bar.notifs.dnd;
        else if (focusId === "bell") bar.openOverlayFromBar("notifications");
        else if (focusId === "weather") bar.sys.refreshWeather();
        else if (focusId === "cal") {
            const ev = bar.cal.nextEvent;
            if (secondary && ev && ev.meetUrl) {
                bar.hoverExpanded = false;
                bar.pinnedExpanded = false;
                bar.shell.runCommand(["xdg-open", ev.meetUrl]);
            } else {
                bar.openOverlayFromBar("calendar");
            }
        }
        else if (focusId === "wifi") {
            if (secondary) bar.openOverlayFromBar("speedtest");
            else bar.sys.toggleWifi();
        } else if (focusId === "sound") {
            if (secondary) bar.sys.toggleAudioMute();
            else bar.openOverlayFromBar("mixer");
        } else if (focusId === "stats") {
            if (secondary) bar.openOverlayFromBar("displays");
            else bar.openOverlayFromBar("stats");
        }
        else if (focusId === "clip") {
            if (secondary) {
                bar.hoverExpanded = false;
                bar.pinnedExpanded = false;
                bar.shell.screenshotRegion();
            } else {
                bar.openOverlayFromBar("clipboard");
            }
        } else if (focusId === "bt") {
            if (secondary) bar.sys.toggleBluetooth();
            else bar.openOverlayFromBar("bluetooth");
        } else if (focusId === "power") bar.openOverlayFromBar("power");
        else if (focusId === "prev") bar.sys.mediaPrev();
        else if (focusId === "play") bar.sys.mediaToggle();
        else if (focusId === "next") bar.sys.mediaNext();
    }

    // Re-create the Wayland layer surface after sleep/lock/output-removal cycles
    // (when Qt Wayland briefly falls back to a placeholder screen, the old layer surface closes).
    Timer {
        id: remapTimer
        interval: 150
        onTriggered: bar.remapping = false
    }

    function scheduleRemap() {
        if (!shell.barVisible && !pinnedExpanded) return;
        remapping = true;
        remapTimer.restart();
    }

    onScreenChanged: {
        const nextName = (screen && screen.name && screen.name !== "FALLBACK") ? screen.name : "";
        if (!nextName) return;
        const changed = lastScreenName !== "" && lastScreenName !== nextName;
        lastScreenName = nextName;
        if (changed) {
            Qt.callLater(scheduleRemap);
        }
    }

    // Show whenever barVisible is on (hide only when user toggles Super+Ctrl+Shift+F or in fullscreen)
    visible: !remapping && (pinnedExpanded || (shell.barVisible && (!hypr.isFullscreen || expanded || shell.activeOverlay !== "")))

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    exclusiveZone: 0
    color: "transparent"

    WlrLayershell.namespace: "darkrader-bar"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: bar.pinnedExpanded && bar.shell.activeOverlay === "" ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    Item {
        id: barKeyScope
        anchors.fill: parent
        focus: bar.pinnedExpanded && bar.shell.activeOverlay === ""

        Keys.onEscapePressed: {
            bar.pinnedExpanded = false;
            bar.hoverExpanded = false;
        }
        Keys.onReturnPressed: event => {
            bar.activateFocused(!!(event.modifiers & Qt.ShiftModifier));
            event.accepted = true;
        }
        Keys.onEnterPressed: event => {
            bar.activateFocused(!!(event.modifiers & Qt.ShiftModifier));
            event.accepted = true;
        }
        Keys.onPressed: event => {
            const alt = !!(event.modifiers & Qt.AltModifier);
            const shift = !!(event.modifiers & Qt.ShiftModifier);
            const step = shift ? 16 : 48;

            if (alt) {
                if (event.key === Qt.Key_Left || event.key === Qt.Key_H) { bar.nudgePosition(-step, 0); event.accepted = true; return; }
                if (event.key === Qt.Key_Right || event.key === Qt.Key_L) { bar.nudgePosition(step, 0); event.accepted = true; return; }
                if (event.key === Qt.Key_Up || event.key === Qt.Key_K) { bar.nudgePosition(0, -step); event.accepted = true; return; }
                if (event.key === Qt.Key_Down || event.key === Qt.Key_J) { bar.nudgePosition(0, step); event.accepted = true; return; }
                if (event.key === Qt.Key_0) { bar.resetPosition(); event.accepted = true; return; }
            }

            if (event.key === Qt.Key_Left || event.key === Qt.Key_H) { bar.moveFocus("left"); event.accepted = true; }
            else if (event.key === Qt.Key_Right || event.key === Qt.Key_L) { bar.moveFocus("right"); event.accepted = true; }
            else if (event.key === Qt.Key_Up || event.key === Qt.Key_K) { bar.moveFocus("up"); event.accepted = true; }
            else if (event.key === Qt.Key_Down || event.key === Qt.Key_J) { bar.moveFocus("down"); event.accepted = true; }
            else if (event.key === Qt.Key_Tab) { bar.cycleFocus(1); event.accepted = true; }
            else if (event.key === Qt.Key_Backtab) { bar.cycleFocus(-1); event.accepted = true; }
            else if (event.key === Qt.Key_Space) { bar.activateFocused(shift); event.accepted = true; }
            else if (event.key === Qt.Key_Plus || event.key === Qt.Key_Equal) { bar.sys.adjustAudioVolume(0.05); event.accepted = true; }
            else if (event.key === Qt.Key_Minus) { bar.sys.adjustAudioVolume(-0.05); event.accepted = true; }
            else if (event.key === Qt.Key_M) { bar.sys.toggleAudioMute(); event.accepted = true; }
            else if (event.key >= Qt.Key_1 && event.key <= Qt.Key_9) {
                const ws = bar.hypr.currentMonitorWorkspaces[event.key - Qt.Key_1];
                if (ws) bar.hypr.focusWorkspace(ws.id);
                event.accepted = true;
            }
        }
    }

    Region { id: compactMask; item: compactPill }
    Region { id: overviewMask; item: overviewCard }
    mask: Region { regions: bar.expanded ? [overviewMask] : [compactMask] }

    function clampedX(itemWidth) {
        const raw = bar.customPos ? bar.pillX : Math.round((bar.width - itemWidth) / 2);
        return Math.max(12, Math.min(bar.width - itemWidth - 12, raw));
    }

    function clampedY(itemHeight) {
        const raw = bar.customPos ? bar.pillY : bar.theme.barTopMargin;
        return Math.max(8, Math.min(bar.height - itemHeight - 12, raw));
    }

    function resetPosition() {
        bar.pillDragging = false;
        bar.overviewDragging = false;
        bar.customPos = false;
        bar.pillY = bar.theme.barTopMargin;
    }

    // 220ms hover-intent delay so brushing past the pill never pops up accidentally
    Timer {
        id: expandTimer
        interval: 220
        onTriggered: {
            if (compactHover.hovered && !bar.pillDragging && bar.shell.activeOverlay === "") {
                bar.sys.refreshControls();
                bar.hoverExpanded = true;
            }
        }
    }

    Timer {
        id: collapseTimer
        interval: 260
        onTriggered: {
            if (!compactHover.hovered && !overviewHover.hovered && !bar.overviewDragging && !bar.pinnedExpanded) {
                bar.hoverExpanded = false;
            }
        }
    }

    // =========================================================================
    // 1. Ultra-Minimal Compact Top Pill: ( 17:06  RU  ● )
    // =========================================================================
    GlassCard {
        id: compactPill
        visible: !bar.expanded
        theme: bar.theme
        compact: true
        x: bar.clampedX(width)
        y: bar.clampedY(height)
        height: 30
        radius: 15
        width: compactRow.implicitWidth + 28

        HoverHandler {
            id: compactHover
            onHoveredChanged: {
                if (hovered) {
                    collapseTimer.stop();
                    expandTimer.restart();
                } else {
                    expandTimer.stop();
                    collapseTimer.restart();
                }
            }
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton
            cursorShape: bar.pillDragging ? Qt.ClosedHandCursor : Qt.OpenHandCursor
            onPressed: mouse => {
                expandTimer.stop();
                const pt = mapToItem(bar.contentItem, mouse.x, mouse.y);
                bar.dragPressX = pt.x;
                bar.dragPressY = pt.y;
                if (!bar.customPos) {
                    bar.pillX = compactPill.x;
                    bar.pillY = compactPill.y;
                }
                bar.dragGrabX = pt.x - compactPill.x;
                bar.dragGrabY = pt.y - compactPill.y;
            }
            onPositionChanged: mouse => {
                if (!pressed) return;
                const pt = mapToItem(bar.contentItem, mouse.x, mouse.y);
                if (!bar.pillDragging && (Math.abs(pt.x - bar.dragPressX) > 6 || Math.abs(pt.y - bar.dragPressY) > 6)) {
                    bar.pillDragging = true;
                    bar.hoverExpanded = false;
                }
                if (bar.pillDragging) {
                    bar.customPos = true;
                    bar.pillX = Math.max(12, Math.min(bar.width - compactPill.width - 12, pt.x - bar.dragGrabX));
                    bar.pillY = Math.max(8, Math.min(bar.height - compactPill.height - 12, pt.y - bar.dragGrabY));
                }
            }
            onReleased: {
                if (bar.pillDragging) {
                    bar.pillDragging = false;
                } else {
                    bar.sys.refreshControls();
                    bar.hoverExpanded = !bar.hoverExpanded;
                }
            }
            onDoubleClicked: bar.resetPosition()
        }

        Row {
            id: compactRow
            anchors.centerIn: parent
            spacing: 9

            // Crisp time only
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: Qt.formatDateTime(bar.shell.clock.date, "HH:mm")
                font.family: bar.theme.fontFamily
                font.pixelSize: 13
                font.weight: Font.Medium
                color: bar.theme.text
            }

            // Keyboard layout (EN / RU)
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: bar.hypr.keyboardLayout
                font.family: bar.theme.fontFamily
                font.pixelSize: 13
                color: bar.theme.secondary
            }

            // Minimal notification / DND status indicator
            Rectangle {
                visible: bar.notifs.history.length > 0 && !bar.notifs.dnd
                width: 8
                height: 8
                radius: 4
                anchors.verticalCenter: parent.verticalCenter
                color: bar.notifs.unread > 0 ? bar.theme.accent : bar.theme.secondary
            }

            Text {
                visible: bar.notifs.dnd
                anchors.verticalCenter: parent.verticalCenter
                text: "󰂛"
                font.family: bar.theme.monoFamily
                font.pixelSize: 11
                color: bar.theme.purple
            }
        }
    }

    // =========================================================================
    // 2. Minimal Expanded Control Center Popup (cyan frosted glass)
    // =========================================================================
    GlassCard {
        id: overviewCard
        visible: bar.expanded
        theme: bar.theme
        radius: 28
        x: bar.clampedX(width)
        y: bar.clampedY(height)
        width: 492
        height: overviewCol.implicitHeight + 38

        HoverHandler {
            id: overviewHover
            onHoveredChanged: {
                if (hovered) collapseTimer.stop();
                else collapseTimer.restart();
            }
        }

        // Drag anywhere on the Control Center background to reposition anywhere on screen
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton
            cursorShape: bar.overviewDragging ? Qt.ClosedHandCursor : Qt.ArrowCursor
            onPressed: mouse => {
                collapseTimer.stop();
                const pt = mapToItem(bar.contentItem, mouse.x, mouse.y);
                if (!bar.customPos) {
                    bar.pillX = overviewCard.x;
                    bar.pillY = overviewCard.y;
                }
                bar.dragGrabX = pt.x - overviewCard.x;
                bar.dragGrabY = pt.y - overviewCard.y;
                bar.overviewDragging = true;
            }
            onPositionChanged: mouse => {
                if (!pressed) return;
                const pt = mapToItem(bar.contentItem, mouse.x, mouse.y);
                bar.customPos = true;
                bar.pillX = Math.max(12, Math.min(bar.width - overviewCard.width - 12, pt.x - bar.dragGrabX));
                bar.pillY = Math.max(8, Math.min(bar.height - overviewCard.height - 12, pt.y - bar.dragGrabY));
            }
            onReleased: bar.overviewDragging = false
            onDoubleClicked: bar.resetPosition()
        }

        Column {
            id: overviewCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.leftMargin: 20
            anchors.rightMargin: 20
            anchors.topMargin: 16
            spacing: 14

            // --- Header Row: Left Moon (DND) · Center Clock + Date · Right Bell (Notifications) ---
            Item {
                width: parent.width
                height: 84

                // Top-left circular button: Moon (Do Not Disturb toggle)
                Rectangle {
                    readonly property bool kbdFocused: bar.pinnedExpanded && bar.focusId === "dnd"
                    anchors.left: parent.left
                    anchors.top: parent.top
                    width: 44
                    height: 44
                    radius: 22
                    color: dndBtnMa.containsMouse || kbdFocused
                        ? bar.theme.buttonHover
                        : bar.notifs.dnd ? bar.theme.purpleFill : bar.theme.buttonBg
                    border.width: kbdFocused ? 2 : (bar.notifs.dnd ? 1 : 0)
                    border.color: kbdFocused ? bar.theme.accent : bar.theme.purple

                    Text {
                        anchors.centerIn: parent
                        text: bar.notifs.dnd ? "󰖔" : "󰖔"
                        font.family: bar.theme.monoFamily
                        font.pixelSize: 18
                        color: bar.notifs.dnd ? bar.theme.purple : bar.theme.text
                    }

                    MouseArea {
                        id: dndBtnMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: bar.notifs.dnd = !bar.notifs.dnd
                    }
                }

                // Center: Large crisp Time + Date underneath (also draggable, double-click resets position)
                Column {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: parent.top
                    spacing: 2

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: Qt.formatDateTime(bar.shell.clock.date, "HH:mm")
                        font.family: bar.theme.fontFamily
                        font.pixelSize: 44
                        font.weight: Font.Medium
                        font.letterSpacing: -1.5
                        color: bar.theme.text
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: Qt.formatDateTime(bar.shell.clock.date, "dddd, MMMM d")
                        font.family: bar.theme.fontFamily
                        font.pixelSize: 14
                        color: dateLinkMa.containsMouse ? bar.theme.accent : bar.theme.secondary

                        MouseArea {
                            id: dateLinkMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: bar.openOverlayFromBar("calendar")
                        }
                    }
                }

                // Top-right circular button: Bell (Notification Center)
                Rectangle {
                    readonly property bool kbdFocused: bar.pinnedExpanded && bar.focusId === "bell"
                    anchors.right: parent.right
                    anchors.top: parent.top
                    width: 44
                    height: 44
                    radius: 22
                    color: bellBtnMa.containsMouse || kbdFocused ? bar.theme.buttonHover : bar.theme.buttonBg
                    border.width: kbdFocused ? 2 : 0
                    border.color: bar.theme.accent

                    Text {
                        anchors.centerIn: parent
                        text: bar.notifs.dnd ? "󰂛" : "󰂚"
                        font.family: bar.theme.monoFamily
                        font.pixelSize: 18
                        color: bar.notifs.unread > 0 ? bar.theme.accent : bar.theme.text
                    }

                    Rectangle {
                        visible: bar.notifs.unread > 0
                        width: 8
                        height: 8
                        radius: 4
                        anchors.top: parent.top
                        anchors.right: parent.right
                        anchors.topMargin: 8
                        anchors.rightMargin: 8
                        color: bar.theme.accent
                    }

                    MouseArea {
                        id: bellBtnMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: bar.openOverlayFromBar("notifications")
                    }
                }
            }

            // --- Middle Row: Left Weather Hero Tile + Right 2x3 Icon-Only Controls ---
            Row {
                width: parent.width
                spacing: 14

                // Left Hero Tile: Live Weather (click to refresh; shows CPU/RAM fallback while loading)
                GlassCard {
                    theme: bar.theme
                    warmTile: true
                    highlighted: bar.pinnedExpanded && bar.focusId === "weather"
                    radius: 21
                    width: parent.width - controlsSurface.width - 14
                    height: controlsSurface.height

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: bar.sys.refreshWeather()
                    }

                    Column {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.margins: 16
                        spacing: 6

                        Item {
                            width: parent.width
                            height: 20

                            Text {
                                anchors.left: parent.left
                                anchors.right: arrowGlyph.left
                                anchors.rightMargin: 6
                                anchors.verticalCenter: parent.verticalCenter
                                text: bar.sys.weatherLoaded ? bar.sys.weatherCity : "Weather"
                                elide: Text.ElideRight
                                font.family: bar.theme.fontFamily
                                font.pixelSize: 15
                                font.weight: Font.Medium
                                color: bar.theme.accentInk
                            }

                            Text {
                                id: arrowGlyph
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                text: "↗"
                                font.family: bar.theme.fontFamily
                                font.pixelSize: 15
                                color: bar.theme.accentInk
                                opacity: 0.85
                            }
                        }

                        Row {
                            spacing: 8

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: bar.sys.weatherGlyph
                                font.family: bar.theme.monoFamily
                                font.pixelSize: 28
                                color: bar.theme.accent
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: bar.sys.weatherLoaded
                                    ? (bar.sys.weatherTemp + '<font color="' + bar.theme.accent + '">°</font>')
                                    : "—"
                                textFormat: Text.StyledText
                                font.family: bar.theme.fontFamily
                                font.pixelSize: 36
                                font.letterSpacing: -1.0
                                color: bar.theme.text
                            }

                            Text {
                                visible: bar.sys.weatherLoaded && bar.sys.weatherFeels.length > 0
                                anchors.verticalCenter: parent.verticalCenter
                                topPadding: 8
                                text: bar.sys.weatherFeels + "°"
                                font.family: bar.theme.fontFamily
                                font.pixelSize: 16
                                color: bar.theme.secondary
                            }
                        }

                        Text {
                            width: parent.width
                            text: bar.sys.weatherLoaded
                                ? bar.sys.weatherDesc
                                : ("CPU " + bar.sys.cpuPercent + "% · RAM " + bar.sys.ramPercent + "%")
                            elide: Text.ElideRight
                            font.family: bar.theme.fontFamily
                            font.pixelSize: 14
                            color: bar.theme.secondary
                        }
                    }
                }

                // Right 2x3 Pure Icon Quick Controls (no text clutter)
                Rectangle {
                    id: controlsSurface
                    width: 194
                    height: 132
                    radius: 21
                    color: bar.theme.controlBg
                    border.width: 1
                    border.color: bar.theme.rimBorder

                    Grid {
                        anchors.centerIn: parent
                        columns: 3
                        spacing: 7

                        // 1. Wi-Fi / Network (left-click toggles Wi-Fi; right-click runs Speedtest)
                        Rectangle {
                            readonly property bool kbdFocused: bar.pinnedExpanded && bar.focusId === "wifi"
                            width: 54; height: 54; radius: 16
                            color: wifiTileMa.containsMouse || kbdFocused
                                ? bar.theme.buttonHover
                                : bar.sys.wifiEnabled ? bar.theme.accentFill : bar.theme.buttonBg
                            border.width: kbdFocused ? 2 : 0
                            border.color: bar.theme.accent
                            Text {
                                anchors.centerIn: parent
                                text: bar.sys.networkType === "ethernet" ? "󰈀" : (bar.sys.wifiEnabled ? "󰤨" : "󰤭")
                                font.family: bar.theme.monoFamily
                                font.pixelSize: 20
                                color: bar.sys.wifiEnabled || bar.sys.networkName ? bar.theme.accentInk : bar.theme.muted
                            }
                            MouseArea {
                                id: wifiTileMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                onClicked: mouse => {
                                    if (mouse.button === Qt.RightButton) bar.openOverlayFromBar("speedtest");
                                    else bar.sys.toggleWifi();
                                }
                            }
                        }

                        // 2. Sound (click = Audio Mixer, scroll = volume ±5%, right-click = mute)
                        Rectangle {
                            readonly property bool kbdFocused: bar.pinnedExpanded && bar.focusId === "sound"
                            width: 54; height: 54; radius: 16
                            color: soundTileMa.containsMouse || kbdFocused
                                ? bar.theme.buttonHover
                                : bar.sys.audioMuted ? bar.theme.powerFill : bar.theme.buttonBg
                            border.width: kbdFocused ? 2 : 0
                            border.color: bar.theme.accent
                            Text {
                                anchors.centerIn: parent
                                text: bar.sys.audioMuted ? "󰖁" : "󰕾"
                                font.family: bar.theme.monoFamily
                                font.pixelSize: 20
                                color: bar.sys.audioMuted ? bar.theme.red : bar.theme.text
                            }
                            MouseArea {
                                id: soundTileMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                onClicked: mouse => {
                                    if (mouse.button === Qt.RightButton) bar.sys.toggleAudioMute();
                                    else bar.openOverlayFromBar("mixer");
                                }
                                onWheel: wheel => bar.sys.adjustAudioVolume(wheel.angleDelta.y > 0 ? 0.05 : -0.05)
                            }
                        }

                        // 3. System Stats (click = CPU/RAM/Battery stats popup)
                        Rectangle {
                            readonly property bool kbdFocused: bar.pinnedExpanded && bar.focusId === "stats"
                            width: 54; height: 54; radius: 16
                            color: statsTileMa.containsMouse || kbdFocused ? bar.theme.buttonHover : bar.theme.buttonBg
                            border.width: kbdFocused ? 2 : 0
                            border.color: bar.theme.accent
                            Text {
                                anchors.centerIn: parent
                                text: "󰄪"
                                font.family: bar.theme.monoFamily
                                font.pixelSize: 20
                                color: bar.theme.text
                            }
                            MouseArea {
                                id: statsTileMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                onClicked: mouse => {
                                    if (mouse.button === Qt.RightButton) bar.openOverlayFromBar("displays");
                                    else bar.openOverlayFromBar("stats");
                                }
                            }
                        }

                        // 4. Clipboard History (left-click = Clipboard, right-click = Region Screenshot)
                        Rectangle {
                            readonly property bool kbdFocused: bar.pinnedExpanded && bar.focusId === "clip"
                            width: 54; height: 54; radius: 16
                            color: clipTileMa.containsMouse || kbdFocused ? bar.theme.buttonHover : bar.theme.buttonBg
                            border.width: kbdFocused ? 2 : 0
                            border.color: bar.theme.accent
                            Text {
                                anchors.centerIn: parent
                                text: "󰅌"
                                font.family: bar.theme.monoFamily
                                font.pixelSize: 20
                                color: bar.theme.text
                            }
                            MouseArea {
                                id: clipTileMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                onClicked: mouse => {
                                    if (mouse.button === Qt.RightButton) {
                                        bar.hoverExpanded = false;
                                        bar.pinnedExpanded = false;
                                        bar.shell.screenshotRegion();
                                    } else {
                                        bar.openOverlayFromBar("clipboard");
                                    }
                                }
                            }
                        }

                        // 5. Bluetooth (left-click = Bluetooth Device Picker, right-click = toggle power)
                        Rectangle {
                            readonly property bool kbdFocused: bar.pinnedExpanded && bar.focusId === "bt"
                            width: 54; height: 54; radius: 16
                            color: btTileMa.containsMouse || kbdFocused
                                ? bar.theme.buttonHover
                                : bar.sys.bluetoothPowered ? bar.theme.accentFill : bar.theme.buttonBg
                            border.width: kbdFocused ? 2 : 0
                            border.color: bar.theme.accent
                            Text {
                                anchors.centerIn: parent
                                text: bar.sys.bluetoothPowered ? "󰂯" : "󰂲"
                                font.family: bar.theme.monoFamily
                                font.pixelSize: 20
                                color: bar.sys.bluetoothPowered ? bar.theme.accentInk : bar.theme.muted
                            }
                            MouseArea {
                                id: btTileMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                onClicked: mouse => {
                                    if (mouse.button === Qt.RightButton) bar.sys.toggleBluetooth();
                                    else bar.openOverlayFromBar("bluetooth");
                                }
                            }
                        }

                        // 6. Power Menu (soft coral-red tint)
                        Rectangle {
                            readonly property bool kbdFocused: bar.pinnedExpanded && bar.focusId === "power"
                            width: 54; height: 54; radius: 16
                            color: pwrTileMa.containsMouse || kbdFocused ? bar.theme.powerFillHover : bar.theme.powerFill
                            border.width: kbdFocused ? 2 : 0
                            border.color: bar.theme.red
                            Text {
                                anchors.centerIn: parent
                                text: "⏻"
                                font.family: bar.theme.monoFamily
                                font.pixelSize: 20
                                color: bar.theme.red
                            }
                            MouseArea {
                                id: pwrTileMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: bar.openOverlayFromBar("power")
                            }
                        }
                    }
                }
            }

            // --- Next Up / Google Calendar Strip (click to open full Calendar pane) ---
            Rectangle {
                id: calStrip
                readonly property bool kbdFocused: bar.pinnedExpanded && bar.focusId === "cal"
                readonly property var ev: bar.cal.nextEvent
                width: parent.width
                height: 54
                radius: 18
                color: calStripMa.containsMouse || kbdFocused ? bar.theme.buttonHover : bar.theme.controlBg
                border.width: kbdFocused ? 2 : 1
                border.color: kbdFocused
                    ? bar.theme.accent
                    : bar.cal.nextEventSoon ? bar.theme.accentBorder : bar.theme.rimBorder

                MouseArea {
                    id: calStripMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: bar.openOverlayFromBar("calendar")
                }

                // Left accent bar (calendar color or cyan)
                Rectangle {
                    anchors.left: parent.left
                    anchors.leftMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    width: 3.5
                    height: 28
                    radius: 2
                    color: calStrip.ev ? calStrip.ev.color : bar.theme.accent
                }

                // Event info
                Column {
                    anchors.left: parent.left
                    anchors.leftMargin: 24
                    anchors.right: calRightRow.left
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2

                    Text {
                        width: parent.width
                        elide: Text.ElideRight
                        font.family: bar.theme.fontFamily
                        font.pixelSize: 13
                        font.weight: Font.Medium
                        color: bar.theme.text
                        text: calStrip.ev
                            ? calStrip.ev.title
                            : (bar.cal.loading ? "Syncing Google Calendar..." : "No upcoming events")
                    }

                    Text {
                        width: parent.width
                        elide: Text.ElideRight
                        font.family: bar.theme.fontFamily
                        font.pixelSize: 11
                        color: bar.theme.secondary
                        text: {
                            const e = calStrip.ev;
                            if (!e) return "Click to open Google Calendar";
                            const t = e.allDay ? "All day" : (e.startTime + (e.endTime ? (" – " + e.endTime) : ""));
                            return t + (e.calendarName ? ("  ·  " + e.calendarName) : "");
                        }
                    }
                }

                // Right countdown pill + quick Join button
                Row {
                    id: calRightRow
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6

                    Rectangle {
                        visible: !!calStrip.ev && bar.cal.nextEventCountdown.length > 0
                        width: calCdText.implicitWidth + 14
                        height: 22
                        radius: 11
                        color: bar.cal.nextEventSoon ? bar.theme.accentFillHover : bar.theme.buttonBg
                        Text {
                            id: calCdText
                            anchors.centerIn: parent
                            text: bar.cal.nextEventCountdown
                            font.family: bar.theme.monoFamily
                            font.pixelSize: 10
                            font.bold: bar.cal.nextEventSoon
                            color: bar.cal.nextEventSoon ? bar.theme.accentInk : bar.theme.secondary
                        }
                    }

                    Rectangle {
                        visible: !!calStrip.ev && calStrip.ev.meetUrl.length > 0
                        width: calJoinTxt.implicitWidth + 14
                        height: 24
                        radius: 12
                        color: calJoinMa.containsMouse ? bar.theme.accentFillHover : bar.theme.accentFill
                        border.width: 1
                        border.color: bar.theme.accentBorder
                        Text {
                            id: calJoinTxt
                            anchors.centerIn: parent
                            text: "󰍫 Join"
                            font.family: bar.theme.monoFamily
                            font.pixelSize: 11
                            color: bar.theme.accentInk
                        }
                        MouseArea {
                            id: calJoinMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                bar.hoverExpanded = false;
                                bar.pinnedExpanded = false;
                                if (calStrip.ev && calStrip.ev.meetUrl) {
                                    bar.shell.runCommand(["xdg-open", calStrip.ev.meetUrl]);
                                }
                            }
                        }
                    }

                    Text {
                        visible: !calStrip.ev || calStrip.ev.meetUrl.length === 0
                        anchors.verticalCenter: parent.verticalCenter
                        text: "󰃭"
                        font.family: bar.theme.monoFamily
                        font.pixelSize: 15
                        color: bar.theme.accent
                        opacity: 0.85
                    }
                }
            }

            // --- Media Player Strip (shown automatically when media is active, with live seek bar) ---
            Rectangle {
                visible: !!bar.sys.mediaPlayer
                width: parent.width
                height: 82
                radius: 21
                color: bar.theme.controlBg
                border.width: 1
                border.color: bar.theme.rimBorder

                Row {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    spacing: 12

                    // Album Art
                    Rectangle {
                        width: 56; height: 56; radius: 13
                        anchors.verticalCenter: parent.verticalCenter
                        color: bar.theme.accentFill
                        clip: true

                        Image {
                            anchors.fill: parent
                            source: bar.sys.mediaArtUrl
                            fillMode: Image.PreserveAspectCrop
                            visible: status === Image.Ready && !!bar.sys.mediaArtUrl
                        }

                        Text {
                            anchors.centerIn: parent
                            text: "󰎈"
                            font.family: bar.theme.monoFamily
                            font.pixelSize: 20
                            color: bar.theme.accent
                            visible: !bar.sys.mediaArtUrl
                        }
                    }

                    // Track info + interactive seek bar
                    Column {
                        width: parent.width - 70
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 5

                        // Top row: Title/Artist on left + Prev / Play-Pause / Next on right
                        Item {
                            width: parent.width
                            height: 36

                            Column {
                                anchors.left: parent.left
                                anchors.right: mediaBtns.left
                                anchors.rightMargin: 10
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 1

                                Text {
                                    width: parent.width
                                    text: bar.sys.mediaTitle
                                    elide: Text.ElideRight
                                    font.family: bar.theme.fontFamily
                                    font.pixelSize: 14
                                    font.weight: Font.Medium
                                    color: bar.theme.text
                                }

                                Text {
                                    width: parent.width
                                    text: bar.sys.mediaArtist || bar.sys.mediaPlayerName || "Media"
                                    elide: Text.ElideRight
                                    font.family: bar.theme.fontFamily
                                    font.pixelSize: 12
                                    color: bar.theme.secondary
                                }
                            }

                            Row {
                                id: mediaBtns
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 6

                                Rectangle {
                                    readonly property bool kbdFocused: bar.pinnedExpanded && bar.focusId === "prev"
                                    width: 28; height: 28; radius: 10
                                    color: prevMa.containsMouse || kbdFocused ? bar.theme.buttonHover : "transparent"
                                    border.width: kbdFocused ? 2 : 0
                                    border.color: bar.theme.accent
                                    Text { anchors.centerIn: parent; text: "󰒮"; font.family: bar.theme.monoFamily; font.pixelSize: 14; color: bar.theme.text }
                                    MouseArea { id: prevMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: bar.sys.mediaPrev() }
                                }

                                Rectangle {
                                    readonly property bool kbdFocused: bar.pinnedExpanded && bar.focusId === "play"
                                    width: 34; height: 34; radius: 11
                                    color: playMa.containsMouse || kbdFocused ? bar.theme.accentFillHover : bar.theme.accentFill
                                    border.width: kbdFocused ? 2 : 0
                                    border.color: bar.theme.accent
                                    Text { anchors.centerIn: parent; text: bar.sys.mediaPlaying ? "󰏤" : "󰐊"; font.family: bar.theme.monoFamily; font.pixelSize: 15; color: bar.theme.accentInk }
                                    MouseArea { id: playMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: bar.sys.mediaToggle() }
                                }

                                Rectangle {
                                    readonly property bool kbdFocused: bar.pinnedExpanded && bar.focusId === "next"
                                    width: 28; height: 28; radius: 10
                                    color: nextMa.containsMouse || kbdFocused ? bar.theme.buttonHover : "transparent"
                                    border.width: kbdFocused ? 2 : 0
                                    border.color: bar.theme.accent
                                    Text { anchors.centerIn: parent; text: "󰒭"; font.family: bar.theme.monoFamily; font.pixelSize: 14; color: bar.theme.text }
                                    MouseArea { id: nextMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: bar.sys.mediaNext() }
                                }
                            }
                        }

                        // Bottom row: Live Seek Bar (0:01 ━━━|━━━━━━━━ 0:08)
                        Row {
                            visible: bar.sys.mediaLength > 0
                            width: parent.width
                            spacing: 8

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: bar.sys.formatDuration(bar.sys.mediaPosition)
                                font.family: bar.theme.monoFamily
                                font.pixelSize: 11
                                color: bar.theme.secondary
                            }

                            Item {
                                id: seekTrack
                                width: parent.width - 78
                                height: 16
                                anchors.verticalCenter: parent.verticalCenter
                                readonly property real ratio: bar.sys.mediaLength > 0
                                    ? Math.max(0, Math.min(1, bar.sys.mediaPosition / bar.sys.mediaLength)) : 0

                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width
                                    height: 5
                                    radius: 2.5
                                    color: bar.theme.sliderTrack

                                    Rectangle {
                                        height: parent.height
                                        width: Math.max(6, parent.width * seekTrack.ratio)
                                        radius: 2.5
                                        color: bar.theme.accent
                                    }
                                }

                                // Vertical pill thumb
                                Rectangle {
                                    width: 3
                                    height: 12
                                    radius: 1.5
                                    anchors.verticalCenter: parent.verticalCenter
                                    x: Math.max(0, Math.min(parent.width - width, parent.width * seekTrack.ratio - width / 2))
                                    color: bar.theme.text
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: mouse => bar.sys.mediaSeekTo((mouse.x / width) * bar.sys.mediaLength)
                                    onPositionChanged: mouse => {
                                        if (pressed) bar.sys.mediaSeekTo((mouse.x / width) * bar.sys.mediaLength);
                                    }
                                }
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: bar.sys.formatDuration(bar.sys.mediaLength)
                                font.family: bar.theme.monoFamily
                                font.pixelSize: 11
                                color: bar.theme.secondary
                            }
                        }
                    }
                }
            }

            // --- Minimal Footer: Left Workspace Dots · Right System Tray Icons ---
            Item {
                width: parent.width
                height: 30

                // Left: minimalist workspace dots (click to jump, scroll to step, right-click for Overview)
                Row {
                    anchors.left: parent.left
                    anchors.leftMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 14

                    Repeater {
                        model: bar.hypr.currentMonitorWorkspaces

                        Item {
                            required property var modelData
                            readonly property bool isActive: modelData.id === bar.hypr.activeWorkspaceId
                            readonly property bool isOccupied: modelData.windows > 0
                            width: isActive ? 28 : 6
                            height: 22

                            Behavior on width { NumberAnimation { duration: 150; easing.type: Easing.InOutCubic } }

                            Rectangle {
                                anchors.centerIn: parent
                                width: parent.width
                                height: 6
                                radius: 3
                                color: isActive
                                    ? bar.theme.accent
                                    : isOccupied
                                        ? bar.theme.purple
                                        : bar.theme.dotInactive
                            }

                            MouseArea {
                                anchors.fill: parent
                                anchors.margins: -4
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: mouse => {
                                    if (mouse.button === Qt.RightButton) bar.openOverlayFromBar("overview");
                                    else bar.hypr.focusWorkspace(modelData.id);
                                }
                            }
                        }
                    }
                }

                // Right: clean System Tray icons
                Row {
                    anchors.right: parent.right
                    anchors.rightMargin: 4
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 10

                    Repeater {
                        model: SystemTray.items

                        Rectangle {
                            required property var modelData
                            width: 26; height: 26; radius: 8
                            color: trayMa.containsMouse ? bar.theme.buttonHover : "transparent"

                            Image {
                                anchors.centerIn: parent
                                width: 18; height: 18
                                source: modelData.icon || ""
                                smooth: true
                            }

                            MouseArea {
                                id: trayMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                onClicked: mouse => {
                                    if (mouse.button === Qt.LeftButton) modelData.activate();
                                    else modelData.secondaryActivate();
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
