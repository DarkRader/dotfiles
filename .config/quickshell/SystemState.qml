// Live system state: Weather, CPU/RAM/Uptime, Media (MPRIS + position), Network (nmcli),
// Bluetooth (Quickshell.Bluetooth), Audio (PipeWire sinks/sources), and Battery (UPower).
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
    readonly property var audioOutputs: Pipewire.nodes.values.filter(n => n && n.audio && n.isSink && !n.isStream)
    readonly property var audioInputs: Pipewire.nodes.values.filter(n => n && n.audio && !n.isSink && !n.isStream)

    PwObjectTracker {
        objects: [ Pipewire.defaultAudioSink, Pipewire.defaultAudioSource ].concat(root.audioOutputs)
    }

    readonly property var audioSink: Pipewire.defaultAudioSink
    readonly property var audioSource: Pipewire.defaultAudioSource
    readonly property bool audioReady: !!(audioSink && audioSink.ready && audioSink.audio)
    readonly property real audioVolume: audioReady ? audioSink.audio.volume : 0
    readonly property bool audioMuted: audioReady ? audioSink.audio.muted : false
    readonly property string audioDevice: audioReady ? (audioSink.description || audioSink.name || "Output") : "No audio"

    readonly property bool micReady: !!(audioSource && audioSource.ready && audioSource.audio)
    readonly property real micVolume: micReady ? audioSource.audio.volume : 0
    readonly property bool micMuted: micReady ? audioSource.audio.muted : false

    function toggleAudioMute() {
        if (audioReady) audioSink.audio.muted = !audioSink.audio.muted;
    }

    function setAudioVolume(val) {
        if (audioReady) audioSink.audio.volume = Math.max(0, Math.min(1, val));
    }

    function adjustAudioVolume(delta) {
        setAudioVolume(audioVolume + delta);
    }

    function toggleMicMute() {
        if (micReady) audioSource.audio.muted = !audioSource.audio.muted;
    }

    function setMicVolume(val) {
        if (micReady) audioSource.audio.volume = Math.max(0, Math.min(1, val));
    }

    function selectAudioOutput(node) {
        if (node) Pipewire.preferredDefaultAudioSink = node;
    }

    // --- Battery (UPower) ---
    readonly property var battery: UPower.displayDevice
    readonly property bool hasBattery: !!(battery && battery.isLaptopBattery)
    readonly property real batteryPercent: hasBattery ? (battery.percentage * 100) : 0
    readonly property bool batteryCharging: hasBattery
        && (battery.state === UPowerDeviceState.Charging || battery.state === UPowerDeviceState.FullyCharged)

    // --- Media (MPRIS + live seek position) ---
    property int mediaTick: 0
    readonly property var mediaPlayers: Mpris.players.values.filter(p => p && (p.isPlaying || p.trackTitle || p.canTogglePlaying))
    readonly property var mediaPlayer: mediaPlayers.find(p => p.isPlaying) || mediaPlayers[0] || null
    readonly property bool mediaPlaying: !!(mediaPlayer && mediaPlayer.isPlaying)
    readonly property string mediaTitle: mediaPlayer ? (mediaPlayer.trackTitle || mediaPlayer.identity || "Playing") : ""
    readonly property string mediaArtist: mediaPlayer ? (mediaPlayer.trackArtist || "") : ""
    readonly property string mediaArtUrl: mediaPlayer ? (mediaPlayer.trackArtUrl || "") : ""
    readonly property string mediaPlayerName: mediaPlayer ? (mediaPlayer.identity || "") : ""
    readonly property real mediaLength: mediaPlayer ? Math.max(0, mediaPlayer.length || 0) : 0
    readonly property real mediaPosition: {
        const _t = mediaTick;
        return mediaPlayer ? Math.max(0, mediaPlayer.position || 0) : 0;
    }

    function formatDuration(seconds) {
        const s = Math.max(0, Math.floor(seconds || 0));
        const mins = Math.floor(s / 60);
        const rem = s % 60;
        return mins + ":" + (rem < 10 ? "0" : "") + rem;
    }

    function mediaToggle() { if (mediaPlayer && mediaPlayer.canTogglePlaying) mediaPlayer.togglePlaying(); }
    function mediaNext() { if (mediaPlayer && mediaPlayer.canGoNext) mediaPlayer.next(); }
    function mediaPrev() { if (mediaPlayer && mediaPlayer.canGoPrevious) mediaPlayer.previous(); }
    function mediaSeekTo(seconds) {
        if (mediaPlayer && mediaPlayer.canSeek) {
            mediaPlayer.position = Math.max(0, mediaLength > 0 ? Math.min(mediaLength, seconds) : seconds);
            mediaTick++;
        }
    }
    function mediaSeek(deltaSeconds) {
        if (mediaPlayer && mediaPlayer.canSeek) {
            mediaSeekTo((mediaPlayer.position || 0) + deltaSeconds);
        } else {
            Quickshell.execDetached(["playerctl", "position", deltaSeconds >= 0 ? (deltaSeconds + "+") : (Math.abs(deltaSeconds) + "-")]);
        }
    }

    Timer {
        interval: 1000
        running: !!root.mediaPlayer && root.mediaPlaying
        repeat: true
        onTriggered: root.mediaTick++
    }

    // --- Weather (zero-key wttr.in JSON, cached cleanly every 20 minutes) ---
    property string weatherCity: ""
    property string weatherTemp: ""
    property string weatherFeels: ""
    property string weatherDesc: ""
    property string weatherGlyph: "󰖕"
    property bool weatherLoaded: false

    function weatherGlyphFor(desc) {
        const d = (desc || "").toLowerCase();
        if (d.includes("thunder") || d.includes("storm")) return "󰙾";
        if (d.includes("snow") || d.includes("sleet") || d.includes("blizzard")) return "󰖘";
        if (d.includes("rain") || d.includes("drizzle") || d.includes("shower")) return "󰖗";
        if (d.includes("fog") || d.includes("mist") || d.includes("haze")) return "󰖑";
        if (d.includes("overcast") || d.includes("cloud")) return "󰖐";
        if (d.includes("partly")) return "󰖕";
        if (d.includes("clear") || d.includes("sunny")) return "󰖙";
        return "󰖕";
    }

    function refreshWeather() {
        if (!weatherProc.running) weatherProc.running = true;
    }

    Timer {
        interval: 1200000 // 20 min
        running: true
        repeat: true
        onTriggered: root.refreshWeather()
    }

    Process {
        id: weatherProc
        command: ["curl", "-fsSL", "--max-time", "6", "https://wttr.in/?format=j1"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const data = JSON.parse(text);
                    const cur = data.current_condition && data.current_condition[0];
                    const area = data.nearest_area && data.nearest_area[0];
                    if (cur) {
                        root.weatherTemp = String(cur.temp_C ?? "");
                        root.weatherFeels = String(cur.FeelsLikeC ?? "");
                        root.weatherDesc = (cur.weatherDesc && cur.weatherDesc[0] && cur.weatherDesc[0].value) || "";
                        root.weatherGlyph = root.weatherGlyphFor(root.weatherDesc);
                        root.weatherCity = (area && area.areaName && area.areaName[0] && area.areaName[0].value) || "Local";
                        root.weatherLoaded = true;
                    }
                } catch (e) {}
            }
        }
    }

    // --- CPU, RAM, Load & Uptime ---
    property int cpuPercent: 0
    property int ramPercent: 0
    property string ramUsedText: ""
    property string loadAvgText: ""
    property string uptimeText: ""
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
        if (!statsProc.running) statsProc.running = true;
        if (!weatherLoaded) refreshWeather();
    }

    Timer { id: netDelay; interval: 900; onTriggered: if (!netProc.running) netProc.running = true }

    Timer {
        interval: 3000
        running: true
        repeat: true
        onTriggered: if (!statsProc.running) statsProc.running = true
    }

    Timer {
        interval: 15000
        running: true
        repeat: true
        onTriggered: if (!netProc.running) netProc.running = true
    }

    Process {
        id: statsProc
        command: ["sh", "-c", "head -n 1 /proc/stat; grep -E '^(MemTotal|MemAvailable):' /proc/meminfo; cat /proc/loadavg; cat /proc/uptime"]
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
                    if (m) {
                        if (m[1] === "MemTotal") memTotal = Number(m[2]);
                        if (m[1] === "MemAvailable") memAvail = Number(m[2]);
                    }
                }
                if (memTotal > 0) {
                    const used = memTotal - memAvail;
                    root.ramPercent = Math.round(100 * used / memTotal);
                    root.ramUsedText = (used / 1048576).toFixed(1) + " / " + (memTotal / 1048576).toFixed(0) + " GB";
                }
                if (lines.length >= 4) {
                    const loadParts = lines[lines.length - 2].trim().split(/\s+/);
                    if (loadParts.length >= 3) {
                        root.loadAvgText = loadParts[0] + " · " + loadParts[1] + " · " + loadParts[2];
                    }
                    const upSec = Math.floor(Number(lines[lines.length - 1].trim().split(/\s+/)[0]) || 0);
                    const hrs = Math.floor(upSec / 3600);
                    const mins = Math.floor((upSec % 3600) / 60);
                    root.uptimeText = hrs > 0 ? (hrs + "h " + mins + "m") : (mins + "m");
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
        refreshControls();
        refreshWeather();
    }
}
