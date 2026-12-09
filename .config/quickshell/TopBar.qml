// Floating frosted-glass top pill with hover-to-expand Control Center.
// Automatically conceals itself when a window is fullscreen.
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.SystemTray

PanelWindow {
    id: bar

    required property var shell
    required property var theme
    required property var hypr
    required property var sys
    required property var notifs

    property bool hoverExpanded: false
    property bool pillDragging: false
    property bool overviewDragging: false
    property bool customPos: false
    property real pillX: 0
    property real pillY: 8
    property real dragGrabX: 0
    property real dragGrabY: 0
    property real dragPressX: 0
    property real dragPressY: 0

    readonly property bool expanded: (hoverExpanded || overviewDragging) && !pillDragging && shell.activeOverlay === ""

    visible: shell.barVisible && (!hypr.isFullscreen || expanded || shell.activeOverlay !== "")

    // Full-screen overlay layer with a tight Wayland input mask:
    // everything outside the pill/Control Center is 100% click-through,
    // while letting you drag the pill/Control Center anywhere (X and Y) across the monitor.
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

    // Hover-intent delay (220ms) so brushing past the pill never pops up accidentally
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
            if (!compactHover.hovered && !overviewHover.hovered && !bar.overviewDragging) {
                bar.hoverExpanded = false;
            }
        }
    }

    // --- Compact Top Pill (drag anywhere on the monitor; double-click to reset top-center) ---
    GlassCard {
        id: compactPill
        visible: !bar.expanded
        theme: bar.theme
        compact: true
        x: bar.clampedX(width)
        y: bar.clampedY(height)
        height: bar.theme.barHeight
        width: compactRow.implicitWidth + 26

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

        // Drag anywhere on the pill to move it freely across the whole monitor (double-click to re-center)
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
            spacing: 12

            // Dynamic workspace dots (sliding cyan active pill, soft violet occupied)
            Row {
                spacing: 7
                anchors.verticalCenter: parent.verticalCenter

                Repeater {
                    model: bar.hypr.currentMonitorWorkspaces

                    Item {
                        required property var modelData
                        readonly property bool isActive: modelData.id === bar.hypr.activeWorkspaceId
                        readonly property bool isOccupied: modelData.windows > 0

                        width: isActive ? 24 : 8
                        height: 22
                        anchors.verticalCenter: parent.verticalCenter

                        Behavior on width {
                            NumberAnimation { duration: 150; easing.type: Easing.InOutCubic }
                        }

                        Rectangle {
                            anchors.centerIn: parent
                            width: parent.width
                            height: 7
                            radius: 3.5
                            color: isActive
                                ? bar.theme.accent
                                : isOccupied
                                    ? bar.theme.purple
                                    : bar.theme.dotInactive
                            opacity: isActive ? 1.0 : (isOccupied ? 0.85 : 0.45)
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: bar.hypr.focusWorkspace(modelData.id)
                        }
                    }
                }
            }

            // Subtle divider
            Rectangle {
                width: 1; height: 13
                anchors.verticalCenter: parent.verticalCenter
                color: bar.theme.rimBorder
            }

            // Media indicator when playing
            Row {
                visible: bar.sys.mediaPlaying
                spacing: 5
                anchors.verticalCenter: parent.verticalCenter

                Text {
                    text: "󰎈"
                    font.family: bar.theme.monoFamily
                    font.pixelSize: 12
                    color: bar.theme.accent
                }

                Text {
                    text: bar.sys.mediaTitle
                    width: Math.min(implicitWidth, 120)
                    elide: Text.ElideRight
                    font.family: bar.theme.fontFamily
                    font.pixelSize: bar.theme.smallSize
                    color: bar.theme.secondary
                }
            }

            // Clock
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: Qt.formatDateTime(bar.shell.clock.date, "ddd dd MMM  HH:mm")
                font.family: bar.theme.fontFamily
                font.pixelSize: bar.theme.fontSize
                font.weight: Font.Medium
                color: bar.theme.text
            }

            // Divider
            Rectangle {
                width: 1; height: 13
                anchors.verticalCenter: parent.verticalCenter
                color: bar.theme.rimBorder
            }

            // Layout badge (EN / RU)
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: bar.hypr.keyboardLayout
                font.family: bar.theme.monoFamily
                font.pixelSize: bar.theme.smallSize
                font.bold: true
                color: bar.hypr.keyboardLayout === "RU" ? bar.theme.accent : bar.theme.secondary
            }

            // Unread notifications indicator
            Row {
                visible: bar.notifs.unread > 0 || bar.notifs.dnd
                spacing: 4
                anchors.verticalCenter: parent.verticalCenter

                Text {
                    text: bar.notifs.dnd ? "󰂛" : "󰂚"
                    font.family: bar.theme.monoFamily
                    font.pixelSize: 12
                    color: bar.notifs.dnd ? bar.theme.muted : bar.theme.accent
                }

                Text {
                    visible: !bar.notifs.dnd && bar.notifs.unread > 0
                    text: String(bar.notifs.unread)
                    font.family: bar.theme.monoFamily
                    font.pixelSize: 10
                    font.bold: true
                    color: bar.theme.accentInk
                }
            }

            // Volume
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: bar.sys.audioMuted
                    ? "󰖁"
                    : "󰕾 " + Math.round(bar.sys.audioVolume * 100) + "%"
                font.family: bar.theme.monoFamily
                font.pixelSize: bar.theme.smallSize
                color: bar.sys.audioMuted ? bar.theme.red : bar.theme.secondary
            }

            // Battery (if laptop battery present)
            Text {
                visible: bar.sys.hasBattery
                anchors.verticalCenter: parent.verticalCenter
                text: (bar.sys.batteryCharging ? "󰂄 " : "󰁹 ") + Math.round(bar.sys.batteryPercent) + "%"
                font.family: bar.theme.monoFamily
                font.pixelSize: bar.theme.smallSize
                color: bar.sys.batteryPercent <= 20 && !bar.sys.batteryCharging
                    ? bar.theme.red
                    : bar.sys.batteryCharging
                        ? bar.theme.green
                        : bar.theme.secondary
            }
        }
    }

    // --- Expanded Control Center Overview (drag anywhere on the monitor; double-click to reset top-center) ---
    GlassCard {
        id: overviewCard
        visible: bar.expanded
        theme: bar.theme
        x: bar.clampedX(width)
        y: bar.clampedY(height)
        width: 536
        height: overviewCol.implicitHeight + 28

        HoverHandler {
            id: overviewHover
            onHoveredChanged: {
                if (hovered) collapseTimer.stop();
                else collapseTimer.restart();
            }
        }

        // Drag anywhere on the Control Center background to move it freely across the whole monitor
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
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            anchors.topMargin: 8
            anchors.bottomMargin: 16
            spacing: 12

            // Visible drag handle bar (grab & drag anywhere on screen; double-click to snap back top-center)
            Item {
                width: parent.width
                height: 16

                Rectangle {
                    anchors.centerIn: parent
                    width: 56
                    height: 4
                    radius: 2
                    color: ovGripMa.containsMouse || bar.overviewDragging
                        ? bar.theme.accent : bar.theme.rimBorder
                }

                MouseArea {
                    id: ovGripMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: bar.overviewDragging ? Qt.ClosedHandCursor : Qt.OpenHandCursor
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
            }

            // Top row: Left Hero Stats/Date Tile + Right 2x3 Quick Controls Grid
            Row {
                width: parent.width
                spacing: 12

                // Left Hero Tile (Date, Clock, CPU, RAM, Battery)
                GlassCard {
                    theme: bar.theme
                    warmTile: true
                    width: parent.width - controlsGridCard.width - 12
                    height: controlsGridCard.height

                    Column {
                        anchors.fill: parent
                        anchors.margins: 16
                        spacing: 6

                        Text {
                            text: Qt.formatDateTime(bar.shell.clock.date, "HH:mm")
                            font.family: bar.theme.monoFamily
                            font.pixelSize: 28
                            font.bold: true
                            color: bar.theme.text
                        }

                        Text {
                            text: Qt.formatDateTime(bar.shell.clock.date, "dddd, dd MMMM")
                            font.family: bar.theme.fontFamily
                            font.pixelSize: bar.theme.smallSize
                            color: bar.theme.accentInk
                        }

                        Item { width: 1; height: 4 }

                        Row {
                            spacing: 14

                            Column {
                                spacing: 1
                                Text {
                                    text: "CPU"
                                    font.family: bar.theme.monoFamily
                                    font.pixelSize: 9
                                    color: bar.theme.muted
                                }
                                Text {
                                    text: bar.sys.cpuPercent + "%"
                                    font.family: bar.theme.monoFamily
                                    font.pixelSize: 12
                                    font.bold: true
                                    color: bar.sys.cpuPercent > 80 ? bar.theme.red : bar.theme.text
                                }
                            }

                            Column {
                                spacing: 1
                                Text {
                                    text: "RAM"
                                    font.family: bar.theme.monoFamily
                                    font.pixelSize: 9
                                    color: bar.theme.muted
                                }
                                Text {
                                    text: bar.sys.ramPercent + "%"
                                    font.family: bar.theme.monoFamily
                                    font.pixelSize: 12
                                    font.bold: true
                                    color: bar.sys.ramPercent > 85 ? bar.theme.amber : bar.theme.text
                                }
                            }

                            Column {
                                visible: bar.sys.hasBattery
                                spacing: 1
                                Text {
                                    text: "BAT"
                                    font.family: bar.theme.monoFamily
                                    font.pixelSize: 9
                                    color: bar.theme.muted
                                }
                                Text {
                                    text: Math.round(bar.sys.batteryPercent) + "%"
                                    font.family: bar.theme.monoFamily
                                    font.pixelSize: 12
                                    font.bold: true
                                    color: bar.sys.batteryCharging ? bar.theme.green : bar.theme.text
                                }
                            }
                        }

                        Text {
                            text: bar.sys.ramUsedText
                            font.family: bar.theme.monoFamily
                            font.pixelSize: 10
                            color: bar.theme.secondary
                        }
                    }
                }

                // Right 2x3 Quick Controls Cluster (ExposedCat PillOverview grid)
                Rectangle {
                    id: controlsGridCard
                    width: 204
                    height: 138
                    radius: bar.theme.tileRadius
                    color: bar.theme.controlBg
                    border.width: 1
                    border.color: bar.theme.rimBorder

                    Grid {
                        anchors.centerIn: parent
                        columns: 3
                        spacing: 8

                        // 1. Wi-Fi toggle
                        Rectangle {
                            width: 56; height: 54; radius: bar.theme.controlRadius
                            color: wifiMa.containsMouse
                                ? bar.theme.buttonHover
                                : bar.sys.wifiEnabled ? bar.theme.accentFill : bar.theme.buttonBg
                            Column {
                                anchors.centerIn: parent; spacing: 2
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: bar.sys.networkType === "ethernet" ? "󰈀" : (bar.sys.wifiEnabled ? "󰤨" : "󰤭")
                                    font.family: bar.theme.monoFamily; font.pixelSize: 16
                                    color: bar.sys.wifiEnabled || bar.sys.networkName ? bar.theme.accentInk : bar.theme.muted
                                }
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: bar.sys.networkType === "ethernet" ? "LAN" : "Wi-Fi"
                                    font.family: bar.theme.fontFamily; font.pixelSize: 9
                                    color: bar.theme.secondary
                                }
                            }
                            MouseArea {
                                id: wifiMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: bar.sys.toggleWifi()
                            }
                        }

                        // 2. Bluetooth toggle
                        Rectangle {
                            width: 56; height: 54; radius: bar.theme.controlRadius
                            color: btMa.containsMouse
                                ? bar.theme.buttonHover
                                : bar.sys.bluetoothPowered ? bar.theme.accentFill : bar.theme.buttonBg
                            Column {
                                anchors.centerIn: parent; spacing: 2
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: bar.sys.bluetoothPowered ? "󰂯" : "󰂲"
                                    font.family: bar.theme.monoFamily; font.pixelSize: 16
                                    color: bar.sys.bluetoothPowered ? bar.theme.accentInk : bar.theme.muted
                                }
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: "BT"
                                    font.family: bar.theme.fontFamily; font.pixelSize: 9
                                    color: bar.theme.secondary
                                }
                            }
                            MouseArea {
                                id: btMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: bar.sys.toggleBluetooth()
                            }
                        }

                        // 3. Do Not Disturb toggle
                        Rectangle {
                            width: 56; height: 54; radius: bar.theme.controlRadius
                            color: dndMa.containsMouse
                                ? bar.theme.buttonHover
                                : bar.notifs.dnd ? bar.theme.purpleFill : bar.theme.buttonBg
                            Column {
                                anchors.centerIn: parent; spacing: 2
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: bar.notifs.dnd ? "󰂛" : "󰂚"
                                    font.family: bar.theme.monoFamily; font.pixelSize: 16
                                    color: bar.notifs.dnd ? bar.theme.purple : bar.theme.secondary
                                }
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: "DND"
                                    font.family: bar.theme.fontFamily; font.pixelSize: 9
                                    color: bar.theme.secondary
                                }
                            }
                            MouseArea {
                                id: dndMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: bar.notifs.dnd = !bar.notifs.dnd
                            }
                        }

                        // 4. Region Screenshot
                        Rectangle {
                            width: 56; height: 54; radius: bar.theme.controlRadius
                            color: shotMa.containsMouse ? bar.theme.buttonHover : bar.theme.buttonBg
                            Column {
                                anchors.centerIn: parent; spacing: 2
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: "󰹑"
                                    font.family: bar.theme.monoFamily; font.pixelSize: 16
                                    color: bar.theme.text
                                }
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: "Shot"
                                    font.family: bar.theme.fontFamily; font.pixelSize: 9
                                    color: bar.theme.secondary
                                }
                            }
                            MouseArea {
                                id: shotMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: { bar.hoverExpanded = false; bar.shell.screenshotRegion(); }
                            }
                        }

                        // 5. Color Picker
                        Rectangle {
                            width: 56; height: 54; radius: bar.theme.controlRadius
                            color: pickMa.containsMouse ? bar.theme.buttonHover : bar.theme.buttonBg
                            Column {
                                anchors.centerIn: parent; spacing: 2
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: "󰈋"
                                    font.family: bar.theme.monoFamily; font.pixelSize: 16
                                    color: bar.theme.text
                                }
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: "Color"
                                    font.family: bar.theme.fontFamily; font.pixelSize: 9
                                    color: bar.theme.secondary
                                }
                            }
                            MouseArea {
                                id: pickMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: { bar.hoverExpanded = false; bar.shell.pickColor(); }
                            }
                        }

                        // 6. Power Menu
                        Rectangle {
                            width: 56; height: 54; radius: bar.theme.controlRadius
                            color: pwrMa.containsMouse ? bar.theme.powerFillHover : bar.theme.powerFill
                            Column {
                                anchors.centerIn: parent; spacing: 2
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: "⏻"
                                    font.family: bar.theme.monoFamily; font.pixelSize: 16
                                    color: bar.theme.red
                                }
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: "Power"
                                    font.family: bar.theme.fontFamily; font.pixelSize: 9
                                    color: bar.theme.red
                                }
                            }
                            MouseArea {
                                id: pwrMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: { bar.hoverExpanded = false; bar.shell.toggleOverlay("power"); }
                            }
                        }
                    }
                }
            }

            // Draggable Volume Slider Bar
            Rectangle {
                width: parent.width
                height: 40
                radius: bar.theme.controlRadius
                color: bar.theme.controlBg
                border.width: 1
                border.color: bar.theme.rimBorder

                Row {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 14
                    spacing: 12

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: bar.sys.audioMuted ? "󰖁" : "󰕾"
                        font.family: bar.theme.monoFamily
                        font.pixelSize: 16
                        color: bar.sys.audioMuted ? bar.theme.red : bar.theme.accent

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: bar.sys.toggleAudioMute()
                        }
                    }

                    // Slider track
                    Item {
                        id: sliderTrack
                        width: parent.width - 78
                        height: 24
                        anchors.verticalCenter: parent.verticalCenter

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width
                            height: 8
                            radius: 4
                            color: bar.theme.sliderTrack

                            Rectangle {
                                height: parent.height
                                width: Math.max(8, parent.width * Math.min(1, bar.sys.audioVolume))
                                radius: 4
                                color: bar.sys.audioMuted ? bar.theme.muted : bar.theme.accent
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onPressed: mouse => bar.sys.setAudioVolume(mouse.x / width)
                            onPositionChanged: mouse => {
                                if (pressed) bar.sys.setAudioVolume(mouse.x / width);
                            }
                        }
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 38
                        horizontalAlignment: Text.AlignRight
                        text: Math.round(bar.sys.audioVolume * 100) + "%"
                        font.family: bar.theme.monoFamily
                        font.pixelSize: bar.theme.smallSize
                        color: bar.theme.secondary
                    }
                }
            }

            // Media Player Strip (shown automatically when Spotify / browser / player is active)
            Rectangle {
                visible: !!bar.sys.mediaPlayer
                width: parent.width
                height: 54
                radius: bar.theme.controlRadius
                color: bar.theme.controlBg
                border.width: 1
                border.color: bar.theme.rimBorder

                Row {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    spacing: 12

                    Rectangle {
                        width: 36; height: 36; radius: 10
                        anchors.verticalCenter: parent.verticalCenter
                        color: bar.theme.accentFill
                        clip: true

                        Image {
                            anchors.fill: parent
                            source: bar.sys.mediaArtUrl
                            fillMode: Image.PreserveAspectCrop
                            visible: status === Image.Ready
                        }

                        Text {
                            anchors.centerIn: parent
                            text: "󰎈"
                            font.family: bar.theme.monoFamily
                            font.pixelSize: 16
                            color: bar.theme.accent
                            visible: !bar.sys.mediaArtUrl
                        }
                    }

                    Column {
                        width: parent.width - 150
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 1

                        Text {
                            width: parent.width
                            text: bar.sys.mediaTitle
                            elide: Text.ElideRight
                            font.family: bar.theme.fontFamily
                            font.pixelSize: bar.theme.fontSize
                            font.weight: Font.Medium
                            color: bar.theme.text
                        }

                        Text {
                            width: parent.width
                            text: bar.sys.mediaArtist || "Media Player"
                            elide: Text.ElideRight
                            font.family: bar.theme.fontFamily
                            font.pixelSize: bar.theme.smallSize
                            color: bar.theme.secondary
                        }
                    }

                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 6

                        Rectangle {
                            width: 28; height: 28; radius: 14
                            color: prevMa.containsMouse ? bar.theme.buttonHover : bar.theme.buttonBg
                            Text { anchors.centerIn: parent; text: "󰒮"; font.family: bar.theme.monoFamily; font.pixelSize: 13; color: bar.theme.text }
                            MouseArea { id: prevMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: bar.sys.mediaPrev() }
                        }

                        Rectangle {
                            width: 32; height: 32; radius: 16
                            color: playMa.containsMouse ? bar.theme.accentFillHover : bar.theme.accentFill
                            Text { anchors.centerIn: parent; text: bar.sys.mediaPlaying ? "󰏤" : "󰐊"; font.family: bar.theme.monoFamily; font.pixelSize: 15; color: bar.theme.accentInk }
                            MouseArea { id: playMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: bar.sys.mediaToggle() }
                        }

                        Rectangle {
                            width: 28; height: 28; radius: 14
                            color: nextMa.containsMouse ? bar.theme.buttonHover : bar.theme.buttonBg
                            Text { anchors.centerIn: parent; text: "󰒭"; font.family: bar.theme.monoFamily; font.pixelSize: 13; color: bar.theme.text }
                            MouseArea { id: nextMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: bar.sys.mediaNext() }
                        }
                    }
                }
            }

            // Footer bar: Workspace Dots + System Tray + Overlay Launchers
            Item {
                width: parent.width
                height: 34

                // Left: workspace dots
                Row {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    Repeater {
                        model: bar.hypr.currentMonitorWorkspaces

                        Item {
                            required property var modelData
                            readonly property bool isActive: modelData.id === bar.hypr.activeWorkspaceId
                            readonly property bool isOccupied: modelData.windows > 0
                            width: isActive ? 28 : 10
                            height: 26

                            Behavior on width { NumberAnimation { duration: 150; easing.type: Easing.InOutCubic } }

                            Rectangle {
                                anchors.centerIn: parent
                                width: parent.width
                                height: 8
                                radius: 4
                                color: isActive ? bar.theme.accent : (isOccupied ? bar.theme.purple : bar.theme.dotInactive)
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: bar.hypr.focusWorkspace(modelData.id)
                            }
                        }
                    }
                }

                // Right: System tray icons + Quick Panel buttons
                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6

                    // System tray icons (Discord, Telegram, Spotify, etc.)
                    Repeater {
                        model: SystemTray.items

                        Rectangle {
                            required property var modelData
                            width: 28; height: 28; radius: 10
                            color: trayMa.containsMouse ? bar.theme.buttonHover : "transparent"

                            Image {
                                anchors.centerIn: parent
                                width: 16; height: 16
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

                    // Quick Panel buttons (Launcher, Overview, Clipboard, Notifications)
                    Repeater {
                        model: [
                            { icon: "󰍉", overlay: "launcher" },
                            { icon: "󰕰", overlay: "overview" },
                            { icon: "󰅌", overlay: "clipboard" },
                            { icon: "󰂚", overlay: "notifications" },
                        ]

                        Rectangle {
                            required property var modelData
                            width: 30; height: 30; radius: 11
                            color: qMa.containsMouse ? bar.theme.buttonHover : bar.theme.buttonBg

                            Text {
                                anchors.centerIn: parent
                                text: modelData.icon
                                font.family: bar.theme.monoFamily
                                font.pixelSize: 13
                                color: modelData.overlay === "notifications" && bar.notifs.unread > 0
                                    ? bar.theme.accent : bar.theme.text
                            }

                            MouseArea {
                                id: qMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    bar.hoverExpanded = false;
                                    bar.shell.toggleOverlay(modelData.overlay);
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
