// Frosted-glass Notification Banners + persistent Notification Center drawer (Super+N).
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Notifications
import "../components"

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
        screen: root.shell.primaryScreen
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
        id: notifWin
        screen: root.shell.activeScreen
        visible: root.centerOpen

        anchors { top: true; bottom: true; left: true; right: true }
        color: "transparent"
        WlrLayershell.namespace: "darkrader-notifications"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        property int selectedIndex: 0
        property bool dragged: false
        property bool dragActive: false
        property real cardX: 0
        property real cardY: 76
        property real dragGrabX: 0
        property real dragGrabY: 0

        Region { id: notifCardMask; item: notifCard }
        Region { id: notifFullMask; item: notifWin.contentItem }
        mask: Region { regions: !notifWin.visible ? [] : (notifWin.dragged && !notifWin.dragActive) ? [notifCardMask] : [notifFullMask] }

        onVisibleChanged: {
            if (visible) {
                selectedIndex = 0;
                dragged = false;
                dragActive = false;
                centerScope.forceActiveFocus();
            }
        }

        function nudgeCard(dx, dy) {
            if (!dragged) { cardX = notifCard.x; cardY = notifCard.y; }
            dragged = true;
            cardX = Math.max(12, Math.min(notifWin.width - notifCard.width - 12, cardX + dx));
            cardY = Math.max(12, Math.min(notifWin.height - notifCard.height - 12, cardY + dy));
        }

        function stepSelection(delta) {
            const n = root.history.length;
            if (n <= 0) return;
            selectedIndex = (selectedIndex + delta + n) % n;
            histList.positionViewAtIndex(selectedIndex, ListView.Contain);
        }

        function dismissSelected() {
            const item = root.history[selectedIndex];
            if (!item) return;
            root.removeHistory(item.id);
            if (selectedIndex >= root.history.length) selectedIndex = Math.max(0, root.history.length - 1);
        }

        Rectangle {
            anchors.fill: parent
            visible: !notifWin.dragged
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
            Keys.onReturnPressed: notifWin.dismissSelected()
            Keys.onEnterPressed: notifWin.dismissSelected()
            Keys.onPressed: event => {
                const alt = !!(event.modifiers & Qt.AltModifier);
                const shift = !!(event.modifiers & Qt.ShiftModifier);
                if (alt) {
                    const moveStep = shift ? 16 : 48;
                    if (event.key === Qt.Key_Left || event.key === Qt.Key_H) { notifWin.nudgeCard(-moveStep, 0); event.accepted = true; return; }
                    if (event.key === Qt.Key_Right || event.key === Qt.Key_L) { notifWin.nudgeCard(moveStep, 0); event.accepted = true; return; }
                    if (event.key === Qt.Key_Up || event.key === Qt.Key_K) { notifWin.nudgeCard(0, -moveStep); event.accepted = true; return; }
                    if (event.key === Qt.Key_Down || event.key === Qt.Key_J) { notifWin.nudgeCard(0, moveStep); event.accepted = true; return; }
                    if (event.key === Qt.Key_0) { notifWin.dragged = false; notifWin.dragActive = false; event.accepted = true; return; }
                }
                if (event.key === Qt.Key_Down || event.key === Qt.Key_J || event.key === Qt.Key_Tab) { notifWin.stepSelection(1); event.accepted = true; }
                else if (event.key === Qt.Key_Up || event.key === Qt.Key_K || event.key === Qt.Key_Backtab) { notifWin.stepSelection(-1); event.accepted = true; }
                else if (event.key === Qt.Key_G && !shift && root.history.length > 0) { notifWin.selectedIndex = 0; histList.positionViewAtIndex(0, ListView.Contain); event.accepted = true; }
                else if (event.key === Qt.Key_G && shift && root.history.length > 0) { notifWin.selectedIndex = root.history.length - 1; histList.positionViewAtIndex(notifWin.selectedIndex, ListView.Contain); event.accepted = true; }
                else if (event.key === Qt.Key_X || event.key === Qt.Key_Delete || event.key === Qt.Key_Backspace) { notifWin.dismissSelected(); event.accepted = true; }
                else if (event.key === Qt.Key_D) { root.dnd = !root.dnd; event.accepted = true; }
                else if (event.key === Qt.Key_C) { root.clearAll(); notifWin.selectedIndex = 0; event.accepted = true; }
            }
        }

        GlassCard {
            id: notifCard
            theme: root.theme
            highlighted: true
            width: Math.min(540, parent.width - 48)
            height: 480
            x: notifWin.dragged ? notifWin.cardX : Math.round((parent.width - width) / 2)
            y: notifWin.dragged ? notifWin.cardY : 76

            MouseArea {
                anchors.fill: parent
                cursorShape: notifWin.dragActive ? Qt.ClosedHandCursor : Qt.ArrowCursor
                onPressed: mouse => {
                    const pt = mapToItem(notifWin.contentItem, mouse.x, mouse.y);
                    if (!notifWin.dragged) { notifWin.cardX = notifCard.x; notifWin.cardY = notifCard.y; }
                    notifWin.dragGrabX = pt.x - notifCard.x;
                    notifWin.dragGrabY = pt.y - notifCard.y;
                    notifWin.dragActive = true;
                }
                onPositionChanged: mouse => {
                    if (!pressed) return;
                    const pt = mapToItem(notifWin.contentItem, mouse.x, mouse.y);
                    notifWin.dragged = true;
                    notifWin.cardX = Math.max(12, Math.min(notifWin.width - notifCard.width - 12, pt.x - notifWin.dragGrabX));
                    notifWin.cardY = Math.max(12, Math.min(notifWin.height - notifCard.height - 12, pt.y - notifWin.dragGrabY));
                }
                onReleased: notifWin.dragActive = false
                onDoubleClicked: { notifWin.dragged = false; notifWin.dragActive = false; }
            }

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
                    id: histList
                    visible: root.history.length > 0
                    width: parent.width
                    height: parent.height - 46
                    clip: true
                    spacing: 8
                    model: root.history

                    delegate: Rectangle {
                        required property var modelData
                        required property int index
                        readonly property bool selected: index === notifWin.selectedIndex
                        width: histList.width
                        height: histCol.implicitHeight + 22
                        radius: root.theme.itemRadius
                        color: selected ? root.theme.selectedTop : root.theme.controlBg
                        border.width: selected ? 2 : 1
                        border.color: selected ? root.theme.accent : root.theme.rimBorder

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
