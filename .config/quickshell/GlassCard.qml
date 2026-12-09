// Reusable ExposedCat-style warm glass card with gradient and subtle top rim highlight.
import QtQuick

Rectangle {
    id: card

    required property var theme
    property bool compact: false
    property bool warmTile: false
    property bool highlighted: false

    radius: compact ? theme.pillRadius : (warmTile ? theme.tileRadius : theme.cardRadius)
    border.width: 1
    border.color: highlighted ? theme.accentBorder : theme.rimBorder
    clip: true

    gradient: Gradient {
        GradientStop {
            position: 0.0
            color: card.warmTile
                ? card.theme.tileTop
                : card.compact
                    ? card.theme.compactTop
                    : card.theme.glassTop
        }
        GradientStop {
            position: 0.65
            color: card.warmTile
                ? card.theme.tileBottom
                : card.compact
                    ? card.theme.compactMid
                    : card.theme.glassMid
        }
        GradientStop {
            position: 1.0
            color: card.warmTile
                ? card.theme.tileBottom
                : card.compact
                    ? card.theme.compactBottom
                    : card.theme.glassBottom
        }
    }

    // Soft glass inner rim specular shine along top edge
    Rectangle {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.topMargin: 1
        anchors.leftMargin: card.radius * 0.6
        anchors.rightMargin: card.radius * 0.6
        height: 1
        color: card.theme.innerHighlight
    }
}
