// macOS Displays-style interactive multi-monitor arranger & configuration overlay.
// Features: Proportional drag-and-drop canvas with magnetic edge snapping, Main Display
// switcher (moves TopBar/OSD/Notifications + 0x0 anchor), scale/mode/rotation/mirror/toggle,
// live Identify overlay badges on all monitors, and full Tab/Shift+Tab + Vim keyboard control.
import QtQuick
import Quickshell
import Quickshell.Wayland
import "../components"

Scope {
    id: dispScope

    required property var shell
    required property var theme
    required property var displays

    // =========================================================================
    // 1. Live "Identify" Monitor Name Badges across every physical screen
    // =========================================================================
    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: identWin
            required property var modelData
            screen: modelData
            visible: dispScope.displays.identifyActive
            anchors { bottom: true; left: true }
            margins { bottom: 48; left: 48 }
            implicitWidth: identCard.width
            implicitHeight: identCard.height
            exclusiveZone: 0
            color: "transparent"
            WlrLayershell.namespace: "darkrader-display-identify"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            GlassCard {
                id: identCard
                theme: dispScope.theme
                highlighted: true
                radius: 20
                width: identCol.implicitWidth + 44
                height: identCol.implicitHeight + 28

                Column {
                    id: identCol
                    anchors.centerIn: parent
                    spacing: 4

                    Row {
                        spacing: 10
                        Text {
                            text: "󰍹"
                            font.family: dispScope.theme.monoFamily
                            font.pixelSize: 22
                            color: dispScope.theme.accent
                        }
                        Text {
                            text: identWin.modelData.name
                            font.family: dispScope.theme.monoFamily
                            font.pixelSize: 22
                            font.bold: true
                            color: dispScope.theme.text
                        }
                        Rectangle {
                            visible: identWin.modelData.name === dispScope.displays.primaryMonitor
                            anchors.verticalCenter: parent.verticalCenter
                            width: mainTag.implicitWidth + 14
                            height: 22
                            radius: 11
                            color: dispScope.theme.accentFillHover
                            border.width: 1
                            border.color: dispScope.theme.accent
                            Text {
                                id: mainTag
                                anchors.centerIn: parent
                                text: "★ Main"
                                font.family: dispScope.theme.fontFamily
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                                color: dispScope.theme.accentInk
                            }
                        }
                    }

                    Text {
                        text: Math.round(identWin.modelData.width) + " × " + Math.round(identWin.modelData.height)
                            + "  ·  " + (identWin.modelData.model || identWin.modelData.description || "")
                        font.family: dispScope.theme.fontFamily
                        font.pixelSize: 12
                        color: dispScope.theme.secondary
                    }
                }
            }
        }
    }

    // =========================================================================
    // 2. Main Interactive Displays Arrangement & Inspector Overlay
    // =========================================================================
    PanelWindow {
        id: dispWin

        screen: dispScope.shell.activeScreen
        visible: dispScope.shell.activeOverlay === "displays"

        anchors { top: true; bottom: true; left: true; right: true }

        color: "transparent"
        WlrLayershell.namespace: "darkrader-displays"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        // Editable draft copies of monitors & primary so you can arrange before hitting Apply
        property var draftMonitors: []
        property string draftPrimary: ""
        property int selectedIdx: 0
        property int presetIdx: 0
        property bool dirty: false
        property string focusField: "monitor" // "presets"|"monitor"|"main"|"enabled"|"position"|"mode"|"scale"|"transform"|"mirror"|"identify"|"revert"|"apply"

        readonly property var layoutPresets: [
            { label: "◫ Side by Side", fn: "side" },
            { label: "⬍ Stacked",      fn: "stack" },
            { label: "⇄ Swap Sides",   fn: "swap" },
            { label: "󰍺 Mirror All",   fn: "mirror" },
        ]

        // Monitor drag state inside canvas
        property int draggingMonIdx: -1
        property real dragMonStartX: 0
        property real dragMonStartY: 0
        property real dragPtrStartX: 0
        property real dragPtrStartY: 0

        // Card window drag / keyboard reposition state
        property bool dragged: false
        property bool dragActive: false
        property real cardX: 0
        property real cardY: 56
        property real dragGrabX: 0
        property real dragGrabY: 0

        readonly property var scalePresets: [1.0, 1.25, 1.5, 1.667, 2.0]
        readonly property var transformLabels: ["0°", "90°", "180°", "270°"]

        Region { id: cardMask; item: dispCard }
        Region { id: fullMask; item: dispWin.contentItem }
        mask: Region { regions: !dispWin.visible ? [] : (dispWin.dragged && !dispWin.dragActive) ? [cardMask] : [fullMask] }

        function parseModeDims(modeStr, fallbackW, fallbackH) {
            const m = /^(\d+)x(\d+)/.exec(modeStr || "");
            if (m) return { w: Number(m[1]), h: Number(m[2]) };
            return { w: fallbackW || 1920, h: fallbackH || 1080 };
        }

        function logicalSize(m) {
            if (!m) return { w: 1920, h: 1080 };
            const dims = parseModeDims(m.mode, m.width, m.height);
            const sc = Math.max(0.5, Number(m.scale) || 1.0);
            const rot = (Number(m.transform) || 0) % 2 === 1;
            const lw = Math.round((rot ? dims.h : dims.w) / sc);
            const lh = Math.round((rot ? dims.w : dims.h) / sc);
            return { w: lw, h: lh };
        }

        readonly property var currentMon: (selectedIdx >= 0 && selectedIdx < draftMonitors.length)
            ? draftMonitors[selectedIdx] : null

        readonly property int enabledCount: {
            let c = 0;
            for (let i = 0; i < draftMonitors.length; i++) {
                if (!draftMonitors[i].disabled) c++;
            }
            return c;
        }

        readonly property var mirrorTargets: {
            const out = [{ id: "", label: "Extend" }];
            const cur = currentMon;
            if (!cur) return out;
            for (let i = 0; i < draftMonitors.length; i++) {
                const m = draftMonitors[i];
                if (m.name !== cur.name && !m.disabled && m.mirror !== cur.name) {
                    out.push({ id: m.name, label: "Mirror " + m.name });
                }
            }
            return out;
        }

        // Dynamic canvas projection mapping logical coordinates -> canvas pixels
        readonly property var canvasMetrics: {
            const cw = 744;
            const ch = 206;
            const pad = 28;
            if (draftMonitors.length === 0) {
                return { scale: 0.08, offsetX: cw / 2, offsetY: ch / 2 };
            }
            let minX = 1e9, minY = 1e9, maxX = -1e9, maxY = -1e9;
            for (let i = 0; i < draftMonitors.length; i++) {
                const m = draftMonitors[i];
                const sz = logicalSize(m);
                if (m.x < minX) minX = m.x;
                if (m.y < minY) minY = m.y;
                if (m.x + sz.w > maxX) maxX = m.x + sz.w;
                if (m.y + sz.h > maxY) maxY = m.y + sz.h;
            }
            // Add extra breathing room around bounding box so dragging outward feels smooth
            const spanW = Math.max(2200, (maxX - minX) + 700);
            const spanH = Math.max(1200, (maxY - minY) + 500);
            const sc = Math.min((cw - pad * 2) / spanW, (ch - pad * 2) / spanH);
            const midX = (minX + maxX) / 2;
            const midY = (minY + maxY) / 2;
            return {
                scale: sc,
                offsetX: cw / 2 - midX * sc,
                offsetY: ch / 2 - midY * sc,
            };
        }

        function syncFromLive() {
            const src = dispScope.displays.monitors || [];
            const clone = [];
            for (let i = 0; i < src.length; i++) {
                clone.push(Object.assign({}, src[i]));
            }
            draftMonitors = clone;
            draftPrimary = dispScope.displays.primaryMonitor || (clone.length > 0 ? clone[0].name : "");
            if (selectedIdx >= clone.length) selectedIdx = Math.max(0, clone.length - 1);
            dirty = false;
        }

        function updateMon(idx, patch) {
            if (idx < 0 || idx >= draftMonitors.length) return;
            const next = draftMonitors.slice();
            next[idx] = Object.assign({}, next[idx], patch);
            draftMonitors = next;
            dirty = true;
        }

        function setMainMonitor(name) {
            if (!name) return;
            const idx = draftMonitors.findIndex(m => m.name === name);
            if (idx < 0) return;
            const next = draftMonitors.slice();
            // Ensure chosen Main Display is enabled and not mirroring another display
            next[idx] = Object.assign({}, next[idx], { disabled: false, mirror: "" });
            draftMonitors = next;
            draftPrimary = name;
            dirty = true;
        }

        function toggleMonEnabled(idx) {
            if (idx < 0 || idx >= draftMonitors.length) return;
            const m = draftMonitors[idx];
            if (!m.disabled && enabledCount <= 1) return; // never disable the last screen
            const willDisable = !m.disabled;
            updateMon(idx, { disabled: willDisable, mirror: "" });
            if (willDisable && draftPrimary === m.name) {
                const other = draftMonitors.find(o => !o.disabled);
                if (other) draftPrimary = other.name;
            }
        }

        // Magnetic edge snapping when dragging monitor `idx` to proposed logical `(rawX, rawY)`
        function snapPosition(idx, rawX, rawY) {
            const cur = draftMonitors[idx];
            if (!cur) return { x: Math.round(rawX), y: Math.round(rawY) };
            const sz = logicalSize(cur);
            const snapDist = 140;
            const alignDist = 80;
            let sx = rawX;
            let sy = rawY;
            let bestDx = snapDist + 1;
            let bestDy = snapDist + 1;

            for (let i = 0; i < draftMonitors.length; i++) {
                if (i === idx) continue;
                const o = draftMonitors[i];
                if (o.disabled) continue;
                const osz = logicalSize(o);

                // Horizontal edge snaps (flush left/right + aligned left/right/center)
                const xCands = [
                    o.x + osz.w,                  // cur left flush to other right
                    o.x - sz.w,                   // cur right flush to other left
                    o.x,                          // left aligned
                    o.x + osz.w - sz.w,           // right aligned
                    o.x + Math.round((osz.w - sz.w) / 2), // horizontally centered
                ];
                for (let c = 0; c < xCands.length; c++) {
                    const thresh = c < 2 ? snapDist : alignDist;
                    const d = Math.abs(rawX - xCands[c]);
                    if (d <= thresh && d < bestDx) { bestDx = d; sx = xCands[c]; }
                }

                // Vertical edge snaps (flush top/bottom + aligned top/bottom/center)
                const yCands = [
                    o.y + osz.h,                  // cur top flush to other bottom
                    o.y - sz.h,                   // cur bottom flush to other top
                    o.y,                          // top aligned
                    o.y + osz.h - sz.h,           // bottom aligned
                    o.y + Math.round((osz.h - sz.h) / 2), // vertically centered
                ];
                for (let c = 0; c < yCands.length; c++) {
                    const thresh = c < 2 ? snapDist : alignDist;
                    const d = Math.abs(rawY - yCands[c]);
                    if (d <= thresh && d < bestDy) { bestDy = d; sy = yCands[c]; }
                }
            }
            return { x: Math.round(sx), y: Math.round(sy) };
        }

        // Quick relative snap (Left / Right / Above / Below the anchor monitor)
        function placeSelectedRelative(dir) {
            if (draftMonitors.length < 2 || !currentMon) return;
            const idx = selectedIdx;
            const cur = draftMonitors[idx];
            // Pick primary (or first other enabled monitor) as reference
            let ref = draftMonitors.find((m, i) => i !== idx && !m.disabled && m.name === draftPrimary);
            if (!ref) ref = draftMonitors.find((m, i) => i !== idx && !m.disabled);
            if (!ref) return;

            const sz = logicalSize(cur);
            const rsz = logicalSize(ref);
            let nx = cur.x;
            let ny = cur.y;

            if (dir === "left") {
                nx = ref.x - sz.w;
                ny = ref.y + Math.round((rsz.h - sz.h) / 2);
            } else if (dir === "right") {
                nx = ref.x + rsz.w;
                ny = ref.y + Math.round((rsz.h - sz.h) / 2);
            } else if (dir === "up") {
                nx = ref.x + Math.round((rsz.w - sz.w) / 2);
                ny = ref.y - sz.h;
            } else if (dir === "down") {
                nx = ref.x + Math.round((rsz.w - sz.w) / 2);
                ny = ref.y + rsz.h;
            }
            updateMon(idx, { x: nx, y: ny, mirror: "", disabled: false });
        }

        function nudgeSelectedMon(dx, dy) {
            if (!currentMon) return;
            updateMon(selectedIdx, { x: Math.round(currentMon.x + dx), y: Math.round(currentMon.y + dy), mirror: "" });
        }

        // Quick Arrange Presets
        function presetSideBySide() {
            const next = draftMonitors.slice();
            let curX = 0;
            // Put primary first, then others left-to-right vertically centered
            const order = [];
            for (let i = 0; i < next.length; i++) if (next[i].name === draftPrimary) order.push(i);
            for (let i = 0; i < next.length; i++) if (next[i].name !== draftPrimary) order.push(i);
            const baseH = order.length > 0 ? logicalSize(next[order[0]]).h : 1080;
            for (let k = 0; k < order.length; k++) {
                const idx = order[k];
                if (next[idx].disabled) continue;
                const sz = logicalSize(next[idx]);
                next[idx] = Object.assign({}, next[idx], {
                    x: curX,
                    y: Math.round((baseH - sz.h) / 2),
                    mirror: "",
                });
                curX += sz.w;
            }
            draftMonitors = next;
            dirty = true;
        }

        function presetStacked() {
            const next = draftMonitors.slice();
            let curY = 0;
            const order = [];
            for (let i = 0; i < next.length; i++) if (next[i].name === draftPrimary) order.push(i);
            for (let i = 0; i < next.length; i++) if (next[i].name !== draftPrimary) order.push(i);
            const baseW = order.length > 0 ? logicalSize(next[order[0]]).w : 1920;
            for (let k = 0; k < order.length; k++) {
                const idx = order[k];
                if (next[idx].disabled) continue;
                const sz = logicalSize(next[idx]);
                next[idx] = Object.assign({}, next[idx], {
                    x: Math.round((baseW - sz.w) / 2),
                    y: curY,
                    mirror: "",
                });
                curY += sz.h;
            }
            draftMonitors = next;
            dirty = true;
        }

        function presetSwapHorizontal() {
            const enabledIdx = [];
            for (let i = 0; i < draftMonitors.length; i++) {
                if (!draftMonitors[i].disabled) enabledIdx.push(i);
            }
            if (enabledIdx.length < 2) return;
            enabledIdx.sort((a, b) => draftMonitors[a].x - draftMonitors[b].x);
            enabledIdx.reverse();
            const next = draftMonitors.slice();
            let curX = 0;
            const baseH = logicalSize(next[enabledIdx[0]]).h;
            for (let k = 0; k < enabledIdx.length; k++) {
                const idx = enabledIdx[k];
                const sz = logicalSize(next[idx]);
                next[idx] = Object.assign({}, next[idx], {
                    x: curX,
                    y: Math.round((baseH - sz.h) / 2),
                    mirror: "",
                });
                curX += sz.w;
            }
            draftMonitors = next;
            dirty = true;
        }

        function presetMirrorAll() {
            if (draftMonitors.length < 2) return;
            const target = draftPrimary || draftMonitors[0].name;
            const next = draftMonitors.slice();
            for (let i = 0; i < next.length; i++) {
                if (next[i].name === target) {
                    next[i] = Object.assign({}, next[i], { disabled: false, mirror: "", x: 0, y: 0 });
                } else {
                    next[i] = Object.assign({}, next[i], { disabled: false, mirror: target });
                }
            }
            draftMonitors = next;
            dirty = true;
        }

        function stepMode(delta) {
            if (!currentMon) return;
            const modes = currentMon.availableModes || [];
            if (modes.length <= 1) return;
            let idx = modes.indexOf(currentMon.mode);
            if (idx < 0) idx = 0;
            idx = (idx + delta + modes.length) % modes.length;
            updateMon(selectedIdx, { mode: modes[idx] });
        }

        function stepScale(delta) {
            if (!currentMon) return;
            const list = scalePresets;
            let best = 0;
            let bestDiff = 999;
            for (let i = 0; i < list.length; i++) {
                const d = Math.abs(list[i] - Number(currentMon.scale));
                if (d < bestDiff) { bestDiff = d; best = i; }
            }
            const next = (best + delta + list.length) % list.length;
            updateMon(selectedIdx, { scale: list[next] });
        }

        function stepTransform(delta) {
            if (!currentMon) return;
            const next = ((Number(currentMon.transform) || 0) + delta + 4) % 4;
            updateMon(selectedIdx, { transform: next });
        }

        function stepMirror(delta) {
            if (!currentMon) return;
            const targets = mirrorTargets;
            if (targets.length <= 1) return;
            let idx = targets.findIndex(t => t.id === (currentMon.mirror || ""));
            if (idx < 0) idx = 0;
            idx = (idx + delta + targets.length) % targets.length;
            const targetId = targets[idx].id;
            updateMon(selectedIdx, { mirror: targetId });
            if (targetId && draftPrimary === currentMon.name) {
                draftPrimary = targetId;
            }
        }

        function runPreset(fn) {
            if (draftMonitors.length < 2) return;
            if (fn === "side") presetSideBySide();
            else if (fn === "stack") presetStacked();
            else if (fn === "swap") presetSwapHorizontal();
            else if (fn === "mirror") presetMirrorAll();
        }

        function snapCurrentToNearest() {
            if (!currentMon || currentMon.disabled) return;
            const s = snapPosition(selectedIdx, currentMon.x, currentMon.y);
            updateMon(selectedIdx, { x: s.x, y: s.y });
        }

        function activeFields() {
            const list = [];
            if (draftMonitors.length > 1) {
                list.push("presets", "monitor");
            }
            list.push("main", "enabled");
            if (currentMon && !currentMon.disabled) {
                if (draftMonitors.length > 1) list.push("position");
                list.push("mode", "scale", "transform");
                if (mirrorTargets.length > 1) list.push("mirror");
            }
            list.push("identify", "revert", "apply");
            return list;
        }

        function cycleField(delta) {
            const fields = activeFields();
            const idx = fields.indexOf(focusField);
            focusField = fields[(idx < 0 ? 0 : idx + delta + fields.length) % fields.length];
        }

        function applyNow() {
            dispScope.displays.applyLayout(draftPrimary, draftMonitors, res => {
                if (res && res.ok) {
                    dispWin.syncFromLive();
                }
            });
        }

        function nudgeCard(dx, dy) {
            if (!dragged) { cardX = dispCard.x; cardY = dispCard.y; }
            dragged = true;
            cardX = Math.max(12, Math.min(dispWin.width - dispCard.width - 12, cardX + dx));
            cardY = Math.max(12, Math.min(dispWin.height - dispCard.height - 12, cardY + dy));
        }

        Connections {
            target: dispScope.displays
            function onMonitorsChanged() {
                if (dispWin.visible && !dispWin.dirty) {
                    dispWin.syncFromLive();
                }
            }
        }

        onVisibleChanged: {
            if (visible) {
                dragged = false;
                dragActive = false;
                presetIdx = 0;
                dispScope.displays.refresh();
                syncFromLive();
                focusField = draftMonitors.length > 1 ? "monitor" : "mode";
                dispKeyScope.forceActiveFocus();
            }
        }

        Rectangle {
            anchors.fill: parent
            visible: !dispWin.dragged
            color: dispScope.theme.backdrop
            MouseArea {
                anchors.fill: parent
                onClicked: dispScope.shell.closeOverlays()
            }
        }

        Item {
            id: dispKeyScope
            anchors.fill: parent
            focus: dispWin.visible

            Keys.onTabPressed: event => { dispWin.cycleField(1); event.accepted = true; }
            Keys.onBacktabPressed: event => { dispWin.cycleField(-1); event.accepted = true; }
            Keys.onEscapePressed: dispScope.shell.closeOverlays()

            Keys.onPressed: event => {
                const alt = !!(event.modifiers & Qt.AltModifier);
                const ctrl = !!(event.modifiers & Qt.ControlModifier);
                const shift = !!(event.modifiers & Qt.ShiftModifier);

                if (alt) {
                    const step = shift ? 16 : 48;
                    if (event.key === Qt.Key_Left || event.key === Qt.Key_H) { dispWin.nudgeCard(-step, 0); event.accepted = true; return; }
                    if (event.key === Qt.Key_Right || event.key === Qt.Key_L) { dispWin.nudgeCard(step, 0); event.accepted = true; return; }
                    if (event.key === Qt.Key_Up || event.key === Qt.Key_K) { dispWin.nudgeCard(0, -step); event.accepted = true; return; }
                    if (event.key === Qt.Key_Down || event.key === Qt.Key_J) { dispWin.nudgeCard(0, step); event.accepted = true; return; }
                    if (event.key === Qt.Key_0) { dispWin.dragged = false; dispWin.dragActive = false; event.accepted = true; return; }
                }

                if (ctrl && (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)) {
                    dispWin.applyNow();
                    event.accepted = true;
                    return;
                }

                if (event.key === Qt.Key_Tab) { dispWin.cycleField(shift ? -1 : 1); event.accepted = true; return; }
                if (event.key === Qt.Key_Backtab) { dispWin.cycleField(-1); event.accepted = true; return; }

                // Select monitor with 1-9 or [ / ]
                if (event.key >= Qt.Key_1 && event.key <= Qt.Key_9) {
                    const idx = event.key - Qt.Key_1;
                    if (idx < dispWin.draftMonitors.length) dispWin.selectedIdx = idx;
                    event.accepted = true;
                    return;
                }
                if (event.key === Qt.Key_BracketLeft && dispWin.draftMonitors.length > 0) {
                    dispWin.selectedIdx = (dispWin.selectedIdx - 1 + dispWin.draftMonitors.length) % dispWin.draftMonitors.length;
                    event.accepted = true;
                    return;
                }
                if (event.key === Qt.Key_BracketRight && dispWin.draftMonitors.length > 0) {
                    dispWin.selectedIdx = (dispWin.selectedIdx + 1) % dispWin.draftMonitors.length;
                    event.accepted = true;
                    return;
                }

                // Shift + arrows/hjkl: fine-nudge selected monitor directly on the canvas (Ctrl+Shift = 16px micro-nudge)
                if (shift && dispWin.currentMon && !dispWin.currentMon.disabled) {
                    const step = ctrl ? 16 : 64;
                    if (event.key === Qt.Key_Left || event.key === Qt.Key_H) { dispWin.nudgeSelectedMon(-step, 0); event.accepted = true; return; }
                    if (event.key === Qt.Key_Right || event.key === Qt.Key_L) { dispWin.nudgeSelectedMon(step, 0); event.accepted = true; return; }
                    if (event.key === Qt.Key_Up || event.key === Qt.Key_K) { dispWin.nudgeSelectedMon(0, -step); event.accepted = true; return; }
                    if (event.key === Qt.Key_Down || event.key === Qt.Key_J) { dispWin.nudgeSelectedMon(0, step); event.accepted = true; return; }
                }

                // Global quick keys
                if (event.key === Qt.Key_M && dispWin.currentMon) {
                    dispWin.setMainMonitor(dispWin.currentMon.name);
                    event.accepted = true;
                    return;
                }
                if (event.key === Qt.Key_I) {
                    dispScope.displays.flashIdentify();
                    event.accepted = true;
                    return;
                }
                if (event.key === Qt.Key_R) {
                    if (shift || !dispWin.dirty) { dispWin.dirty = false; dispScope.displays.refresh(); }
                    else dispWin.syncFromLive();
                    event.accepted = true;
                    return;
                }

                // Field-specific controls
                const f = dispWin.focusField;
                const isAct = (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter);
                const isLeft = (event.key === Qt.Key_Left || event.key === Qt.Key_H);
                const isRight = (event.key === Qt.Key_Right || event.key === Qt.Key_L);
                const isUp = (event.key === Qt.Key_Up || event.key === Qt.Key_K);
                const isDown = (event.key === Qt.Key_Down || event.key === Qt.Key_J);

                if (f === "presets") {
                    const n = dispWin.layoutPresets.length;
                    if (isLeft) { dispWin.presetIdx = (dispWin.presetIdx - 1 + n) % n; event.accepted = true; }
                    else if (isRight) { dispWin.presetIdx = (dispWin.presetIdx + 1) % n; event.accepted = true; }
                    else if (isAct) { dispWin.runPreset(dispWin.layoutPresets[dispWin.presetIdx].fn); event.accepted = true; }
                } else if (f === "monitor" && dispWin.draftMonitors.length > 0) {
                    const n = dispWin.draftMonitors.length;
                    if (isLeft) { dispWin.selectedIdx = (dispWin.selectedIdx - 1 + n) % n; event.accepted = true; }
                    else if (isRight) { dispWin.selectedIdx = (dispWin.selectedIdx + 1) % n; event.accepted = true; }
                    else if (isAct) { dispWin.cycleField(1); event.accepted = true; }
                } else if (f === "main" && isAct && dispWin.currentMon) {
                    dispWin.setMainMonitor(dispWin.currentMon.name);
                    event.accepted = true;
                } else if (f === "enabled" && isAct) {
                    dispWin.toggleMonEnabled(dispWin.selectedIdx);
                    event.accepted = true;
                } else if (f === "position") {
                    if (isLeft) { dispWin.placeSelectedRelative("left"); event.accepted = true; }
                    else if (isRight) { dispWin.placeSelectedRelative("right"); event.accepted = true; }
                    else if (isUp) { dispWin.placeSelectedRelative("up"); event.accepted = true; }
                    else if (isDown) { dispWin.placeSelectedRelative("down"); event.accepted = true; }
                    else if (event.key === Qt.Key_0 || event.key === Qt.Key_A) { dispWin.snapCurrentToNearest(); event.accepted = true; }
                } else if (f === "mode") {
                    if (isLeft) { dispWin.stepMode(-1); event.accepted = true; }
                    else if (isRight || isAct) { dispWin.stepMode(1); event.accepted = true; }
                } else if (f === "scale") {
                    if (isLeft) { dispWin.stepScale(-1); event.accepted = true; }
                    else if (isRight || isAct) { dispWin.stepScale(1); event.accepted = true; }
                } else if (f === "transform") {
                    if (isLeft) { dispWin.stepTransform(-1); event.accepted = true; }
                    else if (isRight || isAct) { dispWin.stepTransform(1); event.accepted = true; }
                } else if (f === "mirror") {
                    if (isLeft) { dispWin.stepMirror(-1); event.accepted = true; }
                    else if (isRight || isAct) { dispWin.stepMirror(1); event.accepted = true; }
                } else if (f === "identify" && isAct) {
                    dispScope.displays.flashIdentify();
                    event.accepted = true;
                } else if (f === "revert" && isAct) {
                    dispWin.syncFromLive();
                    event.accepted = true;
                } else if (f === "apply" && isAct) {
                    dispWin.applyNow();
                    event.accepted = true;
                }
            }
        }

        GlassCard {
            id: dispCard
            theme: dispScope.theme
            highlighted: true
            width: 780
            height: dispCol.implicitHeight + 36
            x: dispWin.dragged ? dispWin.cardX : Math.round((parent.width - width) / 2)
            y: dispWin.dragged ? dispWin.cardY : 52

            // Drag card edges/background to reposition overlay
            MouseArea {
                anchors.fill: parent
                cursorShape: dispWin.dragActive ? Qt.ClosedHandCursor : Qt.ArrowCursor
                onPressed: mouse => {
                    const pt = mapToItem(dispWin.contentItem, mouse.x, mouse.y);
                    if (!dispWin.dragged) { dispWin.cardX = dispCard.x; dispWin.cardY = dispCard.y; }
                    dispWin.dragGrabX = pt.x - dispCard.x;
                    dispWin.dragGrabY = pt.y - dispCard.y;
                    dispWin.dragActive = true;
                }
                onPositionChanged: mouse => {
                    if (!pressed) return;
                    const pt = mapToItem(dispWin.contentItem, mouse.x, mouse.y);
                    dispWin.dragged = true;
                    dispWin.cardX = Math.max(12, Math.min(dispWin.width - dispCard.width - 12, pt.x - dispWin.dragGrabX));
                    dispWin.cardY = Math.max(12, Math.min(dispWin.height - dispCard.height - 12, pt.y - dispWin.dragGrabY));
                }
                onReleased: dispWin.dragActive = false
                onDoubleClicked: { dispWin.dragged = false; dispWin.dragActive = false; }
            }

            Column {
                id: dispCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 18
                spacing: 12

                // --- Header Row ---
                Item {
                    width: parent.width
                    height: 28

                    Row {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8

                        Text {
                            text: "󰍹"
                            font.family: dispScope.theme.monoFamily
                            font.pixelSize: 17
                            color: dispScope.theme.accent
                        }

                        Text {
                            text: "Displays"
                            font.family: dispScope.theme.fontFamily
                            font.pixelSize: dispScope.theme.titleSize
                            font.weight: Font.DemiBold
                            color: dispScope.theme.text
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            font.family: dispScope.theme.fontFamily
                            font.pixelSize: dispScope.theme.smallSize
                            color: dispWin.dirty ? dispScope.theme.accent : dispScope.theme.muted
                            text: dispWin.dirty
                                ? "· Unsaved layout"
                                : ("· " + dispWin.draftMonitors.length + (dispWin.draftMonitors.length === 1 ? " display" : " displays"))
                        }
                    }

                    Row {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8

                        // Identify button (flashes monitor name badges on every screen)
                        Rectangle {
                            id: idBtn
                            readonly property bool focused: dispWin.focusField === "identify"
                            width: 74; height: 26; radius: 13
                            color: idBtnMa.containsMouse || idBtn.focused ? dispScope.theme.buttonHover : dispScope.theme.buttonBg
                            border.width: idBtn.focused ? 2 : (dispScope.displays.identifyActive ? 1 : 0)
                            border.color: dispScope.theme.accent
                            Text {
                                anchors.centerIn: parent
                                text: "󰋼 Identify"
                                font.family: dispScope.theme.fontFamily
                                font.pixelSize: 11
                                color: dispScope.displays.identifyActive || idBtn.focused ? dispScope.theme.accent : dispScope.theme.text
                            }
                            MouseArea {
                                id: idBtnMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: { dispWin.focusField = "identify"; dispScope.displays.flashIdentify(); }
                            }
                        }

                        // Refresh button
                        Rectangle {
                            width: 26; height: 26; radius: 13
                            color: refDispMa.containsMouse ? dispScope.theme.buttonHover : dispScope.theme.buttonBg
                            Text {
                                anchors.centerIn: parent
                                text: "󰑐"
                                font.family: dispScope.theme.monoFamily
                                font.pixelSize: 13
                                color: dispScope.displays.loading ? dispScope.theme.accent : dispScope.theme.text
                            }
                            MouseArea {
                                id: refDispMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: { dispWin.dirty = false; dispScope.displays.refresh(); }
                            }
                        }

                        // Close button
                        Rectangle {
                            width: 26; height: 26; radius: 13
                            color: closeDispMa.containsMouse ? dispScope.theme.buttonHover : dispScope.theme.buttonBg
                            Text {
                                anchors.centerIn: parent
                                text: "✕"
                                font.family: dispScope.theme.monoFamily
                                font.pixelSize: 10
                                color: dispScope.theme.text
                            }
                            MouseArea {
                                id: closeDispMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: dispScope.shell.closeOverlays()
                            }
                        }
                    }
                }

                // --- Quick Layout Presets Row (Tab-reachable: ←/→ choose, Enter apply) ---
                Row {
                    width: parent.width
                    spacing: 8

                    Repeater {
                        model: dispWin.layoutPresets
                        Rectangle {
                            id: presetChip
                            readonly property bool focused: dispWin.focusField === "presets" && index === dispWin.presetIdx
                            width: presetTxt.implicitWidth + 18
                            height: 26
                            radius: 12
                            color: presetChip.focused
                                ? dispScope.theme.accentFill
                                : (presetMa.containsMouse ? dispScope.theme.buttonHover : dispScope.theme.controlBg)
                            border.width: presetChip.focused ? 2 : 1
                            border.color: presetChip.focused
                                ? dispScope.theme.accent
                                : (dispWin.focusField === "presets" || presetMa.containsMouse ? dispScope.theme.accentBorder : dispScope.theme.rimBorder)
                            opacity: dispWin.draftMonitors.length < 2 ? 0.45 : 1.0

                            Text {
                                id: presetTxt
                                anchors.centerIn: parent
                                text: modelData.label
                                font.family: dispScope.theme.fontFamily
                                font.pixelSize: 11
                                color: presetChip.focused ? dispScope.theme.accentInk : dispScope.theme.secondary
                            }

                            MouseArea {
                                id: presetMa
                                anchors.fill: parent
                                enabled: dispWin.draftMonitors.length >= 2
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    dispWin.focusField = "presets";
                                    dispWin.presetIdx = index;
                                    dispWin.runPreset(modelData.fn);
                                }
                            }
                        }
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        leftPadding: 6
                        text: dispWin.focusField === "presets"
                            ? "←/→ pick preset · Enter apply"
                            : "Drag or use Tab + arrows · Double-click / m for Main"
                        font.family: dispScope.theme.fontFamily
                        font.pixelSize: 11
                        color: dispWin.focusField === "presets" ? dispScope.theme.accent : dispScope.theme.muted
                    }
                }

                // --- Interactive Visual Arrangement Canvas ---
                Rectangle {
                    id: arrangeCanvas
                    width: parent.width
                    height: 206
                    radius: dispScope.theme.tileRadius
                    color: dispScope.theme.controlBg
                    border.width: 1
                    border.color: dispScope.theme.rimBorder
                    clip: true

                    // Subtle coordinate grid lines
                    Canvas {
                        anchors.fill: parent
                        onPaint: {
                            const ctx = getContext("2d");
                            ctx.clearRect(0, 0, width, height);
                            ctx.strokeStyle = "rgba(216, 247, 255, 0.05)";
                            ctx.lineWidth = 1;
                            const step = 28;
                            for (let x = step; x < width; x += step) {
                                ctx.beginPath(); ctx.moveTo(x, 0); ctx.lineTo(x, height); ctx.stroke();
                            }
                            for (let y = step; y < height; y += step) {
                                ctx.beginPath(); ctx.moveTo(0, y); ctx.lineTo(width, y); ctx.stroke();
                            }
                        }
                    }

                    Repeater {
                        model: dispWin.draftMonitors

                        Rectangle {
                            id: monTile
                            readonly property var mon: modelData
                            readonly property var sz: dispWin.logicalSize(modelData)
                            readonly property bool isSel: index === dispWin.selectedIdx
                            readonly property bool isMain: modelData.name === dispWin.draftPrimary && !modelData.disabled
                            readonly property bool isMirror: !!(modelData.mirror && modelData.mirror.length > 0)
                            readonly property bool isDragging: dispWin.draggingMonIdx === index

                            x: Math.round(dispWin.canvasMetrics.offsetX + modelData.x * dispWin.canvasMetrics.scale)
                            y: Math.round(dispWin.canvasMetrics.offsetY + modelData.y * dispWin.canvasMetrics.scale)
                            width: Math.max(88, Math.round(sz.w * dispWin.canvasMetrics.scale))
                            height: Math.max(58, Math.round(sz.h * dispWin.canvasMetrics.scale))
                            z: isDragging ? 20 : (isSel ? 10 : (isMain ? 5 : 1))
                            radius: 12
                            opacity: modelData.disabled ? 0.42 : 1.0
                            color: isSel
                                ? dispScope.theme.selectedTop
                                : isMain ? dispScope.theme.tileTop : dispScope.theme.glassTop
                            border.width: isSel ? 2 : 1.5
                            border.color: isSel
                                ? dispScope.theme.accent
                                : isMain ? dispScope.theme.accentBorder : dispScope.theme.rimBorder

                            // macOS-style mini top bar strip indicating the Main Display
                            Rectangle {
                                visible: monTile.isMain
                                anchors.top: parent.top
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.margins: 4
                                height: 6
                                radius: 3
                                color: dispScope.theme.accent
                                opacity: 0.85
                            }

                            Column {
                                anchors.centerIn: parent
                                anchors.verticalCenterOffset: monTile.isMain ? 3 : 0
                                spacing: 2

                                Row {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    spacing: 5
                                    Text {
                                        text: monTile.mon.name
                                        font.family: dispScope.theme.monoFamily
                                        font.pixelSize: 13
                                        font.bold: true
                                        color: dispScope.theme.text
                                    }
                                    Text {
                                        visible: monTile.isMain
                                        text: "★"
                                        font.pixelSize: 12
                                        color: dispScope.theme.accent
                                    }
                                }

                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: monTile.mon.disabled
                                        ? "DISABLED"
                                        : (monTile.isMirror
                                            ? ("󰍺 Mirror " + monTile.mon.mirror)
                                            : (monTile.sz.w + "×" + monTile.sz.h + " @" + monTile.mon.scale + "x"))
                                    font.family: dispScope.theme.monoFamily
                                    font.pixelSize: 10
                                    color: monTile.mon.disabled
                                        ? dispScope.theme.red
                                        : monTile.isMirror ? dispScope.theme.purple : dispScope.theme.secondary
                                }

                                Text {
                                    visible: !monTile.mon.disabled && !monTile.isMirror
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: monTile.mon.x + ", " + monTile.mon.y
                                    font.family: dispScope.theme.monoFamily
                                    font.pixelSize: 9
                                    color: dispScope.theme.muted
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: monTile.isDragging ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                                onPressed: mouse => {
                                    dispWin.selectedIdx = index;
                                    const pt = mapToItem(arrangeCanvas, mouse.x, mouse.y);
                                    dispWin.draggingMonIdx = index;
                                    dispWin.dragMonStartX = monTile.mon.x;
                                    dispWin.dragMonStartY = monTile.mon.y;
                                    dispWin.dragPtrStartX = pt.x;
                                    dispWin.dragPtrStartY = pt.y;
                                }
                                onPositionChanged: mouse => {
                                    if (!pressed || dispWin.draggingMonIdx !== index || monTile.mon.disabled) return;
                                    const pt = mapToItem(arrangeCanvas, mouse.x, mouse.y);
                                    const sc = Math.max(0.01, dispWin.canvasMetrics.scale);
                                    const rawX = dispWin.dragMonStartX + (pt.x - dispWin.dragPtrStartX) / sc;
                                    const rawY = dispWin.dragMonStartY + (pt.y - dispWin.dragPtrStartY) / sc;
                                    const snapped = dispWin.snapPosition(index, rawX, rawY);
                                    dispWin.updateMon(index, { x: snapped.x, y: snapped.y, mirror: "" });
                                }
                                onReleased: dispWin.draggingMonIdx = -1
                                onDoubleClicked: dispWin.setMainMonitor(monTile.mon.name)
                            }
                        }
                    }
                }

                // --- Monitor Selector Tabs (Tab-reachable: ←/→ or 1–9 / [/]) ---
                Row {
                    width: parent.width
                    spacing: 8

                    Repeater {
                        model: dispWin.draftMonitors
                        Rectangle {
                            id: monTab
                            readonly property bool isSel: index === dispWin.selectedIdx
                            readonly property bool isMain: modelData.name === dispWin.draftPrimary && !modelData.disabled
                            readonly property bool focused: dispWin.focusField === "monitor" && monTab.isSel
                            width: Math.min(260, monTabRow.implicitWidth + 22)
                            height: 30
                            radius: 13
                            color: monTab.isSel ? dispScope.theme.accentFill : (monTabMa.containsMouse ? dispScope.theme.buttonHover : dispScope.theme.controlBg)
                            border.width: monTab.focused ? 2 : 1
                            border.color: monTab.focused
                                ? dispScope.theme.accent
                                : (monTab.isSel ? dispScope.theme.accentBorder : (dispWin.focusField === "monitor" ? dispScope.theme.accentBorder : dispScope.theme.rimBorder))

                            Row {
                                id: monTabRow
                                anchors.centerIn: parent
                                spacing: 6
                                Text {
                                    text: String(index + 1)
                                    font.family: dispScope.theme.monoFamily
                                    font.pixelSize: 10
                                    color: dispScope.theme.muted
                                }
                                Text {
                                    text: modelData.name + (monTab.isMain ? " ★" : "")
                                    font.family: dispScope.theme.monoFamily
                                    font.pixelSize: 12
                                    font.bold: monTab.isSel
                                    color: monTab.isSel ? dispScope.theme.accentInk : dispScope.theme.text
                                }
                                Text {
                                    text: modelData.model || ""
                                    elide: Text.ElideRight
                                    font.family: dispScope.theme.fontFamily
                                    font.pixelSize: 11
                                    color: dispScope.theme.secondary
                                }
                            }

                            MouseArea {
                                id: monTabMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: { dispWin.focusField = "monitor"; dispWin.selectedIdx = index; }
                            }
                        }
                    }
                }

                // --- Selected Monitor Settings Inspector ---
                Rectangle {
                    visible: !!dispWin.currentMon
                    width: parent.width
                    height: inspCol.implicitHeight + 24
                    radius: dispScope.theme.tileRadius
                    color: dispScope.theme.controlBg
                    border.width: 1
                    border.color: dispScope.theme.rimBorder

                    Column {
                        id: inspCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 12
                        spacing: 10

                        // Row 1: Primary Display + Enabled Toggle + Quick Position Snap
                        Row {
                            width: parent.width
                            spacing: 10

                            // Main Display Button
                            Rectangle {
                                id: mainBtn
                                readonly property bool isMain: dispWin.currentMon && dispWin.currentMon.name === dispWin.draftPrimary && !dispWin.currentMon.disabled
                                readonly property bool focused: dispWin.focusField === "main"
                                width: 172; height: 32; radius: 12
                                color: mainBtn.isMain
                                    ? dispScope.theme.accentFill
                                    : (mainBtnMa.containsMouse || mainBtn.focused ? dispScope.theme.buttonHover : dispScope.theme.buttonBg)
                                border.width: mainBtn.focused ? 2 : 1
                                border.color: (mainBtn.focused || mainBtn.isMain) ? dispScope.theme.accent : dispScope.theme.rimBorder

                                Text {
                                    anchors.centerIn: parent
                                    text: mainBtn.isMain ? "★ Main Display" : "☆ Set as Main Display"
                                    font.family: dispScope.theme.fontFamily
                                    font.pixelSize: 12
                                    font.weight: mainBtn.isMain ? Font.DemiBold : Font.Normal
                                    color: mainBtn.isMain ? dispScope.theme.accentInk : dispScope.theme.text
                                }
                                MouseArea {
                                    id: mainBtnMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: { dispWin.focusField = "main"; if (dispWin.currentMon) dispWin.setMainMonitor(dispWin.currentMon.name); }
                                }
                            }

                            // Enable / Disable Toggle
                            Rectangle {
                                id: enBtn
                                readonly property bool isOn: dispWin.currentMon && !dispWin.currentMon.disabled
                                readonly property bool lockedOn: enBtn.isOn && dispWin.enabledCount <= 1
                                readonly property bool focused: dispWin.focusField === "enabled"
                                width: 104; height: 32; radius: 12
                                opacity: enBtn.lockedOn ? 0.55 : 1.0
                                color: enBtn.isOn
                                    ? (enBtnMa.containsMouse || enBtn.focused ? dispScope.theme.buttonHover : dispScope.theme.buttonBg)
                                    : dispScope.theme.powerFill
                                border.width: enBtn.focused ? 2 : 1
                                border.color: enBtn.focused ? dispScope.theme.accent : (enBtn.isOn ? dispScope.theme.rimBorder : dispScope.theme.red)

                                Text {
                                    anchors.centerIn: parent
                                    text: enBtn.isOn ? "● Enabled" : "○ Disabled"
                                    font.family: dispScope.theme.fontFamily
                                    font.pixelSize: 12
                                    color: enBtn.isOn ? dispScope.theme.green : dispScope.theme.red
                                }
                                MouseArea {
                                    id: enBtnMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: { dispWin.focusField = "enabled"; dispWin.toggleMonEnabled(dispWin.selectedIdx); }
                                }
                            }

                            // Quick Position Snap Buttons (Left / Above / Below / Right)
                            Row {
                                visible: dispWin.draftMonitors.length > 1 && dispWin.currentMon && !dispWin.currentMon.disabled
                                spacing: 6

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "PLACE:"
                                    font.family: dispScope.theme.monoFamily
                                    font.pixelSize: 10
                                    color: dispWin.focusField === "position" ? dispScope.theme.accent : dispScope.theme.muted
                                }

                                Repeater {
                                    model: [
                                        { dir: "left",  lbl: "← Left" },
                                        { dir: "up",    lbl: "↑ Above" },
                                        { dir: "down",  lbl: "↓ Below" },
                                        { dir: "right", lbl: "→ Right" },
                                    ]
                                    Rectangle {
                                        width: posLbl.implicitWidth + 16; height: 32; radius: 11
                                        color: posBtnMa.containsMouse ? dispScope.theme.buttonHover : dispScope.theme.buttonBg
                                        border.width: dispWin.focusField === "position" ? 1.5 : 1
                                        border.color: dispWin.focusField === "position" ? dispScope.theme.accent : dispScope.theme.rimBorder
                                        Text {
                                            id: posLbl; anchors.centerIn: parent; text: modelData.lbl
                                            font.family: dispScope.theme.fontFamily; font.pixelSize: 11; color: dispScope.theme.text
                                        }
                                        MouseArea {
                                            id: posBtnMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: { dispWin.focusField = "position"; dispWin.placeSelectedRelative(modelData.dir); }
                                        }
                                    }
                                }
                            }
                        }

                        // Row 2: Resolution & Scale
                        Row {
                            visible: dispWin.currentMon && !dispWin.currentMon.disabled
                            width: parent.width
                            spacing: 14

                            // Resolution / Refresh Rate cycler
                            Row {
                                spacing: 6
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "MODE:"
                                    font.family: dispScope.theme.monoFamily
                                    font.pixelSize: 10
                                    color: dispWin.focusField === "mode" ? dispScope.theme.accent : dispScope.theme.muted
                                }

                                Rectangle {
                                    width: 242; height: 30; radius: 11
                                    color: dispScope.theme.buttonBg
                                    border.width: dispWin.focusField === "mode" ? 2 : 1
                                    border.color: dispWin.focusField === "mode" ? dispScope.theme.accent : dispScope.theme.rimBorder

                                    Rectangle {
                                        anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; anchors.leftMargin: 3
                                        width: 24; height: 24; radius: 8
                                        color: mPrevMa.containsMouse ? dispScope.theme.buttonHover : "transparent"
                                        Text { anchors.centerIn: parent; text: "‹"; font.pixelSize: 15; color: dispScope.theme.secondary }
                                        MouseArea {
                                            id: mPrevMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: { dispWin.focusField = "mode"; dispWin.stepMode(-1); }
                                        }
                                    }

                                    Text {
                                        anchors.centerIn: parent
                                        text: dispWin.currentMon ? dispWin.currentMon.mode : ""
                                        font.family: dispScope.theme.monoFamily
                                        font.pixelSize: 11
                                        color: dispScope.theme.text
                                    }

                                    Rectangle {
                                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; anchors.rightMargin: 3
                                        width: 24; height: 24; radius: 8
                                        color: mNextMa.containsMouse ? dispScope.theme.buttonHover : "transparent"
                                        Text { anchors.centerIn: parent; text: "›"; font.pixelSize: 15; color: dispScope.theme.secondary }
                                        MouseArea {
                                            id: mNextMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: { dispWin.focusField = "mode"; dispWin.stepMode(1); }
                                        }
                                    }
                                }
                            }

                            // Scale chips
                            Row {
                                spacing: 6
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "SCALE:"
                                    font.family: dispScope.theme.monoFamily
                                    font.pixelSize: 10
                                    color: dispWin.focusField === "scale" ? dispScope.theme.accent : dispScope.theme.muted
                                }

                                Repeater {
                                    model: dispWin.scalePresets
                                    Rectangle {
                                        id: scChip
                                        readonly property bool active: dispWin.currentMon && Math.abs(Number(dispWin.currentMon.scale) - modelData) < 0.05
                                        width: 48; height: 30; radius: 10
                                        color: scChip.active ? dispScope.theme.accentFill : dispScope.theme.buttonBg
                                        border.width: (dispWin.focusField === "scale" && scChip.active) ? 2 : 1
                                        border.color: scChip.active
                                            ? dispScope.theme.accent
                                            : (dispWin.focusField === "scale" ? dispScope.theme.accentBorder : dispScope.theme.rimBorder)
                                        Text {
                                            anchors.centerIn: parent
                                            text: (modelData === 1.667 ? "1.67" : modelData.toFixed(modelData % 1 === 0 ? 0 : 2).replace(/0$/, "")) + "×"
                                            font.family: dispScope.theme.monoFamily
                                            font.pixelSize: 11
                                            color: scChip.active ? dispScope.theme.accentInk : dispScope.theme.secondary
                                        }
                                        MouseArea {
                                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                            onClicked: { dispWin.focusField = "scale"; dispWin.updateMon(dispWin.selectedIdx, { scale: modelData }); }
                                        }
                                    }
                                }
                            }
                        }

                        // Row 3: Rotation & Mirror
                        Row {
                            visible: dispWin.currentMon && !dispWin.currentMon.disabled
                            width: parent.width
                            spacing: 14

                            // Rotation chips
                            Row {
                                spacing: 6
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "ROTATE:"
                                    font.family: dispScope.theme.monoFamily
                                    font.pixelSize: 10
                                    color: dispWin.focusField === "transform" ? dispScope.theme.accent : dispScope.theme.muted
                                }

                                Repeater {
                                    model: dispWin.transformLabels
                                    Rectangle {
                                        id: rotChip
                                        readonly property bool active: dispWin.currentMon && (Number(dispWin.currentMon.transform) % 4) === index
                                        width: 46; height: 28; radius: 10
                                        color: rotChip.active ? dispScope.theme.accentFill : dispScope.theme.buttonBg
                                        border.width: (dispWin.focusField === "transform" && rotChip.active) ? 2 : 1
                                        border.color: rotChip.active
                                            ? dispScope.theme.accent
                                            : (dispWin.focusField === "transform" ? dispScope.theme.accentBorder : dispScope.theme.rimBorder)
                                        Text {
                                            anchors.centerIn: parent
                                            text: modelData
                                            font.family: dispScope.theme.monoFamily
                                            font.pixelSize: 11
                                            color: rotChip.active ? dispScope.theme.accentInk : dispScope.theme.secondary
                                        }
                                        MouseArea {
                                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                            onClicked: { dispWin.focusField = "transform"; dispWin.updateMon(dispWin.selectedIdx, { transform: index }); }
                                        }
                                    }
                                }
                            }

                            // Extend / Mirror selector
                            Row {
                                visible: dispWin.mirrorTargets.length > 1
                                spacing: 6
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "OUTPUT:"
                                    font.family: dispScope.theme.monoFamily
                                    font.pixelSize: 10
                                    color: dispWin.focusField === "mirror" ? dispScope.theme.accent : dispScope.theme.muted
                                }

                                Repeater {
                                    model: dispWin.mirrorTargets
                                    Rectangle {
                                        id: mirChip
                                        readonly property bool active: dispWin.currentMon && (dispWin.currentMon.mirror || "") === modelData.id
                                        width: mirTxt.implicitWidth + 18; height: 28; radius: 10
                                        color: mirChip.active ? dispScope.theme.selectedTop : dispScope.theme.buttonBg
                                        border.width: (dispWin.focusField === "mirror" && mirChip.active) ? 2 : 1
                                        border.color: mirChip.active
                                            ? dispScope.theme.accent
                                            : (dispWin.focusField === "mirror" ? dispScope.theme.accentBorder : dispScope.theme.rimBorder)
                                        Text {
                                            id: mirTxt; anchors.centerIn: parent; text: modelData.label
                                            font.family: dispScope.theme.fontFamily; font.pixelSize: 11
                                            color: mirChip.active ? dispScope.theme.accentInk : dispScope.theme.secondary
                                        }
                                        MouseArea {
                                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                dispWin.focusField = "mirror";
                                                dispWin.updateMon(dispWin.selectedIdx, { mirror: modelData.id });
                                                if (modelData.id && dispWin.draftPrimary === dispWin.currentMon.name) {
                                                    dispWin.draftPrimary = modelData.id;
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Error banner (if any)
                Text {
                    visible: dispScope.displays.errorText.length > 0
                    width: parent.width
                    wrapMode: Text.Wrap
                    font.family: dispScope.theme.fontFamily
                    font.pixelSize: 12
                    color: dispScope.theme.red
                    text: dispScope.displays.errorText
                }

                // --- Bottom Action & Shortcuts Bar ---
                Item {
                    width: parent.width
                    height: 32

                    Text {
                        anchors.left: parent.left
                        anchors.right: bottomBtns.left
                        anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        elide: Text.ElideRight
                        font.family: dispScope.theme.monoFamily
                        font.pixelSize: 10
                        color: dispScope.theme.muted
                        text: {
                            if (dispWin.focusField === "presets")
                                return "Tab/Shift+Tab next/prev  ·  ←/→ select preset  ·  Enter/Space apply preset  ·  Ctrl+Enter Apply";
                            if (dispWin.focusField === "monitor")
                                return "Tab/Shift+Tab next/prev  ·  ←/→ switch display (or 1-9)  ·  Shift+arrows nudge  ·  m Main  ·  Ctrl+Enter Apply";
                            if (dispWin.focusField === "position")
                                return "Tab/Shift+Tab next/prev  ·  ←/↑/↓/→ snap relative  ·  Shift+arrows fine nudge  ·  a edge-snap  ·  Ctrl+Enter Apply";
                            return "Tab/Shift+Tab next/prev  ·  ←/→ adjust  ·  Space/Enter toggle  ·  m Main  ·  i Identify  ·  Ctrl+Enter Apply";
                        }
                    }

                    Row {
                        id: bottomBtns
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8

                        Rectangle {
                            id: revBtn
                            readonly property bool focused: dispWin.focusField === "revert"
                            width: 72; height: 32; radius: 12
                            color: revMa.containsMouse || revBtn.focused ? dispScope.theme.buttonHover : dispScope.theme.buttonBg
                            border.width: revBtn.focused ? 2 : 0
                            border.color: dispScope.theme.accent
                            opacity: dispWin.dirty ? 1.0 : 0.55
                            Text {
                                anchors.centerIn: parent
                                text: "Revert"
                                font.family: dispScope.theme.fontFamily
                                font.pixelSize: 12
                                color: dispScope.theme.secondary
                            }
                            MouseArea {
                                id: revMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: dispWin.syncFromLive()
                            }
                        }

                        Rectangle {
                            id: applyBtn
                            readonly property bool focused: dispWin.focusField === "apply"
                            width: 118; height: 32; radius: 12
                            color: applyMa.containsMouse || applyBtn.focused
                                ? dispScope.theme.accentFillHover
                                : (dispWin.dirty ? dispScope.theme.accentFill : dispScope.theme.buttonBg)
                            border.width: applyBtn.focused ? 2 : 1
                            border.color: (dispWin.dirty || applyBtn.focused) ? dispScope.theme.accent : dispScope.theme.rimBorder
                            Text {
                                anchors.centerIn: parent
                                text: dispScope.displays.applying ? "Applying..." : "Apply Layout"
                                font.family: dispScope.theme.fontFamily
                                font.pixelSize: 12
                                font.weight: Font.Medium
                                color: (dispWin.dirty || applyBtn.focused) ? dispScope.theme.accentInk : dispScope.theme.text
                            }
                            MouseArea {
                                id: applyMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: dispWin.applyNow()
                            }
                        }
                    }
                }
            }
        }
    }
}
