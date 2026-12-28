// Reusable draggable, keyboard-nudgeable frosted-glass overlay window base.
// Handles PanelWindow setup, click-through mask when pinned/dragged,
// backdrop dim-and-dismiss, mouse drag-to-pin, and Alt+Arrows/HJKL/0 repositioning.
import QtQuick
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: win

    required property var shell
    required property var theme
    required property string overlayName
    property string layerNamespace: "darkrader-" + overlayName

    property real cardWidth: Math.min(580, width - 48)
    property real cardHeight: 480
    property real defaultY: 76
    property bool centerVertically: false
    property bool draggable: true
    property bool highlighted: true
    property color backdropColor: theme.backdrop

    property bool dragged: false
    property bool dragActive: false
    property real cardX: 0
    property real cardY: defaultY
    property real dragGrabX: 0
    property real dragGrabY: 0

    readonly property alias card: glassCard
    default property alias cardContent: cardBody.data

    screen: shell.activeScreen
    visible: shell.activeOverlay === overlayName

    anchors { top: true; bottom: true; left: true; right: true }

    color: "transparent"
    WlrLayershell.namespace: layerNamespace
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    Region { id: cardMask; item: glassCard }
    Region { id: fullMask; item: win.contentItem }
    mask: Region {
        regions: !win.visible
            ? []
            : (win.draggable && win.dragged && !win.dragActive) ? [cardMask] : [fullMask]
    }

    function resetPosition() {
        dragged = false;
        dragActive = false;
    }

    function nudgeCard(dx, dy) {
        if (!draggable) return;
        if (!dragged) { cardX = glassCard.x; cardY = glassCard.y; }
        dragged = true;
        cardX = Math.max(12, Math.min(win.width - glassCard.width - 12, cardX + dx));
        cardY = Math.max(12, Math.min(win.height - glassCard.height - 12, cardY + dy));
    }

    // Shared Alt+Arrows / Alt+HJKL / Alt+0 card repositioning helper. Returns true if consumed.
    function handleNudgeKey(event) {
        if (!draggable) return false;
        const alt = !!(event.modifiers & Qt.AltModifier);
        if (!alt) return false;
        const shift = !!(event.modifiers & Qt.ShiftModifier);
        const moveStep = shift ? 16 : 48;
        if (event.key === Qt.Key_Left || event.key === Qt.Key_H) { nudgeCard(-moveStep, 0); event.accepted = true; return true; }
        if (event.key === Qt.Key_Right || event.key === Qt.Key_L) { nudgeCard(moveStep, 0); event.accepted = true; return true; }
        if (event.key === Qt.Key_Up || event.key === Qt.Key_K) { nudgeCard(0, -moveStep); event.accepted = true; return true; }
        if (event.key === Qt.Key_Down || event.key === Qt.Key_J) { nudgeCard(0, moveStep); event.accepted = true; return true; }
        if (event.key === Qt.Key_0) { resetPosition(); event.accepted = true; return true; }
        return false;
    }

    onVisibleChanged: {
        if (visible) {
            resetPosition();
        }
    }

    // Soft dim backdrop (hidden once dragged & pinned so clicks pass through outside card)
    Rectangle {
        anchors.fill: parent
        visible: !win.draggable || !win.dragged
        color: win.backdropColor
        MouseArea {
            anchors.fill: parent
            onClicked: win.shell.closeOverlays()
        }
    }

    GlassCard {
        id: glassCard
        theme: win.theme
        highlighted: win.highlighted
        width: win.cardWidth
        height: win.cardHeight
        x: (win.draggable && win.dragged) ? win.cardX : Math.round((parent.width - width) / 2)
        y: (win.draggable && win.dragged)
            ? win.cardY
            : (win.centerVertically ? Math.round((parent.height - height) / 2) : win.defaultY)

        MouseArea {
            anchors.fill: parent
            enabled: win.draggable
            cursorShape: win.dragActive ? Qt.ClosedHandCursor : Qt.ArrowCursor
            onPressed: mouse => {
                const pt = mapToItem(win.contentItem, mouse.x, mouse.y);
                if (!win.dragged) { win.cardX = glassCard.x; win.cardY = glassCard.y; }
                win.dragGrabX = pt.x - glassCard.x;
                win.dragGrabY = pt.y - glassCard.y;
                win.dragActive = true;
            }
            onPositionChanged: mouse => {
                if (!pressed) return;
                const pt = mapToItem(win.contentItem, mouse.x, mouse.y);
                win.dragged = true;
                win.cardX = Math.max(12, Math.min(win.width - glassCard.width - 12, pt.x - win.dragGrabX));
                win.cardY = Math.max(12, Math.min(win.height - glassCard.height - 12, pt.y - win.dragGrabY));
            }
            onReleased: win.dragActive = false
            onDoubleClicked: win.resetPosition()
        }

        Item {
            id: cardBody
            anchors.fill: parent
        }
    }
}
