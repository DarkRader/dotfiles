// Raycast/Vicinae-style Speedtest overlay integrated into Quickshell.
// Streams real-time Ping, Download Mbps, Upload Mbps, ISP, and Server via ookla-speedtest JSONL.
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

PanelWindow {
    id: speedWin

    required property var shell
    required property var theme

    screen: shell.activeScreen
    visible: shell.activeOverlay === "speedtest"

    anchors { top: true; bottom: true; left: true; right: true }

    color: "transparent"
    WlrLayershell.namespace: "darkrader-speedtest"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    property string phase: "idle"   // "idle", "starting", "ping", "download", "upload", "done", "error"
    property real progress: 0       // 0.0 .. 1.0 overall progress
    property string pingMs: "—"
    property string jitterMs: ""
    property string downMbps: "—"
    property string upMbps: "—"
    property string ispName: ""
    property string serverName: ""
    property string errorText: ""

    property bool dragged: false
    property bool dragActive: false
    property real cardX: 0
    property real cardY: 76
    property real dragGrabX: 0
    property real dragGrabY: 0

    readonly property bool running: testProc.running

    Region { id: cardMask; item: speedCard }
    Region { id: fullMask; item: speedWin.contentItem }
    mask: Region { regions: !speedWin.visible ? [] : (speedWin.dragged && !speedWin.dragActive) ? [cardMask] : [fullMask] }

    function formatMbps(bytesPerSec) {
        const val = (Number(bytesPerSec) * 8) / 1000000;
        if (!Number.isFinite(val)) return "—";
        return val >= 100 ? val.toFixed(0) : val.toFixed(1);
    }

    function startTest() {
        if (testProc.running) testProc.running = false;
        phase = "starting";
        progress = 0.05;
        pingMs = "—";
        jitterMs = "";
        downMbps = "—";
        upMbps = "—";
        ispName = "";
        serverName = "";
        errorText = "";
        testProc.running = true;
    }

    function stopTest() {
        if (testProc.running) testProc.running = false;
        if (phase !== "done") phase = "idle";
    }

    function copySummary() {
        const summary = "Ping: " + pingMs + " ms | Down: " + downMbps + " Mbps | Up: " + upMbps + " Mbps"
            + (serverName ? (" (" + serverName + ")") : "");
        shell.copyText(summary);
    }

    function handleLine(line) {
        const trimmed = (line || "").trim();
        if (!trimmed || !trimmed.startsWith("{")) return;
        try {
            const msg = JSON.parse(trimmed);
            if (msg.type === "testStart") {
                phase = "ping";
                progress = 0.1;
                ispName = msg.isp || "";
                if (msg.server) {
                    const loc = [msg.server.name, msg.server.location].filter(Boolean).join(" · ");
                    serverName = loc;
                }
            } else if (msg.type === "ping" && msg.ping) {
                phase = "ping";
                if (Number.isFinite(msg.ping.latency)) pingMs = msg.ping.latency.toFixed(1);
                if (Number.isFinite(msg.ping.jitter)) jitterMs = msg.ping.jitter.toFixed(1);
                progress = 0.1 + 0.15 * (msg.ping.progress || 0);
            } else if (msg.type === "download" && msg.download) {
                phase = "download";
                downMbps = formatMbps(msg.download.bandwidth);
                progress = 0.25 + 0.375 * (msg.download.progress || 0);
            } else if (msg.type === "upload" && msg.upload) {
                phase = "upload";
                upMbps = formatMbps(msg.upload.bandwidth);
                progress = 0.625 + 0.35 * (msg.upload.progress || 0);
            } else if (msg.type === "result") {
                phase = "done";
                progress = 1.0;
                if (msg.ping && Number.isFinite(msg.ping.latency)) pingMs = msg.ping.latency.toFixed(1);
                if (msg.ping && Number.isFinite(msg.ping.jitter)) jitterMs = msg.ping.jitter.toFixed(1);
                if (msg.download) downMbps = formatMbps(msg.download.bandwidth);
                if (msg.upload) upMbps = formatMbps(msg.upload.bandwidth);
                if (msg.isp) ispName = msg.isp;
                if (msg.server) {
                    serverName = [msg.server.name, msg.server.location].filter(Boolean).join(" · ");
                }
            } else if (msg.type === "log" && msg.level === "error") {
                errorText = msg.message || "Speedtest failed";
            }
        } catch (e) {}
    }

    onVisibleChanged: {
        if (visible) {
            dragged = false;
            dragActive = false;
            keyScope.forceActiveFocus();
            if (phase === "idle" || phase === "error") startTest();
        }
    }

    Process {
        id: testProc
        command: [
            (Quickshell.env("HOME") || "") + "/.nix-profile/bin/speedtest",
            "--accept-license", "--accept-gdpr",
            "--format=jsonl", "--progress=yes"
        ]
        stdout: SplitParser {
            onRead: line => speedWin.handleLine(line)
        }
        stderr: StdioCollector {
            onStreamFinished: {
                if (text.trim() && speedWin.phase !== "done") {
                    speedWin.errorText = text.trim().split("\n")[0];
                }
            }
        }
        onExited: (code, status) => {
            if (code !== 0 && speedWin.phase !== "done" && speedWin.phase !== "idle") {
                speedWin.phase = "error";
                if (!speedWin.errorText) speedWin.errorText = "Speedtest exited with code " + code;
            }
        }
    }

    Rectangle {
        anchors.fill: parent
        visible: !speedWin.dragged
        color: speedWin.theme.backdrop
        MouseArea {
            anchors.fill: parent
            onClicked: speedWin.shell.closeOverlays()
        }
    }

    function nudgeCard(dx, dy) {
        if (!dragged) { cardX = speedCard.x; cardY = speedCard.y; }
        dragged = true;
        cardX = Math.max(12, Math.min(speedWin.width - speedCard.width - 12, cardX + dx));
        cardY = Math.max(12, Math.min(speedWin.height - speedCard.height - 12, cardY + dy));
    }

    Item {
        id: keyScope
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: speedWin.shell.closeOverlays()
        Keys.onReturnPressed: speedWin.running ? speedWin.stopTest() : speedWin.startTest()
        Keys.onEnterPressed: speedWin.running ? speedWin.stopTest() : speedWin.startTest()
        Keys.onPressed: event => {
            const alt = !!(event.modifiers & Qt.AltModifier);
            const shift = !!(event.modifiers & Qt.ShiftModifier);
            if (alt) {
                const moveStep = shift ? 16 : 48;
                if (event.key === Qt.Key_Left || event.key === Qt.Key_H) { speedWin.nudgeCard(-moveStep, 0); event.accepted = true; return; }
                if (event.key === Qt.Key_Right || event.key === Qt.Key_L) { speedWin.nudgeCard(moveStep, 0); event.accepted = true; return; }
                if (event.key === Qt.Key_Up || event.key === Qt.Key_K) { speedWin.nudgeCard(0, -moveStep); event.accepted = true; return; }
                if (event.key === Qt.Key_Down || event.key === Qt.Key_J) { speedWin.nudgeCard(0, moveStep); event.accepted = true; return; }
                if (event.key === Qt.Key_0) { speedWin.dragged = false; speedWin.dragActive = false; event.accepted = true; return; }
            }
            if (event.key === Qt.Key_R && !speedWin.running) {
                speedWin.startTest();
                event.accepted = true;
            } else if (event.key === Qt.Key_Space) {
                if (speedWin.running) speedWin.stopTest();
                else speedWin.startTest();
                event.accepted = true;
            } else if ((event.key === Qt.Key_Y || event.key === Qt.Key_C) && speedWin.phase === "done") {
                speedWin.copySummary();
                event.accepted = true;
            }
        }
    }

    GlassCard {
        id: speedCard
        theme: speedWin.theme
        highlighted: true
        width: 520
        height: speedCol.implicitHeight + 36
        x: speedWin.dragged ? speedWin.cardX : Math.round((parent.width - width) / 2)
        y: speedWin.dragged ? speedWin.cardY : 76

        // Drag anywhere on card edges/background to reposition & pin
        MouseArea {
            anchors.fill: parent
            cursorShape: speedWin.dragActive ? Qt.ClosedHandCursor : Qt.ArrowCursor
            onPressed: mouse => {
                const pt = mapToItem(speedWin.contentItem, mouse.x, mouse.y);
                if (!speedWin.dragged) { speedWin.cardX = speedCard.x; speedWin.cardY = speedCard.y; }
                speedWin.dragGrabX = pt.x - speedCard.x;
                speedWin.dragGrabY = pt.y - speedCard.y;
                speedWin.dragActive = true;
            }
            onPositionChanged: mouse => {
                if (!pressed) return;
                const pt = mapToItem(speedWin.contentItem, mouse.x, mouse.y);
                speedWin.dragged = true;
                speedWin.cardX = Math.max(12, Math.min(speedWin.width - speedCard.width - 12, pt.x - speedWin.dragGrabX));
                speedWin.cardY = Math.max(12, Math.min(speedWin.height - speedCard.height - 12, pt.y - speedWin.dragGrabY));
            }
            onReleased: speedWin.dragActive = false
            onDoubleClicked: { speedWin.dragged = false; speedWin.dragActive = false; }
        }

        Column {
            id: speedCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 18
            spacing: 14

            // Draggable Header
            Item {
                width: parent.width
                height: 28

                Row {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    Text {
                        text: "󰓅"
                        font.family: speedWin.theme.monoFamily
                        font.pixelSize: 17
                        color: speedWin.theme.accent
                    }

                    Text {
                        text: "Speedtest"
                        font.family: speedWin.theme.fontFamily
                        font.pixelSize: speedWin.theme.titleSize
                        font.weight: Font.DemiBold
                        color: speedWin.theme.text
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        font.family: speedWin.theme.fontFamily
                        font.pixelSize: speedWin.theme.smallSize
                        color: speedWin.phase === "error" ? speedWin.theme.red : speedWin.theme.accent
                        text: {
                            if (speedWin.phase === "starting") return "· Finding server...";
                            if (speedWin.phase === "ping") return "· Measuring ping...";
                            if (speedWin.phase === "download") return "· Testing download...";
                            if (speedWin.phase === "upload") return "· Testing upload...";
                            if (speedWin.phase === "done") return "· Complete";
                            if (speedWin.phase === "error") return "· Error";
                            return "";
                        }
                    }
                }

                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    // Copy results button
                    Rectangle {
                        visible: speedWin.phase === "done"
                        width: 56; height: 24; radius: 12
                        color: copySpMa.containsMouse ? speedWin.theme.buttonHover : speedWin.theme.buttonBg
                        Text {
                            anchors.centerIn: parent
                            text: "Copy"
                            font.family: speedWin.theme.fontFamily
                            font.pixelSize: 11
                            color: speedWin.theme.text
                        }
                        MouseArea {
                            id: copySpMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: speedWin.copySummary()
                        }
                    }

                    // Run Again / Stop button
                    Rectangle {
                        width: 78; height: 24; radius: 12
                        color: speedWin.running
                            ? (runMa.containsMouse ? speedWin.theme.powerFillHover : speedWin.theme.powerFill)
                            : (runMa.containsMouse ? speedWin.theme.accentFillHover : speedWin.theme.accentFill)
                        Text {
                            anchors.centerIn: parent
                            text: speedWin.running ? "Stop" : "Run Again"
                            font.family: speedWin.theme.fontFamily
                            font.pixelSize: 11
                            font.weight: Font.Medium
                            color: speedWin.running ? speedWin.theme.red : speedWin.theme.accentInk
                        }
                        MouseArea {
                            id: runMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: speedWin.running ? speedWin.stopTest() : speedWin.startTest()
                        }
                    }

                    // Close button
                    Rectangle {
                        width: 24; height: 24; radius: 12
                        color: closeSpMa.containsMouse ? speedWin.theme.buttonHover : speedWin.theme.buttonBg
                        Text {
                            anchors.centerIn: parent
                            text: "✕"
                            font.family: speedWin.theme.monoFamily
                            font.pixelSize: 10
                            color: speedWin.theme.text
                        }
                        MouseArea {
                            id: closeSpMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: speedWin.shell.closeOverlays()
                        }
                    }
                }
            }

            // Live Progress Bar
            Rectangle {
                width: parent.width
                height: 5
                radius: 2.5
                color: speedWin.theme.sliderTrack

                Rectangle {
                    height: parent.height
                    width: parent.width * Math.max(0, Math.min(1, speedWin.progress))
                    radius: 2.5
                    color: speedWin.phase === "error"
                        ? speedWin.theme.red
                        : speedWin.phase === "upload"
                            ? speedWin.theme.purple
                            : speedWin.theme.accent

                    Behavior on width {
                        NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                    }
                }
            }

            // 3 Metric Cards: Ping · Download · Upload
            Row {
                width: parent.width
                spacing: 12

                // Ping
                Rectangle {
                    width: (parent.width - 24) / 3
                    height: 98
                    radius: speedWin.theme.tileRadius
                    color: speedWin.phase === "ping" ? speedWin.theme.selectedTop : speedWin.theme.controlBg
                    border.width: 1
                    border.color: speedWin.phase === "ping" ? speedWin.theme.accentBorder : speedWin.theme.rimBorder

                    Column {
                        anchors.centerIn: parent
                        spacing: 4

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: "󰅐  PING"
                            font.family: speedWin.theme.monoFamily
                            font.pixelSize: 10
                            color: speedWin.theme.muted
                        }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: speedWin.pingMs
                            font.family: speedWin.theme.monoFamily
                            font.pixelSize: 24
                            font.bold: true
                            color: speedWin.theme.text
                        }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: speedWin.jitterMs ? ("ms · ±" + speedWin.jitterMs) : "ms"
                            font.family: speedWin.theme.monoFamily
                            font.pixelSize: 10
                            color: speedWin.theme.secondary
                        }
                    }
                }

                // Download
                Rectangle {
                    width: (parent.width - 24) / 3
                    height: 98
                    radius: speedWin.theme.tileRadius
                    color: speedWin.phase === "download" ? speedWin.theme.selectedTop : speedWin.theme.controlBg
                    border.width: 1
                    border.color: speedWin.phase === "download" ? speedWin.theme.accentBorder : speedWin.theme.rimBorder

                    Column {
                        anchors.centerIn: parent
                        spacing: 4

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: "󰇚  DOWN"
                            font.family: speedWin.theme.monoFamily
                            font.pixelSize: 10
                            color: speedWin.theme.accent
                        }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: speedWin.downMbps
                            font.family: speedWin.theme.monoFamily
                            font.pixelSize: 24
                            font.bold: true
                            color: speedWin.theme.accentInk
                        }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: "Mbps"
                            font.family: speedWin.theme.monoFamily
                            font.pixelSize: 10
                            color: speedWin.theme.secondary
                        }
                    }
                }

                // Upload
                Rectangle {
                    width: (parent.width - 24) / 3
                    height: 98
                    radius: speedWin.theme.tileRadius
                    color: speedWin.phase === "upload" ? speedWin.theme.selectedTop : speedWin.theme.controlBg
                    border.width: 1
                    border.color: speedWin.phase === "upload" ? speedWin.theme.purple : speedWin.theme.rimBorder

                    Column {
                        anchors.centerIn: parent
                        spacing: 4

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: "󰕒  UP"
                            font.family: speedWin.theme.monoFamily
                            font.pixelSize: 10
                            color: speedWin.theme.purple
                        }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: speedWin.upMbps
                            font.family: speedWin.theme.monoFamily
                            font.pixelSize: 24
                            font.bold: true
                            color: speedWin.theme.text
                        }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: "Mbps"
                            font.family: speedWin.theme.monoFamily
                            font.pixelSize: 10
                            color: speedWin.theme.secondary
                        }
                    }
                }
            }

            // Server & ISP / Error footer
            Text {
                width: parent.width
                visible: speedWin.errorText.length > 0 || speedWin.ispName.length > 0 || speedWin.serverName.length > 0
                elide: Text.ElideRight
                font.family: speedWin.theme.fontFamily
                font.pixelSize: speedWin.theme.smallSize
                color: speedWin.errorText.length > 0 ? speedWin.theme.red : speedWin.theme.muted
                text: speedWin.errorText.length > 0
                    ? speedWin.errorText
                    : [speedWin.ispName, speedWin.serverName].filter(Boolean).join("  ·  ")
            }
        }
    }
}
