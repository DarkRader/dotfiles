// DarkRader moonlit cyan-glass theme (aligned with Alacritty, tmux, Zed, and moonlit-azure wallpaper).
import QtQuick

QtObject {
    // Typography (Adwaita Sans for crisp UI text, JetBrainsMono Nerd Font for glyphs/numbers)
    readonly property string fontFamily: "Adwaita Sans"
    readonly property string monoFamily: "JetBrainsMono Nerd Font"
    readonly property int fontSize: 13
    readonly property int smallSize: 11
    readonly property int titleSize: 15
    readonly property int heroSize: 24

    // Soft pill & overview radii
    readonly property int barHeight: 34
    readonly property int barTopMargin: 8
    readonly property int pillRadius: 17
    readonly property int cardRadius: 26
    readonly property int tileRadius: 18
    readonly property int controlRadius: 15
    readonly property int itemRadius: 14

    // Deep obsidian-cyan frosted glass palette (backed by Hyprland native GPU blur)
    readonly property color compactTop: "#e617242c"
    readonly property color compactMid: "#ea131e26"
    readonly property color compactBottom: "#ee0f1820"

    readonly property color glassTop: "#e81a2832"
    readonly property color glassMid: "#ec142029"
    readonly property color glassBottom: "#f00f171f"

    readonly property color tileTop: "#cc1b3c4b"
    readonly property color tileBottom: "#cc142b38"

    readonly property color controlBg: "#880a1117"
    readonly property color buttonBg: "#16d8f7ff"
    readonly property color buttonHover: "#28d8f7ff"
    readonly property color sliderTrack: "#24d8f7ff"
    readonly property color accentFill: "#3028eaff"
    readonly property color accentFillHover: "#4d28eaff"
    readonly property color purpleFill: "#2b9b28ff"
    readonly property color selectedTop: "#cc1c3d4d"
    readonly property color selectedBottom: "#cc152e3b"
    readonly property color powerFill: "#309c384a"
    readonly property color powerFillHover: "#4d9c384a"

    // Overlay dim backdrops
    readonly property color backdrop: "#4a080e14"
    readonly property color backdropStrong: "#5a080e14"

    // Subtle glass rim borders & specular top shine
    readonly property color rimBorder: "#24d8f7ff"
    readonly property color accentBorder: "#6628eaff"
    readonly property color innerHighlight: "#1ad8f7ff"

    // Inks & semantic accents (cyan lead + subtle violet companion)
    readonly property color text: "#f0faff"
    readonly property color secondary: "#b2cad6"
    readonly property color muted: "#748d9b"
    readonly property color dotInactive: "#778ba5b5"
    readonly property color inkOnAccent: "#0b141a"

    readonly property color accent: "#28eaff"
    readonly property color accentInk: "#c8f8ff"
    readonly property color purple: "#b784ff"
    readonly property color green: "#7ee7c0"
    readonly property color red: "#ff7b93"
    readonly property color amber: "#f2cc7e"
    readonly property color blue: "#6ec8ff"
}
