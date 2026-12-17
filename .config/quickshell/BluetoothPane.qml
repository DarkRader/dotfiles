// Native Quickshell Bluetooth device picker & manager (Super+B or Control Center BT tile).
// Uses Quickshell.Bluetooth (BlueZ D-Bus) — auto-scans while open and stops scanning when closed.
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Bluetooth

PanelWindow {
    id: btWin

    required property var shell
    required property var theme

    screen: shell.activeScreen
    visible: shell.activeOverlay === "bluetooth"

    anchors { top: true; bottom: true; left: true; right: true }

    color: "transparent"
    WlrLayershell.namespace: "darkrader-bluetooth"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property bool btEnabled: !!(adapter && adapter.enabled)
    readonly property bool scanning: !!(adapter && adapter.discovering)
    property bool showUnnamed: false
    property int selectedIndex: 0
    property string autoConnectAddress: ""
    property bool dragged: false
    property bool dragActive: false
    property real cardX: 0
    property real cardY: 76
    property real dragGrabX: 0
    property real dragGrabY: 0

    Region { id: cardMask; item: btCard }
    Region { id: fullMask; item: btWin.contentItem }
    mask: Region { regions: !btWin.visible ? [] : (btWin.dragged && !btWin.dragActive) ? [cardMask] : [fullMask] }

    function syncDiscovery() {
        if (!adapter) return;
        const wantScan = btWin.visible && adapter.enabled;
        if (adapter.discovering !== wantScan) {
            adapter.discovering = wantScan;
        }
    }

    onVisibleChanged: {
        if (visible) {
            selectedIndex = 0;
            dragged = false;
            dragActive = false;
            keyScope.forceActiveFocus();
        }
        syncDiscovery();
    }

    onDevicesChanged: {
        if (selectedIndex >= devices.length) selectedIndex = Math.max(0, devices.length - 1);
    }

    function nudgeCard(dx, dy) {
        if (!dragged) { cardX = btCard.x; cardY = btCard.y; }
        dragged = true;
        cardX = Math.max(12, Math.min(btWin.width - btCard.width - 12, cardX + dx));
        cardY = Math.max(12, Math.min(btWin.height - btCard.height - 12, cardY + dy));
    }

    function stepSelection(delta) {
        if (devices.length <= 0) return;
        selectedIndex = (selectedIndex + delta + devices.length) % devices.length;
        devList.positionViewAtIndex(selectedIndex, ListView.Contain);
    }

    onBtEnabledChanged: syncDiscovery()
    Component.onDestruction: { if (adapter && adapter.discovering) adapter.discovering = false; }

    function isMacName(dev) {
        const label = (dev.name || dev.deviceName || "").trim();
        if (!label) return true;
        return /^([0-9A-Fa-f]{2}[-:]){5}[0-9A-Fa-f]{2}$/.test(label);
    }

    function deviceGlyph(dev) {
        const icon = (dev.icon || "").toLowerCase();
        if (icon.includes("headphone") || icon.includes("headset") || icon.includes("audio")) return "󰋋";
        if (icon.includes("keyboard")) return "󰌌";
        if (icon.includes("mouse")) return "󰍽";
        if (icon.includes("phone")) return "󰏲";
        if (icon.includes("gaming") || icon.includes("joystick")) return "󰊗";
        return "󰂯";
    }

    function deviceBusy(dev) {
        if (!dev) return false;
        return !!dev.pairing
            || dev.state === BluetoothDeviceState.Connecting
            || dev.state === BluetoothDeviceState.Disconnecting;
    }

    function toggleDevice(dev) {
        if (!dev || deviceBusy(dev)) return;
        if (dev.connected) {
            autoConnectAddress = "";
            dev.disconnect();
        } else if (dev.paired) {
            autoConnectAddress = "";
            dev.trusted = true;
            dev.connect();
        } else {
            autoConnectAddress = dev.address;
            dev.trusted = true;
            dev.pair();
        }
    }

    // Automatically connect audio/HID profile right after pairing succeeds
    Timer {
        interval: 400
        repeat: true
        running: btWin.autoConnectAddress.length > 0 && btWin.btEnabled
        onTriggered: {
            if (!btWin.adapter || !btWin.adapter.devices) {
                btWin.autoConnectAddress = "";
                return;
            }
            const dev = btWin.adapter.devices.values.find(d => d && d.address === btWin.autoConnectAddress);
            if (!dev) {
                btWin.autoConnectAddress = "";
                return;
            }
            if (dev.connected) {
                btWin.autoConnectAddress = "";
                return;
            }
            if (dev.paired && !dev.pairing && dev.state !== BluetoothDeviceState.Connecting) {
                btWin.autoConnectAddress = "";
                dev.trusted = true;
                dev.connect();
            }
        }
    }

    readonly property var devices: {
        if (!adapter || !adapter.devices) return [];
        const all = adapter.devices.values.filter(d => {
            if (!d) return false;
            if (d.connected || d.paired) return true;
            return showUnnamed || !isMacName(d);
        });
        return all.sort((a, b) => {
            const connDiff = Number(b.connected) - Number(a.connected);
            if (connDiff !== 0) return connDiff;
            const pairDiff = Number(b.paired) - Number(a.paired);
            if (pairDiff !== 0) return pairDiff;
            return (a.name || a.deviceName || a.address).localeCompare(b.name || b.deviceName || b.address);
        });
    }

    // Backdrop
    Rectangle {
        anchors.fill: parent
        visible: !btWin.dragged
        color: btWin.theme.backdrop
        MouseArea {
            anchors.fill: parent
            onClicked: btWin.shell.closeOverlays()
        }
    }

    Item {
        id: keyScope
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: btWin.shell.closeOverlays()
        Keys.onReturnPressed: {
            const dev = btWin.devices[btWin.selectedIndex];
            if (dev) btWin.toggleDevice(dev);
        }
        Keys.onEnterPressed: {
            const dev = btWin.devices[btWin.selectedIndex];
            if (dev) btWin.toggleDevice(dev);
        }
        Keys.onPressed: event => {
            const alt = !!(event.modifiers & Qt.AltModifier);
            const shift = !!(event.modifiers & Qt.ShiftModifier);
            if (alt) {
                const moveStep = shift ? 16 : 48;
                if (event.key === Qt.Key_Left || event.key === Qt.Key_H) { btWin.nudgeCard(-moveStep, 0); event.accepted = true; return; }
                if (event.key === Qt.Key_Right || event.key === Qt.Key_L) { btWin.nudgeCard(moveStep, 0); event.accepted = true; return; }
                if (event.key === Qt.Key_Up || event.key === Qt.Key_K) { btWin.nudgeCard(0, -moveStep); event.accepted = true; return; }
                if (event.key === Qt.Key_Down || event.key === Qt.Key_J) { btWin.nudgeCard(0, moveStep); event.accepted = true; return; }
                if (event.key === Qt.Key_0) { btWin.dragged = false; btWin.dragActive = false; event.accepted = true; return; }
            }
            if (event.key === Qt.Key_Down || event.key === Qt.Key_J || event.key === Qt.Key_Tab) { btWin.stepSelection(1); event.accepted = true; }
            else if (event.key === Qt.Key_Up || event.key === Qt.Key_K || event.key === Qt.Key_Backtab) { btWin.stepSelection(-1); event.accepted = true; }
            else if (event.key === Qt.Key_G && !shift && btWin.devices.length > 0) { btWin.selectedIndex = 0; devList.positionViewAtIndex(0, ListView.Contain); event.accepted = true; }
            else if (event.key === Qt.Key_G && shift && btWin.devices.length > 0) { btWin.selectedIndex = btWin.devices.length - 1; devList.positionViewAtIndex(btWin.selectedIndex, ListView.Contain); event.accepted = true; }
            else if (event.key === Qt.Key_Space) {
                const dev = btWin.devices[btWin.selectedIndex];
                if (dev) btWin.toggleDevice(dev);
                event.accepted = true;
            } else if (event.key === Qt.Key_X || event.key === Qt.Key_Delete || event.key === Qt.Key_Backspace) {
                const dev = btWin.devices[btWin.selectedIndex];
                if (dev && dev.paired && !dev.connected) dev.forget();
                event.accepted = true;
            } else if (event.key === Qt.Key_P) {
                if (btWin.adapter) btWin.adapter.enabled = !btWin.adapter.enabled;
                event.accepted = true;
            } else if (event.key === Qt.Key_A) {
                btWin.showUnnamed = !btWin.showUnnamed;
                event.accepted = true;
            }
        }
    }

    GlassCard {
        id: btCard
        theme: btWin.theme
        highlighted: true
        width: Math.min(520, parent.width - 48)
        height: 460
        x: btWin.dragged ? btWin.cardX : Math.round((parent.width - width) / 2)
        y: btWin.dragged ? btWin.cardY : 76

        // Drag anywhere on card edges/background to reposition & pin
        MouseArea {
            anchors.fill: parent
            cursorShape: btWin.dragActive ? Qt.ClosedHandCursor : Qt.ArrowCursor
            onPressed: mouse => {
                const pt = mapToItem(btWin.contentItem, mouse.x, mouse.y);
                if (!btWin.dragged) { btWin.cardX = btCard.x; btWin.cardY = btCard.y; }
                btWin.dragGrabX = pt.x - btCard.x;
                btWin.dragGrabY = pt.y - btCard.y;
                btWin.dragActive = true;
            }
            onPositionChanged: mouse => {
                if (!pressed) return;
                const pt = mapToItem(btWin.contentItem, mouse.x, mouse.y);
                btWin.dragged = true;
                btWin.cardX = Math.max(12, Math.min(btWin.width - btCard.width - 12, pt.x - btWin.dragGrabX));
                btWin.cardY = Math.max(12, Math.min(btWin.height - btCard.height - 12, pt.y - btWin.dragGrabY));
            }
            onReleased: btWin.dragActive = false
            onDoubleClicked: { btWin.dragged = false; btWin.dragActive = false; }
        }

        Column {
            anchors.fill: parent
            anchors.margins: 18
            spacing: 12

            // Draggable Header
            Item {
                width: parent.width
                height: 30

                MouseArea {
                    anchors.fill: parent
                    anchors.rightMargin: 190
                    cursorShape: btWin.dragActive ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                    onPressed: mouse => {
                        const pt = mapToItem(btWin.contentItem, mouse.x, mouse.y);
                        if (!btWin.dragged) { btWin.cardX = btCard.x; btWin.cardY = btCard.y; }
                        btWin.dragGrabX = pt.x - btCard.x;
                        btWin.dragGrabY = pt.y - btCard.y;
                        btWin.dragActive = true;
                    }
                    onPositionChanged: mouse => {
                        if (!pressed) return;
                        const pt = mapToItem(btWin.contentItem, mouse.x, mouse.y);
                        btWin.dragged = true;
                        btWin.cardX = Math.max(12, Math.min(btWin.width - btCard.width - 12, pt.x - btWin.dragGrabX));
                        btWin.cardY = Math.max(12, Math.min(btWin.height - btCard.height - 12, pt.y - btWin.dragGrabY));
                    }
                    onReleased: btWin.dragActive = false
                    onDoubleClicked: { btWin.dragged = false; btWin.dragActive = false; }
                }

                Row {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    Text {
                        text: btWin.btEnabled ? "󰂯" : "󰂲"
                        font.family: btWin.theme.monoFamily
                        font.pixelSize: 16
                        color: btWin.btEnabled ? btWin.theme.accent : btWin.theme.muted
                    }

                    Text {
                        text: "Bluetooth"
                        font.family: btWin.theme.fontFamily
                        font.pixelSize: btWin.theme.titleSize
                        font.weight: Font.DemiBold
                        color: btWin.theme.text
                    }

                    Text {
                        visible: btWin.scanning
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Scanning..."
                        font.family: btWin.theme.fontFamily
                        font.pixelSize: btWin.theme.smallSize
                        color: btWin.theme.accent
                    }
                }

                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    // Toggle unnamed MAC devices
                    Rectangle {
                        width: 56; height: 24; radius: 12
                        color: btWin.showUnnamed ? btWin.theme.purpleFill : btWin.theme.buttonBg
                        Text {
                            anchors.centerIn: parent
                            text: btWin.showUnnamed ? "All" : "Named"
                            font.family: btWin.theme.fontFamily
                            font.pixelSize: 10
                            color: btWin.showUnnamed ? btWin.theme.purple : btWin.theme.secondary
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: btWin.showUnnamed = !btWin.showUnnamed
                        }
                    }

                    // Power toggle
                    Rectangle {
                        width: 52; height: 24; radius: 12
                        color: btWin.btEnabled ? btWin.theme.accentFill : btWin.theme.buttonBg
                        Text {
                            anchors.centerIn: parent
                            text: btWin.btEnabled ? "On" : "Off"
                            font.family: btWin.theme.fontFamily
                            font.pixelSize: 11
                            font.weight: Font.Medium
                            color: btWin.btEnabled ? btWin.theme.accentInk : btWin.theme.muted
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: { if (btWin.adapter) btWin.adapter.enabled = !btWin.adapter.enabled; }
                        }
                    }

                    // Close button
                    Rectangle {
                        width: 24; height: 24; radius: 12
                        color: closeBtMa.containsMouse ? btWin.theme.buttonHover : btWin.theme.buttonBg
                        Text {
                            anchors.centerIn: parent
                            text: "✕"
                            font.family: btWin.theme.monoFamily
                            font.pixelSize: 10
                            color: btWin.theme.text
                        }
                        MouseArea {
                            id: closeBtMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: btWin.shell.closeOverlays()
                        }
                    }
                }
            }

            // Disabled / Empty state
            Text {
                visible: !btWin.btEnabled || btWin.devices.length === 0
                width: parent.width
                height: parent.height - 50
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                text: !btWin.adapter
                    ? "No Bluetooth adapter detected"
                    : !btWin.btEnabled
                        ? "Bluetooth is turned off"
                        : "Searching for nearby devices..."
                font.family: btWin.theme.fontFamily
                font.pixelSize: btWin.theme.fontSize
                color: btWin.theme.muted
            }

            // Devices list
            ListView {
                id: devList
                visible: btWin.btEnabled && btWin.devices.length > 0
                width: parent.width
                height: parent.height - 46
                clip: true
                spacing: 6
                model: btWin.devices

                delegate: Rectangle {
                    required property var modelData
                    required property int index
                    readonly property bool selected: index === btWin.selectedIndex
                    readonly property bool busy: btWin.deviceBusy(modelData)
                    readonly property string label: modelData.name || modelData.deviceName || modelData.address

                    width: devList.width
                    height: 56
                    radius: btWin.theme.itemRadius
                    color: modelData.connected || selected
                        ? btWin.theme.selectedTop
                        : devMa.containsMouse
                            ? btWin.theme.buttonHover
                            : btWin.theme.controlBg
                    border.width: selected ? 2 : 1
                    border.color: selected
                        ? btWin.theme.accent
                        : modelData.connected ? btWin.theme.accentBorder : btWin.theme.rimBorder

                    MouseArea {
                        id: devMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: btWin.selectedIndex = index
                        onClicked: btWin.toggleDevice(modelData)
                    }

                    Row {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        spacing: 12

                        // Device icon
                        Rectangle {
                            width: 34; height: 34; radius: 10
                            anchors.verticalCenter: parent.verticalCenter
                            color: modelData.connected ? btWin.theme.accentFill : btWin.theme.buttonBg

                            Text {
                                anchors.centerIn: parent
                                text: btWin.deviceGlyph(modelData)
                                font.family: btWin.theme.monoFamily
                                font.pixelSize: 16
                                color: modelData.connected ? btWin.theme.accent : btWin.theme.secondary
                            }
                        }

                        // Name & status
                        Column {
                            width: parent.width - (modelData.paired && !modelData.connected ? 196 : 146)
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 2

                            Text {
                                width: parent.width
                                text: label
                                elide: Text.ElideRight
                                font.family: btWin.theme.fontFamily
                                font.pixelSize: btWin.theme.fontSize
                                font.weight: modelData.connected ? Font.DemiBold : Font.Normal
                                color: modelData.connected ? btWin.theme.accentInk : btWin.theme.text
                            }

                            Text {
                                width: parent.width
                                elide: Text.ElideRight
                                font.family: btWin.theme.fontFamily
                                font.pixelSize: btWin.theme.smallSize
                                color: modelData.connected ? btWin.theme.green : btWin.theme.muted
                                text: {
                                    if (busy) return modelData.pairing ? "Pairing..." : (modelData.connected ? "Disconnecting..." : "Connecting...");
                                    if (modelData.connected) {
                                        const bat = modelData.batteryAvailable ? (" · " + Math.round(modelData.battery * 100) + "%") : "";
                                        return "Connected" + bat;
                                    }
                                    return modelData.paired ? "Paired" : modelData.address;
                                }
                            }
                        }

                        // Action buttons
                        Row {
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 6

                            // Connect / Disconnect / Pair button
                            Rectangle {
                                width: 88; height: 28; radius: 12
                                color: modelData.connected
                                    ? btWin.theme.powerFill
                                    : btWin.theme.accentFill

                                Text {
                                    anchors.centerIn: parent
                                    text: busy ? "..." : (modelData.connected ? "Disconnect" : (modelData.paired ? "Connect" : "Pair"))
                                    font.family: btWin.theme.fontFamily
                                    font.pixelSize: 11
                                    font.weight: Font.Medium
                                    color: modelData.connected ? btWin.theme.red : btWin.theme.accentInk
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: btWin.toggleDevice(modelData)
                                }
                            }

                            // Forget paired device button (when disconnected)
                            Rectangle {
                                visible: modelData.paired && !modelData.connected
                                width: 28; height: 28; radius: 12
                                color: forgetMa.containsMouse ? btWin.theme.powerFillHover : btWin.theme.buttonBg

                                Text {
                                    anchors.centerIn: parent
                                    text: "󰆴"
                                    font.family: btWin.theme.monoFamily
                                    font.pixelSize: 13
                                    color: forgetMa.containsMouse ? btWin.theme.red : btWin.theme.muted
                                }

                                MouseArea {
                                    id: forgetMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: modelData.forget()
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
