// Raycast "My Schedule"-style Google Calendar overlay integrated into Quickshell.
// 100% keyboard-navigable: Tab/Shift+Tab switches panes (Agenda / Month / Calendars)
// and cycles every field in Quick Create; Vim j/k/h/l + arrows work throughout.
import QtQuick
import Quickshell
import Quickshell.Wayland
import "../components"

PanelWindow {
    id: calWin

    required property var shell
    required property var theme
    required property var cal

    screen: shell.activeScreen
    visible: shell.activeOverlay === "calendar"

    anchors { top: true; bottom: true; left: true; right: true }

    color: "transparent"
    WlrLayershell.namespace: "darkrader-calendar"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    property string query: ""
    property bool searchMode: false
    property bool createMode: false
    property string focusPane: "agenda" // "agenda" | "month" | "calendars"
    property string selectedDateKey: "" // "" = upcoming from today; "YYYY-MM-DD" = filter to that day
    property string focusedDayKey: ""   // keyboard cursor inside mini month
    property int viewYear: new Date().getFullYear()
    property int viewMonth: new Date().getMonth() // 0..11
    property int selectedIndex: 0
    property int calCursorIndex: 0

    // Quick Create form fields & keyboard focus cursor
    property string createFocusField: "title" // "title"|"date"|"start"|"allDay"|"meet"|"duration"|"calendar"|"cancel"|"submit"
    property string draftTitle: ""
    property string draftDate: ""
    property string draftStart: ""
    property int draftDuration: 60
    property bool draftAllDay: false
    property bool draftMeet: false
    property string draftCalendarId: ""
    property string createError: ""

    // Drag / keyboard card placement
    property bool dragged: false
    property bool dragActive: false
    property real cardX: 0
    property real cardY: 64
    property real dragGrabX: 0
    property real dragGrabY: 0

    Region { id: cardMask; item: calCard }
    Region { id: fullMask; item: calWin.contentItem }
    mask: Region { regions: !calWin.visible ? [] : (calWin.dragged && !calWin.dragActive) ? [cardMask] : [fullMask] }

    readonly property var monthNames: [
        "January", "February", "March", "April", "May", "June",
        "July", "August", "September", "October", "November", "December"
    ]
    readonly property var shortDayNames: ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
    readonly property var shortMonthNames: ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
    readonly property var durationOptions: [
        { label: "15m", mins: 15 },
        { label: "30m", mins: 30 },
        { label: "45m", mins: 45 },
        { label: "1h",  mins: 60 },
        { label: "2h",  mins: 120 },
    ]

    function pad2(n) { return String(n).padStart(2, "0"); }

    function dateKeyFromParts(y, m, d) {
        return y + "-" + pad2(m + 1) + "-" + pad2(d);
    }

    function parseDateKey(key) {
        const parts = (key || "").split("-");
        if (parts.length !== 3) return new Date();
        return new Date(Number(parts[0]), Number(parts[1]) - 1, Number(parts[2]));
    }

    function formatDayHeader(key) {
        const today = cal.todayKey;
        const d = parseDateKey(key);
        const t = parseDateKey(today);
        const diffDays = Math.round((d.getTime() - t.getTime()) / 86400000);
        const label = shortDayNames[d.getDay()] + ", " + shortMonthNames[d.getMonth()] + " " + d.getDate();
        if (diffDays === 0) return "Today  ·  " + label;
        if (diffDays === 1) return "Tomorrow  ·  " + label;
        if (diffDays === -1) return "Yesterday  ·  " + label;
        return label;
    }

    function shiftMonth(delta) {
        let m = viewMonth + delta;
        let y = viewYear;
        while (m < 0) { m += 12; y -= 1; }
        while (m > 11) { m -= 12; y += 1; }
        viewMonth = m;
        viewYear = y;
        if (focusPane === "month") {
            const cur = parseDateKey(focusedDayKey || cal.todayKey);
            const maxDay = new Date(y, m + 1, 0).getDate();
            focusedDayKey = dateKeyFromParts(y, m, Math.min(cur.getDate(), maxDay));
        }
    }

    function moveFocusedDay(deltaDays) {
        const base = parseDateKey(focusedDayKey || selectedDateKey || cal.todayKey);
        base.setDate(base.getDate() + deltaDays);
        viewYear = base.getFullYear();
        viewMonth = base.getMonth();
        focusedDayKey = dateKeyFromParts(viewYear, viewMonth, base.getDate());
    }

    function nudgeDraftDate(deltaDays) {
        const base = parseDateKey(draftDate || cal.todayKey);
        base.setDate(base.getDate() + deltaDays);
        draftDate = dateKeyFromParts(base.getFullYear(), base.getMonth(), base.getDate());
        viewYear = base.getFullYear();
        viewMonth = base.getMonth();
        focusedDayKey = draftDate;
    }

    function nudgeDraftTime(deltaMins) {
        const parts = (draftStart || "09:00").split(":");
        let total = (Number(parts[0]) || 0) * 60 + (Number(parts[1]) || 0) + deltaMins;
        total = ((total % 1440) + 1440) % 1440;
        draftStart = pad2(Math.floor(total / 60)) + ":" + pad2(total % 60);
    }

    function cyclePane(delta) {
        const panes = ["agenda", "month", "calendars"];
        const idx = panes.indexOf(focusPane);
        const next = panes[(idx < 0 ? 0 : idx + delta + panes.length) % panes.length];
        focusPane = next;
        searchMode = false;
        if (next === "month" && !focusedDayKey) {
            focusedDayKey = selectedDateKey || cal.todayKey;
        }
        if (next === "calendars") {
            if (calCursorIndex < 0 || calCursorIndex >= cal.calendars.length) calCursorIndex = 0;
            calListView.positionViewAtIndex(calCursorIndex, ListView.Contain);
        }
        calKeyScope.forceActiveFocus();
    }

    function stepCalendarCursor(delta) {
        const n = cal.calendars.length;
        if (n <= 0) return;
        calCursorIndex = (calCursorIndex + delta + n) % n;
        calListView.positionViewAtIndex(calCursorIndex, ListView.Contain);
    }

    function enableAllCalendars() {
        cal.hiddenCalendarIds = ({});
    }

    function jumpToday() {
        const now = new Date();
        viewYear = now.getFullYear();
        viewMonth = now.getMonth();
        selectedDateKey = "";
        focusedDayKey = cal.todayKey;
        query = "";
        selectFirstEvent();
    }

    // --- Quick Create field cycling (Tab / Shift+Tab) ---
    function activeCreateFields() {
        const fields = ["title", "date"];
        if (!draftAllDay) fields.push("start");
        fields.push("allDay", "meet");
        if (!draftAllDay) fields.push("duration");
        if (writableCalendars.length > 0) fields.push("calendar");
        fields.push("cancel", "submit");
        return fields;
    }

    function focusCreateField(field) {
        createFocusField = field;
        if (field === "title") titleInput.forceActiveFocus();
        else if (field === "date") dateInput.forceActiveFocus();
        else if (field === "start") timeInput.forceActiveFocus();
        else createKeyScope.forceActiveFocus();
    }

    function stepCreateField(delta) {
        const fields = activeCreateFields();
        const idx = fields.indexOf(createFocusField);
        const next = fields[(idx < 0 ? 0 : idx + delta + fields.length) % fields.length];
        focusCreateField(next);
    }

    function stepDuration(delta) {
        const opts = durationOptions;
        let idx = opts.findIndex(o => o.mins === draftDuration);
        if (idx < 0) idx = 3;
        idx = (idx + delta + opts.length) % opts.length;
        draftDuration = opts[idx].mins;
    }

    function stepDraftCalendar(delta) {
        const cals = writableCalendars.slice(0, 6);
        if (cals.length <= 0) return;
        let idx = cals.findIndex(c => c.id === draftCalendarId);
        if (idx < 0) idx = 0;
        idx = (idx + delta + cals.length) % cals.length;
        draftCalendarId = cals[idx].id;
    }

    function openCreateForm() {
        const now = new Date();
        const rounded = new Date(now.getTime());
        const mins = rounded.getMinutes();
        if (mins < 30) {
            rounded.setMinutes(30, 0, 0);
        } else {
            rounded.setHours(rounded.getHours() + 1, 0, 0, 0);
        }
        draftTitle = "";
        draftDate = (focusPane === "month" && focusedDayKey) ? focusedDayKey : (selectedDateKey || cal.todayKey);
        draftStart = pad2(rounded.getHours()) + ":" + pad2(rounded.getMinutes());
        draftDuration = 60;
        draftAllDay = false;
        draftMeet = false;
        createError = "";
        let primaryId = "primary";
        for (let i = 0; i < cal.calendars.length; i++) {
            if (cal.calendars[i].writable && cal.calendars[i].primary) {
                primaryId = cal.calendars[i].id;
                break;
            }
        }
        if (primaryId === "primary") {
            for (let i = 0; i < cal.calendars.length; i++) {
                if (cal.calendars[i].writable) { primaryId = cal.calendars[i].id; break; }
            }
        }
        draftCalendarId = primaryId;
        createMode = true;
        searchMode = false;
        focusCreateField("title");
    }

    function closeCreateForm() {
        createMode = false;
        createError = "";
        calKeyScope.forceActiveFocus();
    }

    function submitCreate() {
        const t = draftTitle.trim();
        if (!t) {
            createError = "Please enter an event title";
            focusCreateField("title");
            return;
        }
        if (!/^\d{4}-\d{2}-\d{2}$/.test(draftDate.trim())) {
            createError = "Date must be YYYY-MM-DD";
            focusCreateField("date");
            return;
        }
        if (!draftAllDay && !/^\d{1,2}:\d{2}$/.test(draftStart.trim())) {
            createError = "Time must be HH:MM (24-hour)";
            focusCreateField("start");
            return;
        }
        createError = "";
        cal.createEvent({
            title: t,
            date: draftDate.trim(),
            start: draftStart.trim(),
            duration: draftDuration,
            allDay: draftAllDay,
            meet: draftMeet,
            calendarId: draftCalendarId,
        }, res => {
            if (res && res.ok) {
                calWin.createMode = false;
                calKeyScope.forceActiveFocus();
            } else {
                calWin.createError = (res && res.error) ? res.error : "Failed to create event";
            }
        });
    }

    // Map of dateKey -> up to 3 distinct calendar colors for mini-month dots
    readonly property var dayDotsMap: {
        const map = {};
        const evs = cal.visibleEvents;
        for (let i = 0; i < evs.length; i++) {
            const ev = evs[i];
            const keys = ev.dateKeys && ev.dateKeys.length ? ev.dateKeys : [ev.dateKey];
            for (let k = 0; k < keys.length; k++) {
                const dk = keys[k];
                if (!map[dk]) map[dk] = [];
                if (map[dk].length < 3 && map[dk].indexOf(ev.color) < 0) {
                    map[dk].push(ev.color);
                }
            }
        }
        return map;
    }

    // 42-cell grid (Monday-first) for the mini month calendar
    readonly property var monthCells: {
        const first = new Date(viewYear, viewMonth, 1);
        const startDow = (first.getDay() + 6) % 7;
        const daysInMonth = new Date(viewYear, viewMonth + 1, 0).getDate();
        const prevMonthDays = new Date(viewYear, viewMonth, 0).getDate();
        const cells = [];
        for (let i = 0; i < 42; i++) {
            let y = viewYear;
            let m = viewMonth;
            let d = i - startDow + 1;
            let inMonth = true;
            if (d < 1) {
                inMonth = false;
                m -= 1;
                if (m < 0) { m = 11; y -= 1; }
                d = prevMonthDays + d;
            } else if (d > daysInMonth) {
                inMonth = false;
                d = d - daysInMonth;
                m += 1;
                if (m > 11) { m = 0; y += 1; }
            }
            const key = dateKeyFromParts(y, m, d);
            cells.push({
                day: d,
                key: key,
                inMonth: inMonth,
                isToday: key === cal.todayKey,
                dots: dayDotsMap[key] || [],
            });
        }
        return cells;
    }

    // Flat agenda model interleaving day header rows and event rows
    readonly property var agendaRows: {
        const q = query.trim().toLowerCase();
        const filterDay = selectedDateKey;
        const today = cal.todayKey;
        const now = cal.nowEpoch;
        const evs = cal.visibleEvents;

        const grouped = {};
        const dayOrder = [];

        for (let i = 0; i < evs.length; i++) {
            const ev = evs[i];
            if (q) {
                const hay = (ev.title + " " + ev.calendarName + " " + ev.location + " " + ev.meetLabel).toLowerCase();
                if (hay.indexOf(q) < 0) continue;
            }

            if (filterDay) {
                const keys = ev.dateKeys && ev.dateKeys.length ? ev.dateKeys : [ev.dateKey];
                if (keys.indexOf(filterDay) < 0) continue;
                if (!grouped[filterDay]) { grouped[filterDay] = []; dayOrder.push(filterDay); }
                grouped[filterDay].push(ev);
            } else {
                if (!ev.allDay && ev.endEpoch <= now && ev.dateKey <= today) continue;
                let bucket = ev.dateKey;
                if (bucket < today) {
                    const keys = ev.dateKeys && ev.dateKeys.length ? ev.dateKeys : [ev.dateKey];
                    if (keys.indexOf(today) >= 0) bucket = today;
                    else continue;
                }
                if (!grouped[bucket]) { grouped[bucket] = []; dayOrder.push(bucket); }
                grouped[bucket].push(ev);
            }
        }

        dayOrder.sort();
        const rows = [];
        for (let d = 0; d < dayOrder.length; d++) {
            const dk = dayOrder[d];
            rows.push({ kind: "header", dateKey: dk, label: formatDayHeader(dk), count: grouped[dk].length });
            const list = grouped[dk];
            for (let j = 0; j < list.length; j++) {
                rows.push({ kind: "event", event: list[j], dateKey: dk });
            }
        }
        return rows;
    }

    readonly property var writableCalendars: {
        const out = [];
        for (let i = 0; i < cal.calendars.length; i++) {
            if (cal.calendars[i].writable) out.push(cal.calendars[i]);
        }
        return out;
    }

    function selectFirstEvent() {
        for (let i = 0; i < agendaRows.length; i++) {
            if (agendaRows[i].kind === "event") {
                selectedIndex = i;
                agendaList.positionViewAtBeginning();
                return;
            }
        }
        selectedIndex = -1;
    }

    function stepEvent(delta) {
        const n = agendaRows.length;
        if (n === 0) { selectedIndex = -1; return; }
        let idx = selectedIndex;
        if (idx < 0 || idx >= n) idx = delta > 0 ? -1 : n;
        for (let tries = 0; tries < n; tries++) {
            idx += delta;
            if (idx < 0 || idx >= n) return;
            if (agendaRows[idx].kind === "event") {
                selectedIndex = idx;
                agendaList.positionViewAtIndex(idx, ListView.Contain);
                return;
            }
        }
    }

    function currentEvent() {
        if (selectedIndex >= 0 && selectedIndex < agendaRows.length && agendaRows[selectedIndex].kind === "event") {
            return agendaRows[selectedIndex].event;
        }
        return null;
    }

    function openUrl(url) {
        if (!url) return;
        shell.runCommand(["xdg-open", url]);
        shell.closeOverlays();
    }

    function activateEvent(ev, forceCalendar) {
        if (!ev) return;
        if (!forceCalendar && ev.meetUrl) openUrl(ev.meetUrl);
        else openUrl(ev.htmlLink || "https://calendar.google.com");
    }

    function copyEventLink(ev) {
        if (!ev) return;
        const url = ev.meetUrl || ev.htmlLink || "";
        if (!url) return;
        shell.copyText(url);
        shell.runCommand(["notify-send", "-a", "Google Calendar", "Link copied", ev.title]);
    }

    function nudgeCard(dx, dy) {
        if (!dragged) { cardX = calCard.x; cardY = calCard.y; }
        dragged = true;
        cardX = Math.max(12, Math.min(calWin.width - calCard.width - 12, cardX + dx));
        cardY = Math.max(12, Math.min(calWin.height - calCard.height - 12, cardY + dy));
    }

    onAgendaRowsChanged: {
        if (selectedIndex < 0 || selectedIndex >= agendaRows.length || agendaRows[selectedIndex].kind !== "event") {
            selectFirstEvent();
        }
    }

    onVisibleChanged: {
        if (visible) {
            dragged = false;
            dragActive = false;
            searchMode = false;
            createMode = false;
            focusPane = "agenda";
            query = "";
            selectedDateKey = "";
            const now = new Date();
            viewYear = now.getFullYear();
            viewMonth = now.getMonth();
            focusedDayKey = cal.todayKey;
            calCursorIndex = 0;
            cal.refresh();
            selectFirstEvent();
            calKeyScope.forceActiveFocus();
        }
    }

    Rectangle {
        anchors.fill: parent
        visible: !calWin.dragged
        color: calWin.theme.backdrop
        MouseArea {
            anchors.fill: parent
            onClicked: calWin.shell.closeOverlays()
        }
    }

    // === Keyboard Scope 1: Schedule Mode (Agenda / Mini Month / Calendars) ===
    Item {
        id: calKeyScope
        anchors.fill: parent
        focus: calWin.visible && !calWin.searchMode && !calWin.createMode

        Keys.onTabPressed: event => { calWin.cyclePane(1); event.accepted = true; }
        Keys.onBacktabPressed: event => { calWin.cyclePane(-1); event.accepted = true; }

        Keys.onEscapePressed: {
            if (calWin.focusPane !== "agenda") {
                calWin.focusPane = "agenda";
            } else if (calWin.selectedDateKey || calWin.query) {
                calWin.jumpToday();
            } else {
                calWin.shell.closeOverlays();
            }
        }

        Keys.onReturnPressed: event => {
            if (calWin.focusPane === "month") {
                const k = calWin.focusedDayKey || calWin.cal.todayKey;
                calWin.selectedDateKey = (calWin.selectedDateKey === k) ? "" : k;
            } else if (calWin.focusPane === "calendars") {
                const c = calWin.cal.calendars[calWin.calCursorIndex];
                if (c) calWin.cal.toggleCalendar(c.id);
            } else {
                calWin.activateEvent(calWin.currentEvent(), false);
            }
            event.accepted = true;
        }
        Keys.onEnterPressed: event => {
            if (calWin.focusPane === "month") {
                const k = calWin.focusedDayKey || calWin.cal.todayKey;
                calWin.selectedDateKey = (calWin.selectedDateKey === k) ? "" : k;
            } else if (calWin.focusPane === "calendars") {
                const c = calWin.cal.calendars[calWin.calCursorIndex];
                if (c) calWin.cal.toggleCalendar(c.id);
            } else {
                calWin.activateEvent(calWin.currentEvent(), false);
            }
            event.accepted = true;
        }

        Keys.onPressed: event => {
            const alt = !!(event.modifiers & Qt.AltModifier);
            const shift = !!(event.modifiers & Qt.ShiftModifier);
            if (alt) {
                const step = shift ? 16 : 48;
                if (event.key === Qt.Key_Left || event.key === Qt.Key_H) { calWin.nudgeCard(-step, 0); event.accepted = true; return; }
                if (event.key === Qt.Key_Right || event.key === Qt.Key_L) { calWin.nudgeCard(step, 0); event.accepted = true; return; }
                if (event.key === Qt.Key_Up || event.key === Qt.Key_K) { calWin.nudgeCard(0, -step); event.accepted = true; return; }
                if (event.key === Qt.Key_Down || event.key === Qt.Key_J) { calWin.nudgeCard(0, step); event.accepted = true; return; }
                if (event.key === Qt.Key_0) { calWin.dragged = false; calWin.dragActive = false; event.accepted = true; return; }
            }

            if (event.key === Qt.Key_Tab) { calWin.cyclePane(shift ? -1 : 1); event.accepted = true; return; }
            if (event.key === Qt.Key_Backtab) { calWin.cyclePane(-1); event.accepted = true; return; }

            // Global actions available from every pane
            if (event.key === Qt.Key_N) { calWin.openCreateForm(); event.accepted = true; return; }
            if (event.key === Qt.Key_T) { calWin.jumpToday(); event.accepted = true; return; }
            if (event.key === Qt.Key_R) { calWin.cal.refresh(); event.accepted = true; return; }
            if (event.key === Qt.Key_BracketLeft || event.key === Qt.Key_PageUp) { calWin.shiftMonth(-1); event.accepted = true; return; }
            if (event.key === Qt.Key_BracketRight || event.key === Qt.Key_PageDown) { calWin.shiftMonth(1); event.accepted = true; return; }
            if (event.key === Qt.Key_Slash) {
                calWin.focusPane = "agenda";
                calWin.searchMode = true;
                filterInput.forceActiveFocus();
                event.accepted = true;
                return;
            }

            // Pane-specific navigation
            if (calWin.focusPane === "month") {
                if (event.key === Qt.Key_Left || event.key === Qt.Key_H) { calWin.moveFocusedDay(-1); event.accepted = true; }
                else if (event.key === Qt.Key_Right || event.key === Qt.Key_L) { calWin.moveFocusedDay(1); event.accepted = true; }
                else if (event.key === Qt.Key_Up || event.key === Qt.Key_K) { calWin.moveFocusedDay(-7); event.accepted = true; }
                else if (event.key === Qt.Key_Down || event.key === Qt.Key_J) { calWin.moveFocusedDay(7); event.accepted = true; }
                else if (event.key === Qt.Key_Space) {
                    const k = calWin.focusedDayKey || calWin.cal.todayKey;
                    calWin.selectedDateKey = (calWin.selectedDateKey === k) ? "" : k;
                    event.accepted = true;
                }
            } else if (calWin.focusPane === "calendars") {
                if (event.key === Qt.Key_Down || event.key === Qt.Key_J) { calWin.stepCalendarCursor(1); event.accepted = true; }
                else if (event.key === Qt.Key_Up || event.key === Qt.Key_K) { calWin.stepCalendarCursor(-1); event.accepted = true; }
                else if (event.key === Qt.Key_Space) {
                    const c = calWin.cal.calendars[calWin.calCursorIndex];
                    if (c) calWin.cal.toggleCalendar(c.id);
                    event.accepted = true;
                } else if (event.key === Qt.Key_A) {
                    calWin.enableAllCalendars();
                    event.accepted = true;
                }
            } else {
                // Agenda pane
                if (event.key === Qt.Key_Down || event.key === Qt.Key_J) { calWin.stepEvent(1); event.accepted = true; }
                else if (event.key === Qt.Key_Up || event.key === Qt.Key_K) { calWin.stepEvent(-1); event.accepted = true; }
                else if (event.key === Qt.Key_O) { calWin.activateEvent(calWin.currentEvent(), true); event.accepted = true; }
                else if (event.key === Qt.Key_C || event.key === Qt.Key_Y) { calWin.copyEventLink(calWin.currentEvent()); event.accepted = true; }
            }
        }
    }

    // === Keyboard Scope 2: Create Event Non-Text Controls (chips & buttons) ===
    Item {
        id: createKeyScope
        anchors.fill: parent

        Keys.onTabPressed: event => { calWin.stepCreateField(1); event.accepted = true; }
        Keys.onBacktabPressed: event => { calWin.stepCreateField(-1); event.accepted = true; }
        Keys.onEscapePressed: event => { calWin.closeCreateForm(); event.accepted = true; }

        Keys.onPressed: event => {
            const ctrl = !!(event.modifiers & Qt.ControlModifier);
            const shift = !!(event.modifiers & Qt.ShiftModifier);
            if (ctrl && (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)) {
                calWin.submitCreate();
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_Tab) { calWin.stepCreateField(shift ? -1 : 1); event.accepted = true; return; }
            if (event.key === Qt.Key_Backtab) { calWin.stepCreateField(-1); event.accepted = true; return; }

            const f = calWin.createFocusField;
            const isActivate = (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter);

            if (f === "allDay") {
                if (isActivate) { calWin.draftAllDay = !calWin.draftAllDay; event.accepted = true; }
                else if (event.key === Qt.Key_Right || event.key === Qt.Key_L) { calWin.focusCreateField("meet"); event.accepted = true; }
            } else if (f === "meet") {
                if (isActivate) { calWin.draftMeet = !calWin.draftMeet; event.accepted = true; }
                else if (event.key === Qt.Key_Left || event.key === Qt.Key_H) { calWin.focusCreateField("allDay"); event.accepted = true; }
            } else if (f === "duration") {
                if (event.key === Qt.Key_Left || event.key === Qt.Key_H) { calWin.stepDuration(-1); event.accepted = true; }
                else if (event.key === Qt.Key_Right || event.key === Qt.Key_L) { calWin.stepDuration(1); event.accepted = true; }
                else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) { calWin.stepCreateField(1); event.accepted = true; }
            } else if (f === "calendar") {
                if (event.key === Qt.Key_Left || event.key === Qt.Key_H || event.key === Qt.Key_Up || event.key === Qt.Key_K) {
                    calWin.stepDraftCalendar(-1); event.accepted = true;
                } else if (event.key === Qt.Key_Right || event.key === Qt.Key_L || event.key === Qt.Key_Down || event.key === Qt.Key_J) {
                    calWin.stepDraftCalendar(1); event.accepted = true;
                } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                    calWin.stepCreateField(1); event.accepted = true;
                }
            } else if (f === "cancel") {
                if (isActivate) { calWin.closeCreateForm(); event.accepted = true; }
                else if (event.key === Qt.Key_Right || event.key === Qt.Key_L) { calWin.focusCreateField("submit"); event.accepted = true; }
            } else if (f === "submit") {
                if (isActivate) { calWin.submitCreate(); event.accepted = true; }
                else if (event.key === Qt.Key_Left || event.key === Qt.Key_H) { calWin.focusCreateField("cancel"); event.accepted = true; }
            }
        }
    }

    GlassCard {
        id: calCard
        theme: calWin.theme
        highlighted: true
        width: 788
        height: 556
        x: calWin.dragged ? calWin.cardX : Math.round((parent.width - width) / 2)
        y: calWin.dragged ? calWin.cardY : 64

        // Drag card background to reposition & pin
        MouseArea {
            anchors.fill: parent
            cursorShape: calWin.dragActive ? Qt.ClosedHandCursor : Qt.ArrowCursor
            onPressed: mouse => {
                const pt = mapToItem(calWin.contentItem, mouse.x, mouse.y);
                if (!calWin.dragged) { calWin.cardX = calCard.x; calWin.cardY = calCard.y; }
                calWin.dragGrabX = pt.x - calCard.x;
                calWin.dragGrabY = pt.y - calCard.y;
                calWin.dragActive = true;
            }
            onPositionChanged: mouse => {
                if (!pressed) return;
                const pt = mapToItem(calWin.contentItem, mouse.x, mouse.y);
                calWin.dragged = true;
                calWin.cardX = Math.max(12, Math.min(calWin.width - calCard.width - 12, pt.x - calWin.dragGrabX));
                calWin.cardY = Math.max(12, Math.min(calWin.height - calCard.height - 12, pt.y - calWin.dragGrabY));
            }
            onReleased: calWin.dragActive = false
            onDoubleClicked: { calWin.dragged = false; calWin.dragActive = false; }
        }

        Column {
            anchors.fill: parent
            anchors.margins: 18
            spacing: 12

            // --- Header Bar ---
            Item {
                width: parent.width
                height: 28

                Row {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    Text {
                        text: "󰃭"
                        font.family: calWin.theme.monoFamily
                        font.pixelSize: 17
                        color: calWin.theme.accent
                    }

                    Text {
                        text: "Google Calendar"
                        font.family: calWin.theme.fontFamily
                        font.pixelSize: calWin.theme.titleSize
                        font.weight: Font.DemiBold
                        color: calWin.theme.text
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        font.family: calWin.theme.fontFamily
                        font.pixelSize: calWin.theme.smallSize
                        color: calWin.cal.errorText ? calWin.theme.red : calWin.theme.muted
                        text: {
                            if (calWin.cal.loading) return "· Syncing...";
                            if (calWin.cal.errorText) return "· Error";
                            if (calWin.cal.account) return "· " + calWin.cal.account;
                            return "";
                        }
                    }
                }

                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    // New Event button
                    Rectangle {
                        width: 74; height: 26; radius: 13
                        color: calWin.createMode
                            ? calWin.theme.accentFillHover
                            : (newBtnMa.containsMouse ? calWin.theme.accentFillHover : calWin.theme.accentFill)
                        border.width: 1
                        border.color: calWin.theme.accentBorder
                        Text {
                            anchors.centerIn: parent
                            text: calWin.createMode ? "Schedule" : "+ New"
                            font.family: calWin.theme.fontFamily
                            font.pixelSize: 11
                            font.weight: Font.Medium
                            color: calWin.theme.accentInk
                        }
                        MouseArea {
                            id: newBtnMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: calWin.createMode ? calWin.closeCreateForm() : calWin.openCreateForm()
                        }
                    }

                    // Today button
                    Rectangle {
                        width: 56; height: 26; radius: 13
                        color: todayBtnMa.containsMouse ? calWin.theme.buttonHover : calWin.theme.buttonBg
                        Text {
                            anchors.centerIn: parent
                            text: "Today"
                            font.family: calWin.theme.fontFamily
                            font.pixelSize: 11
                            color: calWin.theme.text
                        }
                        MouseArea {
                            id: todayBtnMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: { calWin.createMode = false; calWin.focusPane = "agenda"; calWin.jumpToday(); calKeyScope.forceActiveFocus(); }
                        }
                    }

                    // Refresh button
                    Rectangle {
                        width: 26; height: 26; radius: 13
                        color: refBtnMa.containsMouse ? calWin.theme.buttonHover : calWin.theme.buttonBg
                        Text {
                            anchors.centerIn: parent
                            text: "󰑐"
                            font.family: calWin.theme.monoFamily
                            font.pixelSize: 13
                            color: calWin.cal.loading ? calWin.theme.accent : calWin.theme.text
                        }
                        MouseArea {
                            id: refBtnMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: calWin.cal.refresh()
                        }
                    }

                    // Close button
                    Rectangle {
                        width: 26; height: 26; radius: 13
                        color: closeBtnMa.containsMouse ? calWin.theme.buttonHover : calWin.theme.buttonBg
                        Text {
                            anchors.centerIn: parent
                            text: "✕"
                            font.family: calWin.theme.monoFamily
                            font.pixelSize: 10
                            color: calWin.theme.text
                        }
                        MouseArea {
                            id: closeBtnMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: calWin.shell.closeOverlays()
                        }
                    }
                }
            }

            // --- Two-Column Body: Left (Mini Month + Calendars) | Right (Schedule / Quick Create) ---
            Row {
                width: parent.width
                height: parent.height - 68
                spacing: 14

                // Left Sidebar
                Column {
                    width: 232
                    height: parent.height
                    spacing: 10

                    // Mini Month Card
                    Rectangle {
                        readonly property bool paneFocused: !calWin.createMode && !calWin.searchMode && calWin.focusPane === "month"
                        width: parent.width
                        height: 248
                        radius: calWin.theme.tileRadius
                        color: calWin.theme.controlBg
                        border.width: paneFocused ? 2 : 1
                        border.color: paneFocused ? calWin.theme.accent : calWin.theme.rimBorder

                        Column {
                            anchors.fill: parent
                            anchors.margins: 12
                            spacing: 6

                            // Month navigation header
                            Item {
                                width: parent.width
                                height: 24

                                Rectangle {
                                    anchors.left: parent.left
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 22; height: 22; radius: 11
                                    color: prevMoMa.containsMouse ? calWin.theme.buttonHover : "transparent"
                                    Text { anchors.centerIn: parent; text: "‹"; font.pixelSize: 15; color: calWin.theme.secondary }
                                    MouseArea {
                                        id: prevMoMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: calWin.shiftMonth(-1)
                                    }
                                }

                                Text {
                                    anchors.centerIn: parent
                                    text: calWin.monthNames[calWin.viewMonth] + " " + calWin.viewYear
                                    font.family: calWin.theme.fontFamily
                                    font.pixelSize: 12
                                    font.weight: Font.DemiBold
                                    color: calWin.theme.text
                                }

                                Rectangle {
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 22; height: 22; radius: 11
                                    color: nextMoMa.containsMouse ? calWin.theme.buttonHover : "transparent"
                                    Text { anchors.centerIn: parent; text: "›"; font.pixelSize: 15; color: calWin.theme.secondary }
                                    MouseArea {
                                        id: nextMoMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: calWin.shiftMonth(1)
                                    }
                                }
                            }

                            // Weekday labels (Mon..Sun)
                            Row {
                                width: parent.width
                                Repeater {
                                    model: ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]
                                    Text {
                                        width: parent.width / 7
                                        horizontalAlignment: Text.AlignHCenter
                                        text: modelData
                                        font.family: calWin.theme.fontFamily
                                        font.pixelSize: 10
                                        font.weight: Font.Medium
                                        color: calWin.theme.muted
                                    }
                                }
                            }

                            // 6x7 day grid
                            Grid {
                                width: parent.width
                                columns: 7
                                rowSpacing: 2

                                Repeater {
                                    model: calWin.monthCells

                                    Rectangle {
                                        readonly property bool isSel: calWin.selectedDateKey === modelData.key
                                        readonly property bool isKbdDay: !calWin.createMode && calWin.focusPane === "month" && calWin.focusedDayKey === modelData.key
                                        width: Math.floor(parent.width / 7)
                                        height: 28
                                        radius: 9
                                        color: isSel
                                            ? calWin.theme.accentFillHover
                                            : isKbdDay
                                                ? calWin.theme.selectedTop
                                                : dayMa.containsMouse
                                                    ? calWin.theme.buttonHover
                                                    : modelData.isToday ? calWin.theme.buttonBg : "transparent"
                                        border.width: isKbdDay ? 2 : ((modelData.isToday || isSel) ? 1 : 0)
                                        border.color: (isKbdDay || isSel) ? calWin.theme.accent : calWin.theme.accentBorder

                                        Column {
                                            anchors.centerIn: parent
                                            spacing: 1

                                            Text {
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                text: String(modelData.day)
                                                font.family: calWin.theme.monoFamily
                                                font.pixelSize: 11
                                                font.bold: modelData.isToday || isSel || isKbdDay
                                                color: isSel || isKbdDay
                                                    ? calWin.theme.accentInk
                                                    : modelData.isToday
                                                        ? calWin.theme.accent
                                                        : modelData.inMonth ? calWin.theme.text : calWin.theme.muted
                                                opacity: modelData.inMonth ? 1.0 : 0.42
                                            }

                                            Row {
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                spacing: 2
                                                height: 4
                                                Repeater {
                                                    model: modelData.dots
                                                    Rectangle {
                                                        width: 3.5; height: 3.5; radius: 2
                                                        color: modelData
                                                    }
                                                }
                                            }
                                        }

                                        MouseArea {
                                            id: dayMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                calWin.focusedDayKey = modelData.key;
                                                if (calWin.createMode) {
                                                    calWin.draftDate = modelData.key;
                                                } else if (calWin.selectedDateKey === modelData.key) {
                                                    calWin.selectedDateKey = "";
                                                } else {
                                                    calWin.selectedDateKey = modelData.key;
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Calendars Filter List
                    Rectangle {
                        id: calsCard
                        readonly property bool paneFocused: !calWin.createMode && !calWin.searchMode && calWin.focusPane === "calendars"
                        width: parent.width
                        height: parent.height - 258
                        radius: calWin.theme.tileRadius
                        color: calWin.theme.controlBg
                        border.width: paneFocused ? 2 : 1
                        border.color: paneFocused ? calWin.theme.accent : calWin.theme.rimBorder

                        Column {
                            anchors.fill: parent
                            anchors.margins: 12
                            spacing: 6

                            Item {
                                width: parent.width
                                height: 14

                                Text {
                                    anchors.left: parent.left
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "CALENDARS"
                                    font.family: calWin.theme.monoFamily
                                    font.pixelSize: 10
                                    font.bold: true
                                    color: calsCard.paneFocused ? calWin.theme.accent : calWin.theme.muted
                                }

                                Text {
                                    visible: calsCard.paneFocused
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "Space toggle · a all"
                                    font.family: calWin.theme.monoFamily
                                    font.pixelSize: 9
                                    color: calWin.theme.muted
                                }
                            }

                            ListView {
                                id: calListView
                                width: parent.width
                                height: parent.height - 20
                                clip: true
                                spacing: 3
                                model: calWin.cal.calendars

                                delegate: Rectangle {
                                    id: calRow
                                    readonly property bool hidden: calWin.cal.isCalendarHidden(modelData.id)
                                    readonly property bool kbdSel: !calWin.createMode && !calWin.searchMode && calWin.focusPane === "calendars" && index === calWin.calCursorIndex
                                    width: ListView.view.width
                                    height: 24
                                    radius: 8
                                    color: calRow.kbdSel
                                        ? calWin.theme.selectedTop
                                        : calRowMa.containsMouse ? calWin.theme.buttonHover : "transparent"
                                    border.width: calRow.kbdSel ? 1 : 0
                                    border.color: calWin.theme.accentBorder

                                    Row {
                                        anchors.fill: parent
                                        anchors.leftMargin: 6
                                        anchors.rightMargin: 6
                                        spacing: 8

                                        Rectangle {
                                            width: 9; height: 9; radius: 4.5
                                            anchors.verticalCenter: parent.verticalCenter
                                            color: calRow.hidden ? "transparent" : modelData.color
                                            border.width: 1.5
                                            border.color: modelData.color
                                        }

                                        Text {
                                            width: parent.width - 20
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: modelData.summary
                                            elide: Text.ElideRight
                                            font.family: calWin.theme.fontFamily
                                            font.pixelSize: 11
                                            color: calRow.kbdSel
                                                ? calWin.theme.text
                                                : calRow.hidden ? calWin.theme.muted : calWin.theme.secondary
                                            opacity: calRow.hidden ? 0.55 : 1.0
                                        }
                                    }

                                    MouseArea {
                                        id: calRowMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            calWin.calCursorIndex = index;
                                            calWin.cal.toggleCalendar(modelData.id);
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Right Main Pane: Agenda OR Quick Create
                Item {
                    width: parent.width - 246
                    height: parent.height

                    // === A. Schedule / Agenda View ===
                    Column {
                        visible: !calWin.createMode
                        anchors.fill: parent
                        spacing: 10

                        // Search + Active Day Filter Bar
                        Row {
                            width: parent.width
                            spacing: 8

                            Rectangle {
                                width: calWin.selectedDateKey ? (parent.width - dayChip.width - 8) : parent.width
                                height: 34
                                radius: calWin.theme.controlRadius
                                color: calWin.theme.controlBg
                                border.width: 1
                                border.color: calWin.searchMode ? calWin.theme.accent : calWin.theme.rimBorder

                                Row {
                                    anchors.fill: parent
                                    anchors.leftMargin: 12
                                    anchors.rightMargin: 10
                                    spacing: 8

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "󰍉"
                                        font.family: calWin.theme.monoFamily
                                        font.pixelSize: 13
                                        color: calWin.searchMode ? calWin.theme.accent : calWin.theme.muted
                                    }

                                    TextInput {
                                        id: filterInput
                                        width: parent.width - 28
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: calWin.query
                                        font.family: calWin.theme.fontFamily
                                        font.pixelSize: calWin.theme.fontSize
                                        color: calWin.theme.text
                                        selectionColor: calWin.theme.accentFill
                                        clip: true
                                        onTextChanged: calWin.query = text
                                        onActiveFocusChanged: {
                                            if (activeFocus) calWin.searchMode = true;
                                        }
                                        Keys.onTabPressed: event => {
                                            calWin.searchMode = false;
                                            calWin.focusPane = "agenda";
                                            calKeyScope.forceActiveFocus();
                                            event.accepted = true;
                                        }
                                        Keys.onBacktabPressed: event => {
                                            calWin.searchMode = false;
                                            calWin.cyclePane(-1);
                                            event.accepted = true;
                                        }
                                        Keys.onEscapePressed: {
                                            calWin.searchMode = false;
                                            calKeyScope.forceActiveFocus();
                                        }
                                        Keys.onReturnPressed: {
                                            calWin.searchMode = false;
                                            calKeyScope.forceActiveFocus();
                                            calWin.activateEvent(calWin.currentEvent(), false);
                                        }
                                        Keys.onDownPressed: calWin.stepEvent(1)
                                        Keys.onUpPressed: calWin.stepEvent(-1)

                                        Text {
                                            visible: !filterInput.text
                                            text: "Filter schedule...  (press / to search)"
                                            font.family: calWin.theme.fontFamily
                                            font.pixelSize: calWin.theme.fontSize
                                            color: calWin.theme.muted
                                        }
                                    }
                                }
                            }

                            Rectangle {
                                id: dayChip
                                visible: calWin.selectedDateKey.length > 0
                                width: dayChipText.implicitWidth + 22
                                height: 34
                                radius: calWin.theme.controlRadius
                                color: calWin.theme.accentFill
                                border.width: 1
                                border.color: calWin.theme.accentBorder

                                Text {
                                    id: dayChipText
                                    anchors.centerIn: parent
                                    text: calWin.selectedDateKey + "  ✕"
                                    font.family: calWin.theme.monoFamily
                                    font.pixelSize: 11
                                    color: calWin.theme.accentInk
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: calWin.selectedDateKey = ""
                                }
                            }
                        }

                        // Error banner
                        Rectangle {
                            visible: calWin.cal.errorText.length > 0
                            width: parent.width
                            height: errLabel.implicitHeight + 16
                            radius: 12
                            color: calWin.theme.powerFill
                            border.width: 1
                            border.color: calWin.theme.red

                            Text {
                                id: errLabel
                                anchors.fill: parent
                                anchors.margins: 8
                                wrapMode: Text.Wrap
                                font.family: calWin.theme.fontFamily
                                font.pixelSize: 12
                                color: calWin.theme.red
                                text: calWin.cal.errorText
                            }
                        }

                        // Agenda ListView
                        ListView {
                            id: agendaList
                            width: parent.width
                            height: parent.height - 44 - (calWin.cal.errorText.length > 0 ? (errLabel.implicitHeight + 26) : 0)
                            clip: true
                            spacing: 5
                            model: calWin.agendaRows

                            Text {
                                visible: agendaList.count === 0 && !calWin.cal.loading && !calWin.cal.errorText
                                anchors.centerIn: parent
                                horizontalAlignment: Text.AlignHCenter
                                font.family: calWin.theme.fontFamily
                                font.pixelSize: 13
                                color: calWin.theme.muted
                                text: calWin.selectedDateKey
                                    ? ("No events on " + calWin.selectedDateKey + "\nPress n to create one")
                                    : (calWin.query ? "No matching events" : "Your schedule is clear!\nPress n to add an event")
                            }

                            delegate: Item {
                                width: agendaList.width
                                height: modelData.kind === "header" ? 26 : 56

                                // Day Section Header
                                Row {
                                    visible: modelData.kind === "header"
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.bottom: parent.bottom
                                    anchors.bottomMargin: 2
                                    spacing: 8

                                    Text {
                                        text: modelData.label || ""
                                        font.family: calWin.theme.fontFamily
                                        font.pixelSize: 12
                                        font.weight: Font.DemiBold
                                        color: (modelData.dateKey === calWin.cal.todayKey) ? calWin.theme.accent : calWin.theme.secondary
                                    }

                                    Rectangle {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: parent.width - 170
                                        height: 1
                                        color: calWin.theme.rimBorder
                                        visible: width > 20
                                    }
                                }

                                // Event Card Row
                                Rectangle {
                                    id: evCard
                                    visible: modelData.kind === "event"
                                    readonly property var ev: modelData.event || null
                                    readonly property bool isSel: index === calWin.selectedIndex && calWin.focusPane === "agenda"
                                    readonly property bool isOngoing: ev && !ev.allDay && ev.startEpoch <= calWin.cal.nowEpoch && ev.endEpoch > calWin.cal.nowEpoch
                                    readonly property string countdown: ev ? calWin.cal.formatCountdown(ev) : ""

                                    anchors.fill: parent
                                    radius: calWin.theme.itemRadius
                                    color: evCard.isSel
                                        ? calWin.theme.selectedTop
                                        : evMa.containsMouse ? calWin.theme.buttonHover : calWin.theme.controlBg
                                    border.width: evCard.isSel ? 1.5 : 1
                                    border.color: evCard.isSel
                                        ? calWin.theme.accent
                                        : evCard.isOngoing ? calWin.theme.accentBorder : calWin.theme.rimBorder

                                    MouseArea {
                                        id: evMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            calWin.focusPane = "agenda";
                                            calWin.selectedIndex = index;
                                            calWin.activateEvent(evCard.ev, false);
                                        }
                                    }

                                    Rectangle {
                                        anchors.left: parent.left
                                        anchors.leftMargin: 10
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 3.5
                                        height: 32
                                        radius: 2
                                        color: evCard.ev ? evCard.ev.color : calWin.theme.accent
                                    }

                                    Column {
                                        anchors.left: parent.left
                                        anchors.leftMargin: 22
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 58
                                        spacing: 1

                                        Text {
                                            text: evCard.ev ? evCard.ev.startTime : ""
                                            font.family: calWin.theme.monoFamily
                                            font.pixelSize: 12
                                            font.bold: evCard.isOngoing
                                            color: evCard.isOngoing ? calWin.theme.accent : calWin.theme.text
                                        }

                                        Text {
                                            visible: !!evCard.ev && !evCard.ev.allDay && evCard.ev.endTime.length > 0
                                            text: evCard.ev ? evCard.ev.endTime : ""
                                            font.family: calWin.theme.monoFamily
                                            font.pixelSize: 10
                                            color: calWin.theme.muted
                                        }
                                    }

                                    Column {
                                        anchors.left: parent.left
                                        anchors.leftMargin: 86
                                        anchors.right: actionRow.left
                                        anchors.rightMargin: 10
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 2

                                        Text {
                                            width: parent.width
                                            text: evCard.ev ? evCard.ev.title : ""
                                            elide: Text.ElideRight
                                            font.family: calWin.theme.fontFamily
                                            font.pixelSize: 13
                                            font.weight: Font.Medium
                                            color: calWin.theme.text
                                        }

                                        Text {
                                            width: parent.width
                                            elide: Text.ElideRight
                                            font.family: calWin.theme.fontFamily
                                            font.pixelSize: 11
                                            color: calWin.theme.muted
                                            text: {
                                                if (!evCard.ev) return "";
                                                const parts = [];
                                                if (evCard.ev.calendarName) parts.push(evCard.ev.calendarName);
                                                if (evCard.ev.location && !evCard.ev.location.startsWith("http")) parts.push(evCard.ev.location);
                                                return parts.join("  ·  ");
                                            }
                                        }
                                    }

                                    Row {
                                        id: actionRow
                                        anchors.right: parent.right
                                        anchors.rightMargin: 10
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 6

                                        Rectangle {
                                            visible: !!evCard.ev && !evCard.ev.allDay && (evCard.countdown === "Now" || evCard.countdown.startsWith("in "))
                                            width: cdTxt.implicitWidth + 14
                                            height: 22
                                            radius: 11
                                            color: evCard.isOngoing ? calWin.theme.accentFillHover : calWin.theme.buttonBg
                                            Text {
                                                id: cdTxt
                                                anchors.centerIn: parent
                                                text: evCard.countdown
                                                font.family: calWin.theme.monoFamily
                                                font.pixelSize: 10
                                                font.bold: evCard.isOngoing
                                                color: evCard.isOngoing ? calWin.theme.accentInk : calWin.theme.secondary
                                            }
                                        }

                                        Rectangle {
                                            visible: !!evCard.ev && evCard.ev.meetUrl.length > 0
                                            width: joinTxt.implicitWidth + 16
                                            height: 24
                                            radius: 12
                                            color: joinMa.containsMouse ? calWin.theme.accentFillHover : calWin.theme.accentFill
                                            border.width: 1
                                            border.color: calWin.theme.accentBorder
                                            Text {
                                                id: joinTxt
                                                anchors.centerIn: parent
                                                text: "󰍫 Join"
                                                font.family: calWin.theme.monoFamily
                                                font.pixelSize: 11
                                                color: calWin.theme.accentInk
                                            }
                                            MouseArea {
                                                id: joinMa
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: calWin.openUrl(evCard.ev.meetUrl)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // === B. Inline Quick Create Form (Full Tab / Shift+Tab Keyboard Control) ===
                    Rectangle {
                        visible: calWin.createMode
                        anchors.fill: parent
                        radius: calWin.theme.tileRadius
                        color: calWin.theme.controlBg
                        border.width: 1
                        border.color: calWin.theme.accentBorder

                        Column {
                            anchors.fill: parent
                            anchors.margins: 16
                            spacing: 12

                            Text {
                                text: "New Google Calendar Event"
                                font.family: calWin.theme.fontFamily
                                font.pixelSize: 15
                                font.weight: Font.DemiBold
                                color: calWin.theme.text
                            }

                            // 1. Title input
                            Column {
                                width: parent.width
                                spacing: 4
                                Text {
                                    text: "TITLE"
                                    font.family: calWin.theme.monoFamily
                                    font.pixelSize: 10
                                    color: calWin.createFocusField === "title" ? calWin.theme.accent : calWin.theme.muted
                                }
                                Rectangle {
                                    width: parent.width; height: 36; radius: 12
                                    color: calWin.theme.buttonBg
                                    border.width: calWin.createFocusField === "title" ? 2 : 1
                                    border.color: calWin.createFocusField === "title" ? calWin.theme.accent : calWin.theme.rimBorder
                                    TextInput {
                                        id: titleInput
                                        anchors.fill: parent
                                        anchors.leftMargin: 12; anchors.rightMargin: 12
                                        verticalAlignment: TextInput.AlignVCenter
                                        text: calWin.draftTitle
                                        font.family: calWin.theme.fontFamily
                                        font.pixelSize: 13
                                        color: calWin.theme.text
                                        clip: true
                                        onActiveFocusChanged: { if (activeFocus) calWin.createFocusField = "title"; }
                                        onTextChanged: calWin.draftTitle = text
                                        Keys.onTabPressed: event => { calWin.stepCreateField(1); event.accepted = true; }
                                        Keys.onBacktabPressed: event => { calWin.stepCreateField(-1); event.accepted = true; }
                                        Keys.onEscapePressed: event => { calWin.closeCreateForm(); event.accepted = true; }
                                        Keys.onReturnPressed: event => {
                                            if (event.modifiers & Qt.ControlModifier) calWin.submitCreate();
                                            else calWin.stepCreateField(1);
                                            event.accepted = true;
                                        }
                                        Text {
                                            visible: !titleInput.text
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: "Team sync, dentist, focus block..."
                                            font.family: calWin.theme.fontFamily
                                            font.pixelSize: 13
                                            color: calWin.theme.muted
                                        }
                                    }
                                }
                            }

                            // 2. Date + 3. Start Time + 4/5. All-day & Meet toggles
                            Row {
                                width: parent.width
                                spacing: 10

                                Column {
                                    width: 148
                                    spacing: 4
                                    Text {
                                        text: "DATE (↑/↓ ±1d)"
                                        font.family: calWin.theme.monoFamily
                                        font.pixelSize: 10
                                        color: calWin.createFocusField === "date" ? calWin.theme.accent : calWin.theme.muted
                                    }
                                    Rectangle {
                                        width: parent.width; height: 34; radius: 11
                                        color: calWin.theme.buttonBg
                                        border.width: calWin.createFocusField === "date" ? 2 : 1
                                        border.color: calWin.createFocusField === "date" ? calWin.theme.accent : calWin.theme.rimBorder
                                        TextInput {
                                            id: dateInput
                                            anchors.fill: parent
                                            anchors.leftMargin: 10; anchors.rightMargin: 10
                                            verticalAlignment: TextInput.AlignVCenter
                                            text: calWin.draftDate
                                            font.family: calWin.theme.monoFamily
                                            font.pixelSize: 12
                                            color: calWin.theme.text
                                            onActiveFocusChanged: { if (activeFocus) calWin.createFocusField = "date"; }
                                            onTextChanged: calWin.draftDate = text
                                            Keys.onTabPressed: event => { calWin.stepCreateField(1); event.accepted = true; }
                                            Keys.onBacktabPressed: event => { calWin.stepCreateField(-1); event.accepted = true; }
                                            Keys.onEscapePressed: event => { calWin.closeCreateForm(); event.accepted = true; }
                                            Keys.onUpPressed: event => { calWin.nudgeDraftDate(1); event.accepted = true; }
                                            Keys.onDownPressed: event => { calWin.nudgeDraftDate(-1); event.accepted = true; }
                                            Keys.onReturnPressed: event => {
                                                if (event.modifiers & Qt.ControlModifier) calWin.submitCreate();
                                                else calWin.stepCreateField(1);
                                                event.accepted = true;
                                            }
                                        }
                                    }
                                }

                                Column {
                                    width: 100
                                    spacing: 4
                                    opacity: calWin.draftAllDay ? 0.45 : 1.0
                                    Text {
                                        text: "START (↑/↓)"
                                        font.family: calWin.theme.monoFamily
                                        font.pixelSize: 10
                                        color: calWin.createFocusField === "start" ? calWin.theme.accent : calWin.theme.muted
                                    }
                                    Rectangle {
                                        width: parent.width; height: 34; radius: 11
                                        color: calWin.theme.buttonBg
                                        border.width: calWin.createFocusField === "start" ? 2 : 1
                                        border.color: calWin.createFocusField === "start" ? calWin.theme.accent : calWin.theme.rimBorder
                                        TextInput {
                                            id: timeInput
                                            enabled: !calWin.draftAllDay
                                            anchors.fill: parent
                                            anchors.leftMargin: 10; anchors.rightMargin: 10
                                            verticalAlignment: TextInput.AlignVCenter
                                            text: calWin.draftStart
                                            font.family: calWin.theme.monoFamily
                                            font.pixelSize: 12
                                            color: calWin.theme.text
                                            onActiveFocusChanged: { if (activeFocus) calWin.createFocusField = "start"; }
                                            onTextChanged: calWin.draftStart = text
                                            Keys.onTabPressed: event => { calWin.stepCreateField(1); event.accepted = true; }
                                            Keys.onBacktabPressed: event => { calWin.stepCreateField(-1); event.accepted = true; }
                                            Keys.onEscapePressed: event => { calWin.closeCreateForm(); event.accepted = true; }
                                            Keys.onUpPressed: event => { calWin.nudgeDraftTime(15); event.accepted = true; }
                                            Keys.onDownPressed: event => { calWin.nudgeDraftTime(-15); event.accepted = true; }
                                            Keys.onReturnPressed: event => {
                                                if (event.modifiers & Qt.ControlModifier) calWin.submitCreate();
                                                else calWin.stepCreateField(1);
                                                event.accepted = true;
                                            }
                                        }
                                    }
                                }

                                Column {
                                    spacing: 4
                                    Text {
                                        text: "OPTIONS (Space)"
                                        font.family: calWin.theme.monoFamily
                                        font.pixelSize: 10
                                        color: (calWin.createFocusField === "allDay" || calWin.createFocusField === "meet") ? calWin.theme.accent : calWin.theme.muted
                                    }
                                    Row {
                                        spacing: 6
                                        Rectangle {
                                            readonly property bool focused: calWin.createFocusField === "allDay"
                                            width: 72; height: 34; radius: 11
                                            color: calWin.draftAllDay ? calWin.theme.accentFill : (focused ? calWin.theme.buttonHover : calWin.theme.buttonBg)
                                            border.width: focused ? 2 : 1
                                            border.color: (focused || calWin.draftAllDay) ? calWin.theme.accent : calWin.theme.rimBorder
                                            Text {
                                                anchors.centerIn: parent
                                                text: "All day"
                                                font.family: calWin.theme.fontFamily
                                                font.pixelSize: 11
                                                color: calWin.draftAllDay ? calWin.theme.accentInk : calWin.theme.secondary
                                            }
                                            MouseArea {
                                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                                onClicked: { calWin.draftAllDay = !calWin.draftAllDay; calWin.focusCreateField("allDay"); }
                                            }
                                        }

                                        Rectangle {
                                            readonly property bool focused: calWin.createFocusField === "meet"
                                            width: 90; height: 34; radius: 11
                                            color: calWin.draftMeet ? calWin.theme.accentFill : (focused ? calWin.theme.buttonHover : calWin.theme.buttonBg)
                                            border.width: focused ? 2 : 1
                                            border.color: (focused || calWin.draftMeet) ? calWin.theme.accent : calWin.theme.rimBorder
                                            Text {
                                                anchors.centerIn: parent
                                                text: "󰍫 Meet"
                                                font.family: calWin.theme.monoFamily
                                                font.pixelSize: 11
                                                color: calWin.draftMeet ? calWin.theme.accentInk : calWin.theme.secondary
                                            }
                                            MouseArea {
                                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                                onClicked: { calWin.draftMeet = !calWin.draftMeet; calWin.focusCreateField("meet"); }
                                            }
                                        }
                                    }
                                }
                            }

                            // 6. Duration chips (←/→ or h/l when focused)
                            Column {
                                visible: !calWin.draftAllDay
                                width: parent.width
                                spacing: 4
                                Text {
                                    text: calWin.createFocusField === "duration" ? "DURATION (←/→)" : "DURATION"
                                    font.family: calWin.theme.monoFamily
                                    font.pixelSize: 10
                                    color: calWin.createFocusField === "duration" ? calWin.theme.accent : calWin.theme.muted
                                }
                                Row {
                                    spacing: 6
                                    Repeater {
                                        model: calWin.durationOptions
                                        Rectangle {
                                            readonly property bool active: calWin.draftDuration === modelData.mins
                                            readonly property bool focused: calWin.createFocusField === "duration" && active
                                            width: 52; height: 28; radius: 10
                                            color: active ? calWin.theme.accentFill : calWin.theme.buttonBg
                                            border.width: focused ? 2 : 1
                                            border.color: active ? calWin.theme.accent : (calWin.createFocusField === "duration" ? calWin.theme.accentBorder : calWin.theme.rimBorder)
                                            Text {
                                                anchors.centerIn: parent
                                                text: modelData.label
                                                font.family: calWin.theme.monoFamily
                                                font.pixelSize: 11
                                                color: active ? calWin.theme.accentInk : calWin.theme.secondary
                                            }
                                            MouseArea {
                                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                                onClicked: { calWin.draftDuration = modelData.mins; calWin.focusCreateField("duration"); }
                                            }
                                        }
                                    }
                                }
                            }

                            // 7. Target calendar selector (←/→ or h/l when focused)
                            Column {
                                width: parent.width
                                spacing: 4
                                Text {
                                    text: calWin.createFocusField === "calendar" ? "CALENDAR (←/→)" : "CALENDAR"
                                    font.family: calWin.theme.monoFamily
                                    font.pixelSize: 10
                                    color: calWin.createFocusField === "calendar" ? calWin.theme.accent : calWin.theme.muted
                                }
                                Flow {
                                    width: parent.width
                                    spacing: 6
                                    Repeater {
                                        model: calWin.writableCalendars.slice(0, 6)
                                        Rectangle {
                                            readonly property bool active: calWin.draftCalendarId === modelData.id
                                            readonly property bool focused: calWin.createFocusField === "calendar" && active
                                            width: Math.min(180, calChipRow.implicitWidth + 16)
                                            height: 26
                                            radius: 10
                                            color: active ? calWin.theme.selectedTop : calWin.theme.buttonBg
                                            border.width: focused ? 2 : 1
                                            border.color: active ? calWin.theme.accent : (calWin.createFocusField === "calendar" ? calWin.theme.accentBorder : calWin.theme.rimBorder)

                                            Row {
                                                id: calChipRow
                                                anchors.centerIn: parent
                                                spacing: 6
                                                Rectangle {
                                                    width: 8; height: 8; radius: 4
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    color: modelData.color
                                                }
                                                Text {
                                                    text: modelData.summary
                                                    elide: Text.ElideRight
                                                    maximumLineCount: 1
                                                    font.family: calWin.theme.fontFamily
                                                    font.pixelSize: 11
                                                    color: active ? calWin.theme.accentInk : calWin.theme.secondary
                                                }
                                            }
                                            MouseArea {
                                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                                onClicked: { calWin.draftCalendarId = modelData.id; calWin.focusCreateField("calendar"); }
                                            }
                                        }
                                    }
                                }
                            }

                            // Error message
                            Text {
                                visible: calWin.createError.length > 0
                                width: parent.width
                                wrapMode: Text.Wrap
                                font.family: calWin.theme.fontFamily
                                font.pixelSize: 11
                                color: calWin.theme.red
                                text: calWin.createError
                            }

                            // 8/9. Action Buttons
                            Row {
                                anchors.right: parent.right
                                spacing: 8

                                Rectangle {
                                    id: cancelBtn
                                    readonly property bool focused: calWin.createFocusField === "cancel"
                                    width: 78; height: 32; radius: 12
                                    color: cancelMa.containsMouse || cancelBtn.focused ? calWin.theme.buttonHover : calWin.theme.buttonBg
                                    border.width: cancelBtn.focused ? 2 : 0
                                    border.color: calWin.theme.accent
                                    Text {
                                        anchors.centerIn: parent
                                        text: "Cancel"
                                        font.family: calWin.theme.fontFamily
                                        font.pixelSize: 12
                                        color: cancelBtn.focused ? calWin.theme.text : calWin.theme.secondary
                                    }
                                    MouseArea {
                                        id: cancelMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: calWin.closeCreateForm()
                                    }
                                }

                                Rectangle {
                                    readonly property bool focused: calWin.createFocusField === "submit"
                                    width: 116; height: 32; radius: 12
                                    color: saveMa.containsMouse || focused ? calWin.theme.accentFillHover : calWin.theme.accentFill
                                    border.width: focused ? 2 : 1
                                    border.color: calWin.theme.accent
                                    Text {
                                        anchors.centerIn: parent
                                        text: calWin.cal.creating ? "Saving..." : "Create Event"
                                        font.family: calWin.theme.fontFamily
                                        font.pixelSize: 12
                                        font.weight: Font.Medium
                                        color: calWin.theme.accentInk
                                    }
                                    MouseArea {
                                        id: saveMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: calWin.submitCreate()
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // --- Dynamic Context-Aware Footer Shortcuts Bar ---
            Text {
                width: parent.width
                elide: Text.ElideRight
                font.family: calWin.theme.monoFamily
                font.pixelSize: 10
                color: calWin.theme.muted
                text: {
                    if (calWin.createMode)
                        return "Tab/Shift+Tab next/prev field  ·  ←/→ options  ·  ↑/↓ date/time  ·  Space toggle  ·  Ctrl+Enter save  ·  Esc cancel";
                    if (calWin.focusPane === "month")
                        return "Tab switch pane  ·  h/j/k/l or arrows pick day  ·  Enter filter day  ·  [/] month  ·  n new on day  ·  t today";
                    if (calWin.focusPane === "calendars")
                        return "Tab switch pane  ·  j/k select calendar  ·  Space/Enter enable/disable  ·  a show all  ·  Esc back";
                    return "Tab switch pane  ·  j/k navigate  ·  Enter join/open  ·  o Calendar  ·  c copy  ·  n new  ·  t today  ·  / search  ·  r sync";
                }
            }
        }
    }
}
