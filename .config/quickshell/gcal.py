#!/usr/bin/env python3
"""Google Calendar bridge for Quickshell using GNOME Online Accounts (GOA) over D-Bus.

Zero credentials or API keys are stored on disk: OAuth2 access tokens are fetched
on demand from the user's already-authenticated Google account in GOA.
"""

from __future__ import annotations

import argparse
import concurrent.futures
import datetime as dt
import json
import os
import re
import subprocess
import sys
import urllib.error
import urllib.parse
import urllib.request
import uuid

GOA_DEST = "org.gnome.OnlineAccounts"
GOA_PATH = "/org/gnome/OnlineAccounts"
GCAL_API = "https://www.googleapis.com/calendar/v3"

MEET_PATTERNS = [
    ("Google Meet", re.compile(r"https?://meet\.google\.com/[a-z0-9-]+(?:\?[^\s<>\"']*)?", re.I)),
    ("Zoom", re.compile(r"https?://(?:[\w-]+\.)?zoom\.us/(?:j|my|wc/join)/[^\s<>\"']+", re.I)),
    ("Teams", re.compile(r"https?://teams\.(?:microsoft|live)\.com/l/meetup-join/[^\s<>\"']+", re.I)),
    ("Webex", re.compile(r"https?://[\w-]+\.webex\.com/(?:meet|join)/[^\s<>\"']+", re.I)),
    ("Jitsi", re.compile(r"https?://meet\.jit\.si/[^\s<>\"']+", re.I)),
]


def find_goa_google_account() -> tuple[str, str]:
    """Return (object_path, identity_email) for the first Google account with Calendar enabled."""
    try:
        out = subprocess.check_output(
            [
                "gdbus",
                "call",
                "--session",
                "--dest",
                GOA_DEST,
                "--object-path",
                GOA_PATH,
                "--method",
                "org.freedesktop.DBus.ObjectManager.GetManagedObjects",
            ],
            text=True,
            stderr=subprocess.PIPE,
            timeout=5,
        )
    except FileNotFoundError:
        raise RuntimeError("gdbus not found on PATH")
    except subprocess.CalledProcessError as exc:
        raise RuntimeError(f"GNOME Online Accounts unavailable: {exc.stderr.strip() or exc}")

    # Match each account object block
    acct_matches = list(re.finditer(r"'(/org/gnome/OnlineAccounts/Accounts/[^']+)':\s*\{", out))
    for idx, match in enumerate(acct_matches):
        path = match.group(1)
        start = match.end()
        end = acct_matches[idx + 1].start() if idx + 1 < len(acct_matches) else len(out)
        block = out[start:end]

        if "'ProviderType': <'google'>" not in block:
            continue
        if "'CalendarDisabled': <true>" in block:
            continue
        if "'AttentionNeeded': <true>" in block:
            raise RuntimeError("Google account needs attention in GNOME Online Accounts (re-authenticate in Settings)")

        id_match = re.search(r"'PresentationIdentity': <'([^']+)'>", block)
        if not id_match:
            id_match = re.search(r"'Identity': <'([^']+)'>", block)
        identity = id_match.group(1) if id_match else "Google"
        return path, identity

    raise RuntimeError("No Google account with Calendar enabled found in GNOME Online Accounts")


def get_goa_access_token(account_path: str) -> str:
    """Ask GOA to return (and auto-refresh if needed) an OAuth2 Bearer token."""
    try:
        out = subprocess.check_output(
            [
                "gdbus",
                "call",
                "--session",
                "--dest",
                GOA_DEST,
                "--object-path",
                account_path,
                "--method",
                "org.gnome.OnlineAccounts.OAuth2Based.GetAccessToken",
            ],
            text=True,
            stderr=subprocess.PIPE,
            timeout=10,
        )
    except subprocess.CalledProcessError as exc:
        msg = exc.stderr.strip() or str(exc)
        if "NotAuthorized" in msg or "keyring" in msg.lower():
            raise RuntimeError("Keyring locked or Google auth expired — unlock keyring or reconnect in GNOME Settings")
        raise RuntimeError(f"Failed to acquire Google token: {msg}")

    match = re.search(r"\('([^']+)',\s*\d+\)", out)
    if not match:
        raise RuntimeError("Unexpected response from GOA GetAccessToken")
    return match.group(1)


def api_request(token: str, path: str, method: str = "GET", payload: dict | None = None) -> dict:
    url = f"{GCAL_API}{path}"
    data = None
    headers = {
        "Authorization": f"Bearer {token}",
        "Accept": "application/json",
    }
    if payload is not None:
        data = json.dumps(payload).encode("utf-8")
        headers["Content-Type"] = "application/json"

    req = urllib.request.Request(url, data=data, headers=headers, method=method)
    try:
        with urllib.request.urlopen(req, timeout=12) as resp:
            raw = resp.read().decode("utf-8")
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as exc:
        body = ""
        try:
            body = exc.read().decode("utf-8", errors="ignore")
            err_json = json.loads(body)
            detail = err_json.get("error", {}).get("message") or body[:160]
        except Exception:
            detail = body[:160] or exc.reason
        raise RuntimeError(f"Google Calendar API HTTP {exc.code}: {detail}")
    except urllib.error.URLError as exc:
        raise RuntimeError(f"Network error contacting Google Calendar: {exc.reason}")


def extract_meeting_link(ev: dict) -> tuple[str, str]:
    """Return (url, provider_label) if event has a video call link."""
    hangout = ev.get("hangoutLink")
    if hangout:
        return hangout, "Google Meet"

    conf = ev.get("conferenceData") or {}
    for ep in conf.get("entryPoints") or []:
        if ep.get("entryPointType") == "video" and ep.get("uri"):
            uri = ep["uri"]
            for label, pat in MEET_PATTERNS:
                if pat.search(uri):
                    return uri, label
            return uri, "Video Call"

    blob = f"{ev.get('location', '')}\n{ev.get('description', '')}"
    for label, pat in MEET_PATTERNS:
        m = pat.search(blob)
        if m:
            return m.group(0).rstrip(".,);"), label

    return "", ""


def parse_iso_local(iso_str: str, local_tz: dt.tzinfo) -> dt.datetime:
    # Handle trailing 'Z'
    if iso_str.endswith("Z"):
        iso_str = iso_str[:-1] + "+00:00"
    parsed = dt.datetime.fromisoformat(iso_str)
    if parsed.tzinfo is None:
        return parsed.replace(tzinfo=local_tz)
    return parsed.astimezone(local_tz)


def normalize_event(ev: dict, cal: dict, local_tz: dt.tzinfo) -> dict | None:
    if ev.get("status") == "cancelled":
        return None

    start_obj = ev.get("start") or {}
    end_obj = ev.get("end") or {}
    meet_url, meet_label = extract_meeting_link(ev)

    if "date" in start_obj:
        # All-day event
        start_d = dt.date.fromisoformat(start_obj["date"])
        end_d_excl = dt.date.fromisoformat(end_obj.get("date", start_obj["date"]))
        if end_d_excl <= start_d:
            end_d_excl = start_d + dt.timedelta(days=1)

        date_keys = []
        cur = start_d
        # Cap expansion at 31 days to avoid huge payloads
        while cur < end_d_excl and len(date_keys) < 31:
            date_keys.append(cur.isoformat())
            cur += dt.timedelta(days=1)

        start_dt = dt.datetime.combine(start_d, dt.time.min, tzinfo=local_tz)
        end_dt = dt.datetime.combine(end_d_excl, dt.time.min, tzinfo=local_tz)

        return {
            "id": ev.get("id", ""),
            "calendarId": cal["id"],
            "calendarName": cal["summary"],
            "color": cal["color"],
            "title": ev.get("summary") or "(No title)",
            "allDay": True,
            "startIso": start_d.isoformat(),
            "endIso": end_d_excl.isoformat(),
            "startEpoch": int(start_dt.timestamp()),
            "endEpoch": int(end_dt.timestamp()),
            "dateKey": start_d.isoformat(),
            "dateKeys": date_keys,
            "startTime": "All day",
            "endTime": "",
            "location": (ev.get("location") or "").strip(),
            "description": (ev.get("description") or "").strip()[:240],
            "meetUrl": meet_url,
            "meetLabel": meet_label,
            "htmlLink": ev.get("htmlLink") or "https://calendar.google.com",
            "status": ev.get("status", "confirmed"),
        }

    if "dateTime" not in start_obj:
        return None

    start_dt = parse_iso_local(start_obj["dateTime"], local_tz)
    end_dt = parse_iso_local(end_obj.get("dateTime", start_obj["dateTime"]), local_tz)
    if end_dt < start_dt:
        end_dt = start_dt

    date_keys = []
    cur = start_dt.date()
    last_d = end_dt.date()
    # If an event ends at exactly 00:00 the next day, don't duplicate onto next day
    if end_dt.time() == dt.time.min and last_d > cur:
        last_d = last_d - dt.timedelta(days=1)
    while cur <= last_d and len(date_keys) < 31:
        date_keys.append(cur.isoformat())
        cur += dt.timedelta(days=1)

    return {
        "id": ev.get("id", ""),
        "calendarId": cal["id"],
        "calendarName": cal["summary"],
        "color": cal["color"],
        "title": ev.get("summary") or "(No title)",
        "allDay": False,
        "startIso": start_dt.isoformat(),
        "endIso": end_dt.isoformat(),
        "startEpoch": int(start_dt.timestamp()),
        "endEpoch": int(end_dt.timestamp()),
        "dateKey": start_dt.date().isoformat(),
        "dateKeys": date_keys,
        "startTime": start_dt.strftime("%H:%M"),
        "endTime": end_dt.strftime("%H:%M"),
        "location": (ev.get("location") or "").strip(),
        "description": (ev.get("description") or "").strip()[:240],
        "meetUrl": meet_url,
        "meetLabel": meet_label,
        "htmlLink": ev.get("htmlLink") or "https://calendar.google.com",
        "status": ev.get("status", "confirmed"),
    }


def cmd_fetch(args: argparse.Namespace) -> dict:
    account_path, account_email = find_goa_google_account()
    token = get_goa_access_token(account_path)

    cal_resp = api_request(token, "/users/me/calendarList?showHidden=false&minAccessRole=freeBusyReader")
    calendars = []
    for item in cal_resp.get("items") or []:
        if item.get("deleted"):
            continue
        selected = item.get("selected", True)
        if not selected and not item.get("primary"):
            continue
        role = item.get("accessRole", "reader")
        calendars.append(
            {
                "id": item["id"],
                "summary": item.get("summaryOverride") or item.get("summary") or item["id"],
                "color": item.get("backgroundColor") or "#28eaff",
                "primary": bool(item.get("primary", False)),
                "writable": role in ("owner", "writer"),
            }
        )

    # Sort primary calendar first, then alphabetically
    calendars.sort(key=lambda c: (not c["primary"], c["summary"].lower()))

    now_local = dt.datetime.now().astimezone()
    local_tz = now_local.tzinfo or dt.timezone.utc
    start_window = dt.datetime.combine(
        now_local.date() - dt.timedelta(days=args.past_days),
        dt.time.min,
        tzinfo=local_tz,
    )
    end_window = dt.datetime.combine(
        now_local.date() + dt.timedelta(days=args.days),
        dt.time.max.replace(microsecond=0),
        tzinfo=local_tz,
    )

    query = urllib.parse.urlencode(
        {
            "singleEvents": "true",
            "orderBy": "startTime",
            "timeMin": start_window.isoformat(),
            "timeMax": end_window.isoformat(),
            "maxResults": "250",
        }
    )

    def fetch_cal(cal: dict) -> list[dict]:
        cal_id_enc = urllib.parse.quote(cal["id"], safe="")
        try:
            resp = api_request(token, f"/calendars/{cal_id_enc}/events?{query}")
        except RuntimeError:
            return []
        result = []
        for ev in resp.get("items") or []:
            norm = normalize_event(ev, cal, local_tz)
            if norm:
                result.append(norm)
        return result

    all_events: list[dict] = []
    with concurrent.futures.ThreadPoolExecutor(max_workers=min(8, max(1, len(calendars)))) as pool:
        for batch in pool.map(fetch_cal, calendars):
            all_events.extend(batch)

    # Sort: all-day first on the same day, then chronological startEpoch
    all_events.sort(key=lambda e: (e["dateKey"], not e["allDay"], e["startEpoch"], e["title"].lower()))

    return {
        "ok": True,
        "account": account_email,
        "fetchedAt": int(now_local.timestamp()),
        "todayKey": now_local.date().isoformat(),
        "calendars": calendars,
        "events": all_events,
    }


def cmd_create(args: argparse.Namespace) -> dict:
    account_path, _ = find_goa_google_account()
    token = get_goa_access_token(account_path)

    now_local = dt.datetime.now().astimezone()
    local_tz = now_local.tzinfo or dt.timezone.utc
    date_obj = dt.date.fromisoformat(args.date) if args.date else now_local.date()

    body: dict = {
        "summary": args.title.strip(),
    }
    if args.location:
        body["location"] = args.location.strip()
    if args.description:
        body["description"] = args.description.strip()

    if args.all_day or not args.start:
        body["start"] = {"date": date_obj.isoformat()}
        body["end"] = {"date": (date_obj + dt.timedelta(days=1)).isoformat()}
    else:
        hh, mm = [int(p) for p in args.start.strip().split(":", 1)]
        start_dt = dt.datetime.combine(date_obj, dt.time(hh, mm), tzinfo=local_tz)
        end_dt = start_dt + dt.timedelta(minutes=max(5, args.duration))
        body["start"] = {"dateTime": start_dt.isoformat()}
        body["end"] = {"dateTime": end_dt.isoformat()}

    cal_id = args.calendar or "primary"
    cal_id_enc = urllib.parse.quote(cal_id, safe="")
    path = f"/calendars/{cal_id_enc}/events"

    if args.meet:
        body["conferenceData"] = {
            "createRequest": {
                "requestId": uuid.uuid4().hex,
                "conferenceSolutionKey": {"type": "hangoutsMeet"},
            }
        }
        path += "?conferenceDataVersion=1"

    created = api_request(token, path, method="POST", payload=body)
    return {
        "ok": True,
        "id": created.get("id", ""),
        "htmlLink": created.get("htmlLink", "https://calendar.google.com"),
        "meetUrl": created.get("hangoutLink", ""),
    }


def main() -> int:
    parser = argparse.ArgumentParser(description="GOA Google Calendar bridge for Quickshell")
    sub = parser.add_subparsers(dest="cmd", required=True)

    p_fetch = sub.add_parser("fetch", help="Fetch calendars and events as JSON")
    p_fetch.add_argument("--days", type=int, default=45, help="Future days to fetch (default: 45)")
    p_fetch.add_argument("--past-days", type=int, default=7, help="Past days to fetch for month view (default: 7)")

    p_create = sub.add_parser("create", help="Create a new Google Calendar event")
    p_create.add_argument("--title", required=True)
    p_create.add_argument("--date", default="", help="YYYY-MM-DD (defaults to today)")
    p_create.add_argument("--start", default="", help="HH:MM 24h (omit for all-day)")
    p_create.add_argument("--duration", type=int, default=60, help="Duration in minutes")
    p_create.add_argument("--calendar", default="primary")
    p_create.add_argument("--location", default="")
    p_create.add_argument("--description", default="")
    p_create.add_argument("--all-day", action="store_true")
    p_create.add_argument("--meet", action="store_true")

    args = parser.parse_args()
    try:
        res = cmd_fetch(args) if args.cmd == "fetch" else cmd_create(args)
        print(json.dumps(res, ensure_ascii=False))
        return 0
    except Exception as exc:
        print(json.dumps({"ok": False, "error": str(exc)}, ensure_ascii=False))
        return 1


if __name__ == "__main__":
    sys.exit(main())
