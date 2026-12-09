// Live system state: CPU, RAM, Media (MPRIS), Network (nmcli), Bluetooth (Quickshell.Bluetooth),
// Audio (PipeWire), and Battery (UPower) — zero custom daemon needed.
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower
import Quickshell.Services.Mpris

Scope {
    id: root

    // --- Audio (PipeWire) ---
    PwObjectTracker {
        objects: [ Pipewire.defaultAudioSink, Pipewire.defaultAudioSource ]
    }

    readonly property var audioSink: Pipewire.defaultAudioSink
    readonly property bool audioReady: !!(audioSink && audioSink.ready && audioSink.audio)
    readonly property real audioVolume: audioReady ? audioSink.audio.volume : 0
    readonly property bool audioMuted: audioReady ? audioSink.audio.muted : false
    readonly property string audioDevice: audioReady ? (audioSink.description || audioSink.name || "Output") : "No audio"

    function toggleAudioMute() {
        if (audioReady) audioSink.audio.muted = !audioSink.audio.muted;
    }

    function setAudioVolume(val) {
        if (audioReady) audioSink.audio.volume = Math.max(0, Math.min(1, val));
    }

    function adjustAudioVolume(delta) {
        setAudioVolume(audioVolume + delta);
    }

    // --- Battery (UPower) ---
    readonly property var battery: UPower.displayDevice
    readonly property bool hasBattery: !!(battery && battery.isLaptopBattery)
    readonly property real batteryPercent: hasBattery ? (battery.percentage * 100) : 0
    readonly property bool batteryCharging: hasBattery
        && (battery.state === UPowerDeviceState.Charging || battery.state === UPowerDeviceState.FullyCharged)

    // --- Media (MPRIS) ---
    readonly property var mediaPlayers: Mpris.players.values.filter(p => p && (p.isPlaying || p.trackTitle || p.canTogglePlaying))
    readonly property var mediaPlayer: mediaPlayers.find(p => p.isPlaying) || mediaPlayers[0] || null
    readonly property bool mediaPlaying: !!(mediaPlayer && mediaPlayer.isPlaying)
    readonly property string mediaTitle: mediaPlayer ? (mediaPlayer.trackTitle || mediaPlayer.identity || "Playing") : ""
    readonly property string mediaArtist: mediaPlayer ? (mediaPlayer.trackArtist || "") : ""
    readonly property string mediaArtUrl: mediaPlayer ? (mediaPlayer.trackArtUrl || "") : ""
    readonly property string mediaPlayerName: mediaPlayer ? (mediaPlayer.identity || "") : ""

    function mediaToggle() { if (mediaPlayer && mediaPlayer.canTogglePlaying) mediaPlayer.togglePlaying(); }
    function mediaNext() { if (mediaPlayer && mediaPlayer.canGoNext) mediaPlayer.next(); }
    function mediaPrev() { if (mediaPlayer && mediaPlayer.canGoPrevious) mediaPlayer.previous(); }
    function mediaSeek(seconds) {
        if (mediaPlayer && mediaPlayer.canSeek) {
            const nextPos = Math.max(0, (mediaPlayer.position || 0) + seconds);
            mediaPlayer.position = mediaPlayer.length > 0 ? Math.min(mediaPlayer.length, nextPos) : nextPos;
        } else {
            Quickshell.execDetached(["playerctl", "position", seconds >= 0 ? (seconds + "+") : (Math.abs(seconds) + "-")]);
        }
    }

    // --- CPU & RAM (polled cleanly via /proc/stat & /proc/meminfo) ---
    property int cpuPercent: 0
    property int ramPercent: 0
    property string ramUsedText: ""
    property real prevCpuTotal: 0
    property real prevCpuIdle: 0

    // --- Network (nmcli) ---
    property bool wifiEnabled: true
    property string networkName: ""
    property string networkType: "" // "wifi", "ethernet", ""

    // --- Bluetooth (native Quickshell.Bluetooth) ---
    readonly property var btAdapter: Bluetooth.defaultAdapter
    readonly property bool bluetoothPowered: !!(btAdapter && btAdapter.enabled)
    readonly property var bluetoothConnectedDevices: btAdapter && btAdapter.devices
        ? btAdapter.devices.values.filter(d => d && d.connected)
        : []
    readonly property string bluetoothDevice: bluetoothConnectedDevices.length > 0
        ? (bluetoothConnectedDevices[0].name || bluetoothConnectedDevices[0].deviceName || bluetoothConnectedDevices[0].address)
        : ""

    function toggleWifi() {
        Quickshell.execDetached(["nmcli", "radio", "wifi", wifiEnabled ? "off" : "on"]);
        netDelay.restart();
    }

    function toggleBluetooth() {
        if (btAdapter) btAdapter.enabled = !btAdapter.enabled;
    }

    function refreshControls() {
        if (!netProc.running) netProc.running = true;
    }

    Timer { id: netDelay; interval: 900; onTriggered: if (!netProc.running) netProc.running = true }

    // Poll CPU/RAM every 3 seconds
    Timer {
        interval: 3000
        running: true
        repeat: true
        onTriggered: if (!statsProc.running) statsProc.running = true
    }

    // Poll network & bluetooth every 15 seconds
    Timer {
        interval: 15000
        running: true
        repeat: true
        onTriggered: root.refreshControls()
    }

    Process {
        id: statsProc
        command: ["sh", "-c", "head -n 1 /proc/stat; grep -E '^(MemTotal|MemAvailable):' /proc/meminfo"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.trim().split("\n");
                if (lines.length >= 1 && lines[0].startsWith("cpu ")) {
                    const parts = lines[0].trim().split(/\s+/).slice(1).map(Number);
                    const idle = (parts[3] || 0) + (parts[4] || 0);
                    const total = parts.reduce((a, b) => a + (b || 0), 0);
                    if (root.prevCpuTotal > 0 && total > root.prevCpuTotal) {
                        const dTotal = total - root.prevCpuTotal;
                        const dIdle = idle - root.prevCpuIdle;
                        root.cpuPercent = Math.max(0, Math.min(100, Math.round(100 * (dTotal - dIdle) / dTotal)));
                    }
                    root.prevCpuTotal = total;
                    root.prevCpuIdle = idle;
                }
                let memTotal = 0, memAvail = 0;
                for (const line of lines.slice(1)) {
                    const m = line.match(/^(\w+):\s+(\d+)/);
                    if (!m) continue;
                    if (m[1] === "MemTotal") memTotal = Number(m[2]);
                    if (m[1] === "MemAvailable") memAvail = Number(m[2]);
                }
                if (memTotal > 0) {
                    const used = memTotal - memAvail;
                    root.ramPercent = Math.round(100 * used / memTotal);
                    root.ramUsedText = (used / 1048576).toFixed(1) + " / " + (memTotal / 1048576).toFixed(0) + " GB";
                }
            }
        }
    }

    Process {
        id: netProc
        command: ["sh", "-c", "nmcli radio wifi 2>/dev/null || echo disabled; nmcli -t -f TYPE,STATE,CONNECTION dev status 2>/dev/null | grep ':connected:' | head -n 1 || true"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.trim().split("\n");
                root.wifiEnabled = (lines[0] || "").trim() === "enabled";
                const connLine = (lines[1] || "").trim();
                if (connLine) {
                    const parts = connLine.split(":");
                    root.networkType = parts[0] || "";
                    root.networkName = parts.slice(2).join(":") || parts[0] || "Connected";
                } else {
                    root.networkType = "";
                    root.networkName = "";
                }
            }
        }
    }

    Component.onCompleted: {
        statsProc.running = true;
        refreshControls();
    }
}
