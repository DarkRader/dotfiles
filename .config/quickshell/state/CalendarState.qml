// Reactive Google Calendar state backed by GNOME Online Accounts (`gcal.py`).
// Polls in the background every 5 minutes, exposes the next upcoming event for TopBar,
// and triggers desktop reminder notifications 5 minutes before meetings start.
import QtQuick
import Quickshell
import Quickshell.Io

QtObject {
    id: cal

    readonly property string scriptPath: (Quickshell.env("HOME") || "") + "/.config/quickshell/scripts/gcal.py"

    property bool loading: false
    property bool loaded: false
    property bool creating: false
    property string errorText: ""
    property string account: ""
    property var calendars: []
    property var events: []
    property var hiddenCalendarIds: ({})
    property double nowEpoch: Math.floor(Date.now() / 1000)
    property string todayKey: formatDateKey(new Date())
    property var notifiedEventIds: ({})

    // Optional callback set when creating an event from CalendarPane
    property var _createCallback: null

    function formatDateKey(d) {
        const y = d.getFullYear();
        const m = String(d.getMonth() + 1).padStart(2, "0");
        const day = String(d.getDate()).padStart(2, "0");
        return y + "-" + m + "-" + day;
    }

    function isCalendarHidden(calId) {
        return !!hiddenCalendarIds[calId];
    }

    function toggleCalendar(calId) {
        const next = Object.assign({}, hiddenCalendarIds);
        if (next[calId]) delete next[calId];
        else next[calId] = true;
        hiddenCalendarIds = next;
    }

    readonly property var visibleEvents: {
        const hidden = hiddenCalendarIds;
        const out = [];
        for (let i = 0; i < events.length; i++) {
            const ev = events[i];
            if (!hidden[ev.calendarId]) out.push(ev);
        }
        return out;
    }

    // Next ongoing or upcoming event (prefers timed events within 72h, falls back to today's all-day)
    readonly property var nextEvent: {
        const now = nowEpoch;
        const horizon = now + 72 * 3600;
        let bestTimed = null;
        let bestAllDay = null;
        for (let i = 0; i < visibleEvents.length; i++) {
            const ev = visibleEvents[i];
            if (ev.allDay) {
                if (!bestAllDay && ev.dateKeys && ev.dateKeys.indexOf(todayKey) >= 0) {
                    bestAllDay = ev;
                }
                continue;
            }
            if (ev.endEpoch > now && ev.startEpoch <= horizon) {
                if (!bestTimed || ev.startEpoch < bestTimed.startEpoch) {
                    bestTimed = ev;
                }
            }
        }
        return bestTimed || bestAllDay;
    }

    readonly property bool nextEventSoon: {
        const ev = nextEvent;
        if (!ev || ev.allDay) return false;
        const diff = ev.startEpoch - nowEpoch;
        return diff <= 900 && ev.endEpoch > nowEpoch; // ongoing or within 15 min
    }

    function formatCountdown(ev) {
        if (!ev) return "";
        if (ev.allDay) return "All day";
        const diff = ev.startEpoch - nowEpoch;
        if (diff <= 0 && ev.endEpoch > nowEpoch) return "Now";
        if (diff <= 0) return "Ended";
        const mins = Math.ceil(diff / 60);
        if (mins < 60) return "in " + mins + "m";
        const hrs = Math.floor(mins / 60);
        const rem = mins % 60;
        if (hrs < 24) return rem > 0 ? ("in " + hrs + "h " + rem + "m") : ("in " + hrs + "h");
        const days = Math.floor(hrs / 24);
        return days === 1 ? "Tomorrow" : ("in " + days + "d");
    }

    readonly property string nextEventCountdown: formatCountdown(nextEvent)

    function refresh() {
        if (fetchProc.running) return;
        loading = true;
        fetchProc.running = true;
    }

    function checkReminders() {
        const now = Math.floor(Date.now() / 1000);
        nowEpoch = now;
        todayKey = formatDateKey(new Date());

        for (let i = 0; i < visibleEvents.length; i++) {
            const ev = visibleEvents[i];
            if (ev.allDay) continue;
            const diff = ev.startEpoch - now;
            // Notify once when an event is 1..5 minutes away
            if (diff > 30 && diff <= 300) {
                const key = ev.id + ":" + ev.startEpoch;
                if (!notifiedEventIds[key]) {
                    const nextMap = Object.assign({}, notifiedEventIds);
                    nextMap[key] = true;
                    notifiedEventIds = nextMap;
                    const mins = Math.max(1, Math.round(diff / 60));
                    const body = ev.startTime + (ev.endTime ? (" – " + ev.endTime) : "")
                        + (ev.meetLabel ? (" · " + ev.meetLabel) : "")
                        + (ev.calendarName ? (" · " + ev.calendarName) : "");
                    Quickshell.execDetached([
                        "notify-send", "-a", "Google Calendar", "-u", "normal",
                        "In " + mins + " min: " + ev.title,
                        body
                    ]);
                }
            }
        }
    }

    function createEvent(opts, cb) {
        if (createProc.running) return;
        const args = [cal.scriptPath, "create", "--title", opts.title || ""];
        if (opts.date) args.push("--date", opts.date);
        if (opts.allDay) {
            args.push("--all-day");
        } else {
            if (opts.start) args.push("--start", opts.start);
            if (opts.duration) args.push("--duration", String(opts.duration));
        }
        if (opts.calendarId) args.push("--calendar", opts.calendarId);
        if (opts.location) args.push("--location", opts.location);
        if (opts.meet) args.push("--meet");

        creating = true;
        _createCallback = cb || null;
        createProc.command = args;
        createProc.running = true;
    }

    property var _fetchProc: Process {
        id: fetchProc
        command: [cal.scriptPath, "fetch", "--days", "45", "--past-days", "7"]
        stdout: StdioCollector {
            onStreamFinished: {
                cal.loading = false;
                const raw = (text || "").trim();
                if (!raw) {
                    if (!cal.loaded) cal.errorText = "Empty response from Google Calendar helper";
                    return;
                }
                try {
                    const data = JSON.parse(raw);
                    if (data && data.ok) {
                        cal.errorText = "";
                        cal.account = data.account || "";
                        cal.calendars = data.calendars || [];
                        cal.events = data.events || [];
                        cal.loaded = true;
                        cal.checkReminders();
                    } else {
                        cal.errorText = (data && data.error) ? data.error : "Calendar sync failed";
                    }
                } catch (e) {
                    cal.errorText = "Invalid calendar JSON: " + e;
                }
            }
        }
        stderr: StdioCollector {
            onStreamFinished: {
                const err = (text || "").trim();
                if (err && !cal.loaded && !cal.errorText) {
                    cal.errorText = err.split("\n")[0];
                }
            }
        }
    }

    property var _createProc: Process {
        id: createProc
        stdout: StdioCollector {
            onStreamFinished: {
                cal.creating = false;
                let res = { ok: false, error: "No response" };
                try {
                    res = JSON.parse((text || "").trim());
                } catch (e) {
                    res = { ok: false, error: "Parse error" };
                }
                const cb = cal._createCallback;
                cal._createCallback = null;
                if (res && res.ok) {
                    Quickshell.execDetached(["notify-send", "-a", "Google Calendar", "Event created", "Synced to Google Calendar"]);
                    cal.refresh();
                }
                if (cb) cb(res);
            }
        }
    }

    // Initial delayed sync after shell boots
    property var _bootTimer: Timer {
        interval: 2500
        running: true
        repeat: false
        onTriggered: cal.refresh()
    }

    // Periodic background refresh every 5 minutes
    property var _pollTimer: Timer {
        interval: 300000
        running: true
        repeat: true
        onTriggered: cal.refresh()
    }

    // Countdown + 5-min reminder check every 30 seconds
    property var _tickTimer: Timer {
        interval: 30000
        running: true
        repeat: true
        onTriggered: cal.checkReminders()
    }
}
