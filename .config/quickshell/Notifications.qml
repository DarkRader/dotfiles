// Frosted-glass Notification Banners + persistent Notification Center drawer (Super+N).
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Notifications

Scope {
    id: root

    required property var shell
    required property var theme

    property bool dnd: false
    property var popups: []
    property var history: []
    property int unread: 0

    readonly property bool centerOpen: shell.activeOverlay === "notifications"

    onCenterOpenChanged: {
        if (centerOpen) {
            unread = 0;
            popups = [];
        }
    }

    NotificationServer {
        id: server
        bodySupported: true
        actionsSupported: false
        onNotification: notification => {
            notification.tracked = true;
            const entry = {
                id: notification.id,
                appName: notification.appName || "Notification",
                summary: notification.summary || "",
                body: notification.body || "",
                time: Qt.formatDateTime(new Date(), "HH:mm"),
                notif: notification,
            };
            root.history = [entry].concat(root.history.slice(0, 39));
            if (!root.centerOpen) {
                root.unread = root.unread + 1;
                if (!root.dnd) {
                    root.popups = [entry].concat(root.popups.slice(0, 3));
                }
            }
        }
    }

    function dismissPopup(id) {
        popups = popups.filter(p => p.id !== id);
    }

    function removeHistory(id) {
        const target = history.find(h => h.id === id);
        if (target && target.notif) {
            try { target.notif.dismiss(); } catch (e) {}
        }
        history = history.filter(h => h.id !== id);
        popups = popups.filter(p => p.id !== id);
    }

    function clearAll() {
        for (const h of history) {
            if (h.notif) {
                try { h.notif.dismiss(); } catch (e) {}
            }
        }
        history = [];
        popups = [];
        unread = 0;
    }

    // 1. Floating top-right notification banners
    PanelWindow {
        visible: root.popups.length > 0 && !root.centerOpen

        anchors { top: true; right: true }
        margins { top: root.theme.barHeight + root.theme.barTopMargin + 14; right: 16 }

        implicitWidth: 372
        implicitHeight: Math.max(1, bannerCol.implicitHeight)
        color: "transparent"
        WlrLayershell.namespace: "darkrader-notifications"
        WlrLayershell.layer: WlrLayer.Overlay

        Column {
            id: bannerCol
            width: parent.width
            spacing: 8

            Repeater {
                model: root.popups

                GlassCard {
                    required property var modelData
                    theme: root.theme
                    warmTile: true
                    width: bannerCol.width
                    height: notifContent.implicitHeight + 24

                    Timer {
                        interval: 5000
                        running: true
                        onTriggered: root.dismissPopup(modelData.id)
                    }

                    Column {
                        id: notifContent
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 14
                        spacing: 3

                        Row {
                            width: parent.width
                            spacing: 8
                            Text {
                                text: modelData.appName
                                font.family: root.theme.fontFamily
                                font.pixelSize: 10
                                font.weight: Font.DemiBold
                                color: root.theme.accent
                            }
                            Text {
                                text: modelData.time
                                font.family: root.theme.monoFamily
                                font.pixelSize: 10
                                color: root.theme.muted
                            }
                        }

                        Text {
                            width: parent.width
                            text: modelData.summary
                            visible: text.length > 0
                            wrapMode: Text.WordWrap
                            font.family: root.theme.fontFamily
                            font.pixelSize: root.theme.fontSize
                            font.weight: Font.DemiBold
                            color: root.theme.text
                        }

                        Text {
                            width: parent.width
                            text: modelData.body
                            visible: text.length > 0
                            wrapMode: Text.WordWrap
                            maximumLineCount: 3
                            elide: Text.ElideRight
                            font.family: root.theme.fontFamily
                            font.pixelSize: root.theme.smallSize
                            color: root.theme.secondary
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.dismissPopup(modelData.id)
                    }
                }
            }
        }
    }

    // 2. Notification Center Drawer (Super+N)
    PanelWindow {
        visible: root.centerOpen

        anchors { top: true; bottom: true; left: true; right: true }
        color: "transparent"
        WlrLayershell.namespace: "darkrader-notifications"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        onVisibleChanged: {
            if (visible) centerScope.forceActiveFocus();
        }

        Rectangle {
            anchors.fill: parent
            color: root.theme.backdrop
            MouseArea {
                anchors.fill: parent
                onClicked: root.shell.closeOverlays()
            }
        }

        Item {
            id: centerScope
            anchors.fill: parent
            focus: true
            Keys.onEscapePressed: root.shell.closeOverlays()
        }

        GlassCard {
            theme: root.theme
            highlighted: true
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            anchors.topMargin: 76
            width: Math.min(540, parent.width - 48)
            height: 480

            MouseArea { anchors.fill: parent }

            Column {
                anchors.fill: parent
                anchors.margins: 20
                spacing: 12

                Row {
                    width: parent.width
                    spacing: 10

                    Text {
                        text: "󰂚  Notifications"
                        font.family: root.theme.fontFamily
                        font.pixelSize: root.theme.titleSize
                        font.weight: Font.DemiBold
                        color: root.theme.text
                    }

                    Item { width: parent.width - 270; height: 1 }

                    // DND toggle
                    Rectangle {
                        width: 64; height: 26; radius: 13
                        color: root.dnd ? root.theme.purpleFill : root.theme.buttonBg
                        Text {
                            anchors.centerIn: parent
                            text: root.dnd ? "DND On" : "DND"
                            font.family: root.theme.fontFamily
                            font.pixelSize: 11
                            color: root.dnd ? root.theme.purple : root.theme.secondary
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.dnd = !root.dnd
                        }
                    }

                    // Clear all
                    Rectangle {
                        width: 64; height: 26; radius: 13
                        color: root.theme.powerFill
                        Text {
                            anchors.centerIn: parent
                            text: "Clear"
                            font.family: root.theme.fontFamily
                            font.pixelSize: 11
                            color: root.theme.red
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.clearAll()
                        }
                    }
                }

                // Empty state
                Text {
                    visible: root.history.length === 0
                    width: parent.width
                    height: parent.height - 60
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    text: "No notifications yet"
                    font.family: root.theme.fontFamily
                    font.pixelSize: root.theme.fontSize
                    color: root.theme.muted
                }

                ListView {
                    visible: root.history.length > 0
                    width: parent.width
                    height: parent.height - 46
                    clip: true
                    spacing: 8
                    model: root.history

                    delegate: Rectangle {
                        required property var modelData
                        width: parent.width
                        height: histCol.implicitHeight + 22
                        radius: root.theme.itemRadius
                        color: root.theme.controlBg
                        border.width: 1
                        border.color: root.theme.rimBorder

                        Column {
                            id: histCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 12
                            spacing: 2

                            Row {
                                width: parent.width
                                spacing: 8
                                Text {
                                    text: modelData.appName
                                    font.family: root.theme.fontFamily
                                    font.pixelSize: 10
                                    font.weight: Font.DemiBold
                                    color: root.theme.accent
                                }
                                Text {
                                    text: modelData.time
                                    font.family: root.theme.monoFamily
                                    font.pixelSize: 10
                                    color: root.theme.muted
                                }
                            }

                            Text {
                                width: parent.width
                                text: modelData.summary
                                visible: text.length > 0
                                wrapMode: Text.WordWrap
                                font.family: root.theme.fontFamily
                                font.pixelSize: root.theme.fontSize
                                font.weight: Font.DemiBold
                                color: root.theme.text
                            }

                            Text {
                                width: parent.width
                                text: modelData.body
                                visible: text.length > 0
                                wrapMode: Text.WordWrap
                                maximumLineCount: 4
                                elide: Text.ElideRight
                                font.family: root.theme.fontFamily
                                font.pixelSize: root.theme.smallSize
                                color: root.theme.secondary
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.removeHistory(modelData.id)
                        }
                    }
                }
            }
        }
    }
}
