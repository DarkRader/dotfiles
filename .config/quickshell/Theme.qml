// ExposedCat-inspired warm frosted-glass theme (PillTheme.qml palette & proportions).
import QtQuick

QtObject {
    // Typography (Adwaita Sans for crisp UI text, JetBrainsMono Nerd Font for glyphs/numbers)
    readonly property string fontFamily: "Adwaita Sans"
    readonly property string monoFamily: "JetBrainsMono Nerd Font"
    readonly property int fontSize: 13
    readonly property int smallSize: 11
    readonly property int titleSize: 15
    readonly property int heroSize: 24

    // Soft ExposedCat pill & overview radii
    readonly property int barHeight: 34
    readonly property int barTopMargin: 8
    readonly property int pillRadius: 17
    readonly property int cardRadius: 26
    readonly property int tileRadius: 18
    readonly property int controlRadius: 15
    readonly property int itemRadius: 14

    // Warm espresso-amber glass palette (translucent surfaces backed by Hyprland blur)
    readonly property color compactTop: "#e63b302a"
    readonly property color compactMid: "#ea332923"
    readonly property color compactBottom: "#ee2e2520"

    readonly property color glassTop: "#e83f312a"
    readonly property color glassMid: "#ec322722"
    readonly property color glassBottom: "#f0241d19"

    readonly property color tileTop: "#cc563d32"
    readonly property color tileBottom: "#cc3e2c24"

    readonly property color controlBg: "#88201815"
    readonly property color buttonBg: "#16fff2e4"
    readonly property color buttonHover: "#28fff2e4"
    readonly property color selectedTop: "#d9604439"
    readonly property color selectedBottom: "#d9463027"
    readonly property color powerFill: "#338c4433"

    // Subtle glass rim borders & highlights
    readonly property color rimBorder: "#24fff1e4"
    readonly property color accentBorder: "#55edac8d"
    readonly property color innerHighlight: "#14fff8ef"

    // Warm inks & semantic accents
    readonly property color text: "#fff7f1"
    readonly property color secondary: "#d5c3b8"
    readonly property color muted: "#9e8c81"
    readonly property color dotInactive: "#8cc9b3a6"

    readonly property color accent: "#edac8d"
    readonly property color accentInk: "#ffe0cf"
    readonly property color green: "#b8c79b"
    readonly property color red: "#ed9c87"
    readonly property color amber: "#e4c393"
    readonly property color blue: "#9dcaf2"
}
