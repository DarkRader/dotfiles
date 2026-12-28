// Persistent declarative snippet store for Raycast-style auto-expansion (`snippets_daemon.py`)
// and Quickshell Launcher / SnippetsPane.
// Tracked in dotfiles at .config/quickshell/snippets.json (symlinked via mise).
import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: state
    visible: false

    property bool enabled: true
    property var snippets: []

    readonly property string configDir: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/quickshell"
    readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/quickshell"
    readonly property string filePath: configDir + "/snippets.json"
    readonly property string pauseMarkerPath: stateDir + "/snippets-paused"

    FileView {
        id: snippetsFile
        path: state.filePath
        blockLoading: true
        printErrors: false
        atomicWrites: true
        watchChanges: true
        onFileChanged: {
            snippetsFile.reload();
            state.parseFile();
        }
    }

    function parseFile() {
        try {
            const raw = snippetsFile.text();
            if (!raw || !raw.trim()) {
                snippets = [];
                enabled = true;
                return;
            }
            const parsed = JSON.parse(raw);
            enabled = parsed && parsed.enabled !== undefined ? Boolean(parsed.enabled) : true;
            if (parsed && Array.isArray(parsed.snippets)) {
                snippets = parsed.snippets
                    .filter(s => s && typeof s.trigger === "string" && s.trigger.trim().length > 0)
                    .map(s => ({
                        trigger: String(s.trigger).trim(),
                        name: String(s.name || "").trim(),
                        content: String(s.content || ""),
                    }));
            } else {
                snippets = [];
            }
        } catch (e) {
            // Keep previous state on transient write errors
        }
    }

    function reload() {
        snippetsFile.reload();
        parseFile();
    }

    function save() {
        Quickshell.execDetached(["mkdir", "-p", configDir]);
        const payload = JSON.stringify({
            version: 1,
            enabled: state.enabled,
            snippets: state.snippets,
        }, null, 2) + "\n";
        snippetsFile.setText(payload);
    }

    function toggleEnabled() {
        enabled = !enabled;
        save();
    }

    function upsertSnippet(oldTrigger, trigger, name, content) {
        const cleanTrigger = String(trigger || "").trim();
        const cleanName = String(name || "").trim();
        const cleanContent = String(content || "");
        if (!cleanTrigger || !cleanContent) return false;

        const next = [];
        let replaced = false;
        for (let i = 0; i < snippets.length; i++) {
            const s = snippets[i];
            if (oldTrigger && s.trigger === oldTrigger) {
                next.push({ trigger: cleanTrigger, name: cleanName || cleanTrigger, content: cleanContent });
                replaced = true;
            } else if (s.trigger === cleanTrigger) {
                if (!replaced) {
                    next.push({ trigger: cleanTrigger, name: cleanName || cleanTrigger, content: cleanContent });
                    replaced = true;
                }
            } else {
                next.push(s);
            }
        }
        if (!replaced) {
            next.push({ trigger: cleanTrigger, name: cleanName || cleanTrigger, content: cleanContent });
        }
        snippets = next;
        save();
        return true;
    }

    function deleteSnippet(trigger) {
        if (!trigger) return;
        snippets = snippets.filter(s => s.trigger !== trigger);
        save();
    }

    // Pause background auto-expansion while SnippetsPane is open so editing a trigger
    // like `!gmail` never self-expands inside the form.
    function setPaused(paused) {
        if (paused) {
            Quickshell.execDetached(["sh", "-c", "mkdir -p \"$1\" && : > \"$2\"", "--", stateDir, pauseMarkerPath]);
        } else {
            Quickshell.execDetached(["rm", "-f", pauseMarkerPath]);
        }
    }

    // Type text directly into the previously focused Wayland window after closing overlays
    function typeIntoFocusedWindow(text) {
        if (!text) return;
        Quickshell.execDetached([
            "sh", "-c",
            "sleep 0.12 && wtype -d 2 -- \"$1\"",
            "--", text
        ]);
    }

    Component.onCompleted: {
        parseFile();
    }
}
