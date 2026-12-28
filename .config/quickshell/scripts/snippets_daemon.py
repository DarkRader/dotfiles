#!/usr/bin/env python3
"""
Raycast-style global text snippet expander for Hyprland (Wayland).

Reads keystrokes passively (without grabbing) from xremap's virtual keyboard
(falling back to physical keyboards if xremap is not running) and expands
matching triggers (e.g. `!gmail` -> `artyom.20century@gmail.com`) via `wtype`
over Wayland's virtual-keyboard protocol.

Because expansion uses `wtype` rather than `/dev/uinput` or the clipboard:
  - xremap never grabs or remaps the expanded output
  - cliphist clipboard history is never polluted
  - works across GUI apps, Flatpaks, and terminals (Alacritty)
  - respects Hyprland active keyboard layout (only expands on English layout)
"""

import json
import os
import select
import shutil
import socket
import subprocess
import sys
import threading
import time
from pathlib import Path

import evdev
from evdev import ecodes

XDG_CONFIG_HOME = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config"))
XDG_STATE_HOME = Path(os.environ.get("XDG_STATE_HOME", Path.home() / ".local/state"))
SNIPPETS_FILE = XDG_CONFIG_HOME / "quickshell" / "snippets.json"
PAUSE_MARKER = XDG_STATE_HOME / "quickshell" / "snippets-paused"

WTYPE_BIN = shutil.which("wtype") or str(Path.home() / ".nix-profile/bin/wtype")

# US QWERTY keycode -> (unshifted, shifted)
KEYMAP = {
    ecodes.KEY_1: ("1", "!"),
    ecodes.KEY_2: ("2", "@"),
    ecodes.KEY_3: ("3", "#"),
    ecodes.KEY_4: ("4", "$"),
    ecodes.KEY_5: ("5", "%"),
    ecodes.KEY_6: ("6", "^"),
    ecodes.KEY_7: ("7", "&"),
    ecodes.KEY_8: ("8", "*"),
    ecodes.KEY_9: ("9", "("),
    ecodes.KEY_0: ("0", ")"),
    ecodes.KEY_MINUS: ("-", "_"),
    ecodes.KEY_EQUAL: ("=", "+"),
    ecodes.KEY_Q: ("q", "Q"),
    ecodes.KEY_W: ("w", "W"),
    ecodes.KEY_E: ("e", "E"),
    ecodes.KEY_R: ("r", "R"),
    ecodes.KEY_T: ("t", "T"),
    ecodes.KEY_Y: ("y", "Y"),
    ecodes.KEY_U: ("u", "U"),
    ecodes.KEY_I: ("i", "I"),
    ecodes.KEY_O: ("o", "O"),
    ecodes.KEY_P: ("p", "P"),
    ecodes.KEY_LEFTBRACE: ("[", "{"),
    ecodes.KEY_RIGHTBRACE: ("]", "}"),
    ecodes.KEY_A: ("a", "A"),
    ecodes.KEY_S: ("s", "S"),
    ecodes.KEY_D: ("d", "D"),
    ecodes.KEY_F: ("f", "F"),
    ecodes.KEY_G: ("g", "G"),
    ecodes.KEY_H: ("h", "H"),
    ecodes.KEY_J: ("j", "J"),
    ecodes.KEY_K: ("k", "K"),
    ecodes.KEY_L: ("l", "L"),
    ecodes.KEY_SEMICOLON: (";", ":"),
    ecodes.KEY_APOSTROPHE: ("'", '"'),
    ecodes.KEY_GRAVE: ("`", "~"),
    ecodes.KEY_BACKSLASH: ("\\", "|"),
    ecodes.KEY_Z: ("z", "Z"),
    ecodes.KEY_X: ("x", "X"),
    ecodes.KEY_C: ("c", "C"),
    ecodes.KEY_V: ("v", "V"),
    ecodes.KEY_B: ("b", "B"),
    ecodes.KEY_N: ("n", "N"),
    ecodes.KEY_M: ("m", "M"),
    ecodes.KEY_COMMA: (",", "<"),
    ecodes.KEY_DOT: (".", ">"),
    ecodes.KEY_SLASH: ("/", "?"),
    ecodes.KEY_SPACE: (" ", " "),
}

SHIFT_KEYS = {ecodes.KEY_LEFTSHIFT, ecodes.KEY_RIGHTSHIFT}
MOD_KEYS = {
    ecodes.KEY_LEFTCTRL,
    ecodes.KEY_RIGHTCTRL,
    ecodes.KEY_LEFTALT,
    ecodes.KEY_RIGHTALT,
    ecodes.KEY_LEFTMETA,
    ecodes.KEY_RIGHTMETA,
}
RESET_KEYS = {
    ecodes.KEY_ENTER,
    ecodes.KEY_KPENTER,
    ecodes.KEY_TAB,
    ecodes.KEY_ESC,
    ecodes.KEY_LEFT,
    ecodes.KEY_RIGHT,
    ecodes.KEY_UP,
    ecodes.KEY_DOWN,
    ecodes.KEY_HOME,
    ecodes.KEY_END,
    ecodes.KEY_PAGEUP,
    ecodes.KEY_PAGEDOWN,
    ecodes.KEY_DELETE,
}

# Characters that may legally precede a trigger (word boundary)
BOUNDARY_CHARS = set(" \t\n([{\"'<,:;=/\\|-")


class SnippetStore:
    def __init__(self, path: Path):
        self.path = path
        self._mtime = -1.0
        self.enabled = True
        self.snippets: list[tuple[str, str]] = []
        self.max_trigger_len = 0

    def reload_if_changed(self):
        try:
            st = self.path.stat()
            mtime = st.st_mtime
        except FileNotFoundError:
            self.enabled = True
            self.snippets = []
            self.max_trigger_len = 0
            self._mtime = -1.0
            return

        if mtime == self._mtime:
            return
        self._mtime = mtime
        try:
            data = json.loads(self.path.read_text(encoding="utf-8"))
        except Exception as exc:
            print(f"snippets: failed to parse {self.path}: {exc}", file=sys.stderr, flush=True)
            return

        self.enabled = bool(data.get("enabled", True))
        pairs = []
        for item in data.get("snippets", []):
            trig = str(item.get("trigger", "")).strip()
            content = str(item.get("content", ""))
            if trig and content:
                pairs.append((trig, content))
        # Longest trigger first so `!gmailwork` matches before `!gmail`
        pairs.sort(key=lambda p: len(p[0]), reverse=True)
        self.snippets = pairs
        self.max_trigger_len = max((len(p[0]) for p in pairs), default=0)


class HyprTracker:
    """Tracks active keyboard layout and window focus changes via Hyprland IPC."""

    def __init__(self, on_window_change):
        self.is_english = True
        self._on_window_change = on_window_change
        self._init_layout()
        t = threading.Thread(target=self._watch_socket, daemon=True)
        t.start()

    @staticmethod
    def _layout_is_english(layout_name: str) -> bool:
        low = layout_name.lower()
        if not low:
            return True
        return "english" in low or low == "us" or low.startswith("us ")

    def refresh_layout(self) -> bool:
        try:
            out = subprocess.check_output(["hyprctl", "devices", "-j"], timeout=2, text=True)
            devs = json.loads(out)
            for kb in devs.get("keyboards", []):
                if kb.get("main") or kb.get("name") == "xremap":
                    keymap = kb.get("active_keymap", "")
                    if keymap:
                        self.is_english = self._layout_is_english(keymap)
                        return self.is_english
        except Exception:
            self.is_english = True
        return self.is_english

    def _init_layout(self):
        self.refresh_layout()

    def _watch_socket(self):
        sig = os.environ.get("HYPRLAND_INSTANCE_SIGNATURE")
        runtime = os.environ.get("XDG_RUNTIME_DIR", f"/run/user/{os.getuid()}")
        if not sig:
            return
        sock_path = os.path.join(runtime, "hypr", sig, ".socket2.sock")
        while True:
            try:
                with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as s:
                    s.connect(sock_path)
                    buf = b""
                    while True:
                        chunk = s.recv(4096)
                        if not chunk:
                            break
                        buf += chunk
                        while b"\n" in buf:
                            line, buf = buf.split(b"\n", 1)
                            text = line.decode("utf-8", errors="ignore")
                            if text.startswith("activelayout>>"):
                                parts = text[len("activelayout>>"):].split(",", 1)
                                if len(parts) == 2:
                                    kb_name = parts[0].lower()
                                    if "xremap" in kb_name or "at-translated" in kb_name or "mx-keys" in kb_name:
                                        self.is_english = self._layout_is_english(parts[1])
                            elif text.startswith("activewindow>>") or text.startswith("workspace>>"):
                                self._on_window_change()
            except Exception:
                time.sleep(2.0)


def find_keyboard_devices() -> list[evdev.InputDevice]:
    """
    Prefer xremap's virtual keyboard when active (since xremap grabs physical
    keyboards with EVIOCGRAB). Fall back to all physical keyboards otherwise.
    """
    xremap_devs = []
    other_kbs = []
    for path in sorted(evdev.list_devices()):
        try:
            dev = evdev.InputDevice(path)
        except Exception:
            continue
        caps = dev.capabilities()
        if ecodes.EV_KEY not in caps:
            dev.close()
            continue
        keys = set(caps[ecodes.EV_KEY])
        # Must look like a real typing keyboard (has letters + backspace)
        if not ({ecodes.KEY_A, ecodes.KEY_Z, ecodes.KEY_BACKSPACE} <= keys):
            dev.close()
            continue
        if dev.name == "xremap":
            xremap_devs.append(dev)
        else:
            other_kbs.append(dev)

    if xremap_devs:
        for d in other_kbs:
            d.close()
        return xremap_devs
    return other_kbs


def expand_text(trigger: str, replacement: str):
    """Erase `len(trigger)` chars and type `replacement` via Wayland virtual keyboard."""
    # Small pause so the final trigger key release settles in the focused app
    time.sleep(0.03)
    lines = replacement.split("\n")
    first_cmd = [WTYPE_BIN, "-d", "2"]
    for _ in range(len(trigger)):
        first_cmd.extend(["-k", "BackSpace"])
    if lines[0]:
        first_cmd.extend(["--", lines[0]])
    try:
        res = subprocess.run(first_cmd, check=False, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, text=True, timeout=5)
        if res.returncode != 0:
            print(f"snippets: wtype exited {res.returncode} for {trigger}: {res.stderr.strip()}", file=sys.stderr, flush=True)
            return
        for line in lines[1:]:
            subprocess.run([WTYPE_BIN, "-k", "Return"], check=False, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=5)
            if line:
                subprocess.run([WTYPE_BIN, "-d", "2", "--", line], check=False, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=5)
    except Exception as exc:
        print(f"snippets: wtype failed for {trigger}: {exc}", file=sys.stderr, flush=True)


def main():
    store = SnippetStore(SNIPPETS_FILE)
    store.reload_if_changed()

    buffer_lock = threading.Lock()
    typed_buf: list[str] = []
    last_key_ts = 0.0

    def clear_buffer():
        with buffer_lock:
            typed_buf.clear()

    hypr = HyprTracker(clear_buffer)

    devices: dict[int, evdev.InputDevice] = {}
    using_xremap = False
    last_rescan = 0.0
    held_shifts: set[int] = set()
    held_mods: set[int] = set()
    caps_lock = False
    suppress_until = 0.0

    def refresh_devices():
        nonlocal devices, using_xremap, last_rescan
        last_rescan = time.monotonic()
        found = find_keyboard_devices()
        found_has_xremap = any(d.name == "xremap" for d in found)
        existing_paths = {d.path for d in devices.values()}
        new_paths = {d.path for d in found}
        if new_paths == existing_paths and found_has_xremap == using_xremap:
            for d in found:
                d.close()
            return
        for d in devices.values():
            try:
                d.close()
            except Exception:
                pass
        devices = {d.fd: d for d in found}
        using_xremap = found_has_xremap
        names = [f"{d.name} ({d.path})" for d in devices.values()]
        print(f"snippets: listening on {names}", flush=True)

    refresh_devices()

    while True:
        now = time.monotonic()
        if not devices or (now - last_rescan > 5.0 and not using_xremap):
            refresh_devices()
            if not devices:
                time.sleep(1.5)
                continue

        try:
            rlist, _, _ = select.select(list(devices.keys()), [], [], 2.0)
        except (OSError, ValueError):
            refresh_devices()
            continue

        if not rlist:
            # Periodically check if xremap appeared or devices changed
            if time.monotonic() - last_rescan > 5.0:
                refresh_devices()
            continue

        for fd in rlist:
            dev = devices.get(fd)
            if dev is None:
                continue
            try:
                events = list(dev.read())
            except OSError:
                refresh_devices()
                break

            for ev in events:
                if ev.type != ecodes.EV_KEY:
                    continue
                code = ev.code
                val = ev.value  # 0=up, 1=down, 2=repeat

                if code in SHIFT_KEYS:
                    if val == 0:
                        held_shifts.discard(code)
                    else:
                        held_shifts.add(code)
                    continue

                if code in MOD_KEYS:
                    if val == 0:
                        held_mods.discard(code)
                    else:
                        held_mods.add(code)
                        clear_buffer()
                    continue

                if code == ecodes.KEY_CAPSLOCK and val == 1:
                    caps_lock = not caps_lock
                    continue

                # Only process key-down and key-repeat
                if val not in (1, 2):
                    continue

                # Reconcile tracked modifiers against kernel state so xremap window-switch
                # remaps (e.g. Super_L down as Ctrl_L, up as Super_L) can never leave held_mods stuck.
                if held_mods:
                    try:
                        live = set(dev.active_keys())
                        held_mods.intersection_update(live)
                    except OSError:
                        held_mods.clear()
                    if held_mods:
                        clear_buffer()
                        continue

                now = time.monotonic()
                if now < suppress_until:
                    continue

                if code in RESET_KEYS:
                    clear_buffer()
                    continue

                if now - last_key_ts > 5.0:
                    clear_buffer()
                last_key_ts = now

                if code == ecodes.KEY_BACKSPACE:
                    with buffer_lock:
                        if typed_buf:
                            typed_buf.pop()
                    continue

                pair = KEYMAP.get(code)
                if pair is None:
                    clear_buffer()
                    continue

                shifted = bool(held_shifts)
                ch = pair[1] if shifted else pair[0]
                if caps_lock and ch.isalpha():
                    ch = ch.swapcase()

                with buffer_lock:
                    typed_buf.append(ch)
                    if len(typed_buf) > 128:
                        del typed_buf[:-128]
                    snapshot = "".join(typed_buf)

                store.reload_if_changed()
                if not store.enabled or not store.snippets or PAUSE_MARKER.exists():
                    continue

                matched = None
                for trigger, content in store.snippets:
                    if snapshot.endswith(trigger):
                        prefix_idx = len(snapshot) - len(trigger)
                        if prefix_idx == 0 or snapshot[prefix_idx - 1] in BOUNDARY_CHARS:
                            matched = (trigger, content)
                            break

                if matched:
                    # Only verify layout when a trigger actually matches; re-query hyprctl if
                    # cached state says non-English so a stale socket event can never block expansion.
                    if not hypr.is_english and not hypr.refresh_layout():
                        continue
                    trigger, content = matched
                    clear_buffer()
                    suppress_until = time.monotonic() + 0.15
                    expand_text(trigger, content)

            # Reconcile held modifiers/shifts with kernel key state after processing batch
            if held_mods or held_shifts:
                try:
                    live = set(dev.active_keys())
                    held_mods.intersection_update(live)
                    held_shifts.intersection_update(live)
                except OSError:
                    held_mods.clear()
                    held_shifts.clear()


if __name__ == "__main__":
    main()
