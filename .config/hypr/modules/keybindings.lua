-- Window, workspace, and Quickshell keybindings (aligned with macOS .aerospace.toml + Vicinae).
-- Every `description = "Category: Label"` automatically populates the live Shortcuts Sheet (Super+?).
-- Modifier layers:
--   Super (Cmd)      : macOS-style app editing via xremap (Alacritty keeps native Ctrl + Super+C/V)
--   Alt (Option)     : Window & workspace management + existing apps (matches .aerospace.toml)
--   Super + Space/Tab: Launcher & Workspace Overview
--   Super + Shift    : Quickshell overlays & shell tools
--   Super + Ctrl     : Media controls & Lock (matches macOS Vicinae media layer)
local programs = require("modules.programs")
local workspaces = require("modules.workspaces")

local wmMod = "ALT"
local shellMod = "SUPER + SHIFT"
local mediaMod = "SUPER + CTRL"
local nixBin = (os.getenv("HOME") or "") .. "/.nix-profile/bin"
local qs = nixBin .. "/quickshell"
local qsConfig = (os.getenv("HOME") or "") .. "/.config/quickshell/shell.qml"
local function qsIpc(fn)
    return hl.dsp.exec_cmd(qs .. " ipc -p " .. qsConfig .. " call shell " .. fn)
end

-- Existing Applications (matching .aerospace.toml)
hl.bind(wmMod .. " + A", hl.dsp.exec_cmd(programs.terminal),    { description = "Apps: Open Alacritty terminal" })
hl.bind(wmMod .. " + E", hl.dsp.exec_cmd(programs.fileManager), { description = "Apps: Open Files (Nautilus)" })

-- Quickshell overlays (Launcher on Super+Space, Overview on Super+Tab, other overlays on Super+Shift)
hl.bind("SUPER + space",              qsIpc("toggleLauncher"),      { description = "Shell: Open Launcher (apps, windows, calc, commands)" })
hl.bind(shellMod .. " + D",           qsIpc("toggleControlCenter"), { description = "Shell: Pin / unpin Control Center" })
hl.bind("SUPER + Tab",                qsIpc("toggleOverview"),      { description = "Shell: Workspace & Window Overview" })
hl.bind(shellMod .. " + B",           qsIpc("toggleBluetooth"),     { description = "Shell: Bluetooth Device Manager" })
hl.bind(shellMod .. " + A",           qsIpc("toggleMixer"),         { description = "Shell: Sound Mixer" })
hl.bind(shellMod .. " + N",           qsIpc("toggleNotifications"), { description = "Shell: Notification Center" })
hl.bind(shellMod .. " + V",           qsIpc("toggleClipboard"),     { description = "Shell: Clipboard History" })
hl.bind(shellMod .. " + S",           qsIpc("toggleSnippets"),      { description = "Shell: Text Snippets & Auto-Expand" })
hl.bind(shellMod .. " + C",           qsIpc("toggleCalendar"),      { description = "Shell: Google Calendar & Schedule" })
hl.bind(shellMod .. " + P",           qsIpc("toggleDisplays"),      { description = "Shell: Displays & Monitor Arrangement" })
hl.bind(shellMod .. " + M",           qsIpc("togglePower"),         { description = "Shell: Power & Session Menu" })
hl.bind(mediaMod .. " + L",           hl.dsp.exec_cmd("loginctl lock-session"), { description = "Shell: Lock screen" })
hl.bind(mediaMod .. " + SHIFT + F",   qsIpc("toggleBar"),           { description = "Shell: Show / hide Top Pill" })
hl.bind(shellMod .. " + slash",       qsIpc("toggleShortcuts"),     { description = "Shell: Show Shortcuts Sheet" })

-- Screenshots & color picker (saves to ~/Pictures/Screenshots and copies to clipboard)
local shotRegion = "PATH=\"" .. nixBin .. ":$PATH\" sh -c 'mkdir -p \"$HOME/Pictures/Screenshots\" && FILE=\"$HOME/Pictures/Screenshots/shot-$(date +%Y%m%d-%H%M%S).png\" && GEOM=\"$(slurp)\" && [ -n \"$GEOM\" ] && grim -g \"$GEOM\" - | tee \"$FILE\" | wl-copy && notify-send \"Screenshot saved\" \"Copied & saved to $(basename \"$FILE\")\"'"
local shotScreen = "PATH=\"" .. nixBin .. ":$PATH\" sh -c 'mkdir -p \"$HOME/Pictures/Screenshots\" && FILE=\"$HOME/Pictures/Screenshots/shot-$(date +%Y%m%d-%H%M%S).png\" && grim - | tee \"$FILE\" | wl-copy && notify-send \"Screenshot saved\" \"Copied & saved to $(basename \"$FILE\")\"'"
local pickColor  = "PATH=\"" .. nixBin .. ":$PATH\" sh -c 'COLOR=\"$(hyprpicker -a)\" && [ -n \"$COLOR\" ] && notify-send \"Color copied\" \"$COLOR\"'"

hl.bind(shellMod .. " + 4",                  hl.dsp.exec_cmd(shotRegion), { description = "Capture: Region screenshot (clipboard & file)" })
hl.bind(wmMod .. " + bracketright",          hl.dsp.exec_cmd(shotRegion), { description = "Capture: Region screenshot (clipboard & file)" })
hl.bind(shellMod .. " + 3",                  hl.dsp.exec_cmd(shotScreen), { description = "Capture: Fullscreen screenshot (clipboard & file)" })
hl.bind(wmMod .. " + SHIFT + bracketright",  hl.dsp.exec_cmd(shotScreen), { description = "Capture: Fullscreen screenshot (clipboard & file)" })
hl.bind(shellMod .. " + 0",                  hl.dsp.exec_cmd(pickColor),  { description = "Capture: Pick screen hex color" })

-- Smart close: short press closes gracefully; long press force-kills hung windows
local closeShortcut = wmMod .. " + Q"
local closeTarget
hl.bind(closeShortcut, function()
    closeTarget = hl.get_active_window()
end, { dont_inhibit = true, description = "Windows: Close window (hold to force kill)" })
hl.bind(closeShortcut, function()
    local window = closeTarget
    closeTarget = nil
    if window and window.mapped and window.pid > 1 then
        hl.dispatch(hl.dsp.window.kill({ window = window }))
    end
end, { long_press = true, dont_inhibit = true })
hl.bind(closeShortcut, function()
    local window = closeTarget
    closeTarget = nil
    if window and window.mapped then
        hl.dispatch(hl.dsp.window.close({ window = window }))
    end
end, { release = true, dont_inhibit = true })

-- Window state & layout (matches .aerospace.toml on Alt)
hl.bind(wmMod .. " + F",     hl.dsp.window.fullscreen({ action = "toggle", mode = "fullscreen" }), { description = "Windows: Toggle fullscreen" })
hl.bind(wmMod .. " + T",     hl.dsp.window.float({ action = "toggle" }),                           { description = "Windows: Toggle floating" })
hl.bind(wmMod .. " + P",     hl.dsp.window.pseudo(),                                               { description = "Windows: Toggle pseudo-tiling" })
hl.bind(wmMod .. " + slash", hl.dsp.layout("togglesplit"),                                         { description = "Windows: Flip split direction" })

-- Exit Hyprland session cleanly back to GDM
hl.bind(mediaMod .. " + SHIFT + M", hl.dsp.exec_cmd("uwsm stop || hyprctl dispatch exit"), { description = "Shell: Exit Hyprland back to login screen" })

-- Focus & move windows (Vim H/J/K/L matching .aerospace.toml; leaves Alt+Left/Right free for macOS word navigation)
for _, pair in ipairs({
    { "H", "left" },
    { "L", "right" },
    { "K", "up" },
    { "J", "down" },
}) do
    hl.bind(wmMod .. " + " .. pair[1],           hl.dsp.focus({ direction = pair[2] }),       { description = "Windows: Focus " .. pair[2] })
    hl.bind(wmMod .. " + SHIFT + " .. pair[1],   hl.dsp.window.move({ direction = pair[2] }), { description = "Windows: Move window " .. pair[2] })
end

-- Dynamic per-monitor workspace stepping (+ Shift carries active window)
-- Both CTRL+ALT and SUPER+ALT bind identically so holding Ctrl+Alt across GUI <-> Alacritty
-- (where xremap swaps Super<->Ctrl) never misfires.
hl.bind(wmMod .. " + Page_Up",          function() workspaces.step(-1) end,       { description = "Workspaces: Previous workspace" })
hl.bind(wmMod .. " + Page_Down",        function() workspaces.step(1) end,        { description = "Workspaces: Next workspace" })
hl.bind("CTRL + ALT + left",            function() workspaces.step(-1) end,       { description = "Workspaces: Previous workspace" })
hl.bind("CTRL + ALT + right",           function() workspaces.step(1) end,        { description = "Workspaces: Next workspace" })
hl.bind("SUPER + ALT + left",           function() workspaces.step(-1) end,       { description = "hidden: Previous workspace (xremap alias)" })
hl.bind("SUPER + ALT + right",          function() workspaces.step(1) end,        { description = "hidden: Next workspace (xremap alias)" })
hl.bind(wmMod .. " + SHIFT + Page_Up",  function() workspaces.step(-1, true) end, { description = "Workspaces: Carry window to previous workspace" })
hl.bind(wmMod .. " + SHIFT + Page_Down",function() workspaces.step(1, true) end,  { description = "Workspaces: Carry window to next workspace" })
hl.bind("CTRL + ALT + SHIFT + left",    function() workspaces.step(-1, true) end, { description = "Workspaces: Carry window to previous workspace" })
hl.bind("CTRL + ALT + SHIFT + right",   function() workspaces.step(1, true) end,  { description = "Workspaces: Carry window to next workspace" })
hl.bind("SUPER + ALT + SHIFT + left",   function() workspaces.step(-1, true) end, { description = "hidden: Carry window previous (xremap alias)" })
hl.bind("SUPER + ALT + SHIFT + right",  function() workspaces.step(1, true) end,  { description = "hidden: Carry window next (xremap alias)" })

-- Create a brand-new workspace left/right (between workspaces) with focused app,
-- or reorder the entire current workspace left/right (pure Alt chords, invariant under xremap)
hl.bind(wmMod .. " + comma",            function() workspaces.insertAndCarry(-1) end, { description = "Workspaces: Move window to new workspace left" })
hl.bind(wmMod .. " + period",           function() workspaces.insertAndCarry(1) end,  { description = "Workspaces: Move window to new workspace right" })
hl.bind(wmMod .. " + SHIFT + comma",    function() workspaces.reorder(-1) end,        { description = "Workspaces: Reorder current workspace left" })
hl.bind(wmMod .. " + SHIFT + period",   function() workspaces.reorder(1) end,         { description = "Workspaces: Reorder current workspace right" })

-- Multi-monitor focus, move app, move whole workspace, and swap monitors
hl.bind(wmMod .. " + O",                function() workspaces.focusMonitor(1) end,                   { description = "Workspaces: Focus next monitor" })
hl.bind(wmMod .. " + SHIFT + O",        function() workspaces.moveWindowToMonitor() end,             { description = "Workspaces: Move focused app to next monitor" })
hl.bind(wmMod .. " + SHIFT + Tab",      function() workspaces.moveWorkspaceToMonitor(nil, nil, true) end, { description = "Workspaces: Move current workspace to next monitor" })
hl.bind("CTRL + ALT + O",               function() workspaces.swapMonitors() end,                    { description = "Workspaces: Swap all workspaces between monitors" })
hl.bind("SUPER + ALT + O",              function() workspaces.swapMonitors() end,                    { description = "hidden: Swap all workspaces between monitors (xremap alias)" })

-- Select workspace 1..9 or carry active window to 1..10 (key 0 = 10th; matches .aerospace.toml on Alt)
for i = 1, 10 do
    local key = i % 10
    if key ~= 0 then
        hl.bind(wmMod .. " + " .. key, function() workspaces.select(i) end, { description = "Workspaces: Switch to workspace " .. i })
    end
    hl.bind(wmMod .. " + SHIFT + " .. key, function() workspaces.select(i, true) end, { description = "Workspaces: Carry window to workspace " .. i })
end

-- Special scratchpad workspace
hl.bind(wmMod .. " + S",         hl.dsp.workspace.toggle_special("magic"),         { description = "Workspaces: Toggle scratchpad overlay" })
hl.bind(wmMod .. " + SHIFT + S", hl.dsp.window.move({ workspace = "special:magic" }), { description = "Workspaces: Send window to scratchpad" })

-- Scroll wheel workspace switching (carries window if currently dragging)
local wheelSwitchPending = false
local grabbedWindow

local function windowBeingDragged()
    if grabbedWindow and grabbedWindow.mapped and grabbedWindow.floating then
        return grabbedWindow
    end
end

for direction, wheel in pairs({ [-1] = "mouse_up", [1] = "mouse_down" }) do
    local label = direction == -1 and "Workspaces: Previous workspace (scroll)" or "Workspaces: Next workspace (scroll)"
    hl.bind(wmMod .. " + " .. wheel, function()
        if wheelSwitchPending then return end
        wheelSwitchPending = true
        hl.timer(function() wheelSwitchPending = false end, { timeout = 300, type = "oneshot" })
        local window = windowBeingDragged()
        if window then
            local cursor = hl.get_cursor_pos()
            workspaces.step(direction, true, window)
            local current = hl.get_cursor_pos()
            if cursor and current and (cursor.x ~= current.x or cursor.y ~= current.y) then
                hl.dispatch(hl.dsp.cursor.move(cursor))
            end
        else
            workspaces.step(direction)
        end
    end, { description = label })
end

-- Move/resize windows with Alt + LMB / RMB drag (replays short clicks; leaves Super+Click free for apps)
local function bindWindowMouse(button, action, movesWindow, desc)
    local dragging = false
    hl.bind(wmMod .. " + " .. button, function()
        if dragging then
            dragging = false
            grabbedWindow = nil
            hl.dispatch(action)
            return
        end
        dragging = true
        local result = hl.dispatch(action)
        grabbedWindow = movesWindow and result.ok and not result.pass_event and hl.get_active_window() or nil
    end, { mouse = true, description = desc })

    local press = hl.dsp.send_key_state({ mods = "", key = button, state = "down" })
    local release = hl.dsp.send_key_state({ mods = "", key = button, state = "up" })
    hl.bind(wmMod .. " + " .. button, function()
        hl.dispatch(press)
        hl.dispatch(release)
    end, { click = true, non_consuming = true })
end

bindWindowMouse("mouse:272", hl.dsp.window.drag(),   true,  "Windows: Drag / move window (mouse)")
bindWindowMouse("mouse:273", hl.dsp.window.resize(), false, "Windows: Resize window (mouse)")
hl.on("input.keyboard.key", function() grabbedWindow = nil end)

-- Audio, brightness, and media controls
hl.bind("XF86AudioRaiseVolume",  hl.dsp.exec_cmd("wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+"), { locked = true, repeating = true, description = "Media: Volume up +5%" })
hl.bind("XF86AudioLowerVolume",  hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"),      { locked = true, repeating = true, description = "Media: Volume down -5%" })
hl.bind("XF86AudioMute",         hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"),     { locked = true, repeating = true, description = "Media: Toggle audio mute" })
hl.bind("XF86AudioMicMute",      hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"),   { locked = true, repeating = true, description = "Media: Toggle microphone mute" })
hl.bind("XF86MonBrightnessUp",   hl.dsp.exec_cmd(nixBin .. "/brightnessctl set +5%"),               { locked = true, repeating = true, description = "Media: Brightness up +5%" })
hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd(nixBin .. "/brightnessctl set 5%-"),               { locked = true, repeating = true, description = "Media: Brightness down -5%" })

hl.bind("XF86AudioPlay",         qsIpc("mediaPlayPause"), { locked = true, description = "Media: Play / Pause" })
hl.bind("XF86AudioPause",        qsIpc("mediaPlayPause"), { locked = true })
hl.bind("XF86AudioNext",         qsIpc("mediaNext"),      { locked = true, description = "Media: Next track" })
hl.bind("XF86AudioPrev",         qsIpc("mediaPrev"),      { locked = true, description = "Media: Previous track" })

hl.bind(mediaMod .. " + N",             qsIpc("mediaNowPlaying"),   { description = "Media: Show Now Playing preview" })
hl.bind(mediaMod .. " + Return",        qsIpc("mediaPlayPause"),    { locked = true, description = "Media: Play / Pause" })
hl.bind(mediaMod .. " + right",         qsIpc("mediaNext"),         { locked = true, description = "Media: Next track" })
hl.bind(mediaMod .. " + left",          qsIpc("mediaPrev"),         { locked = true, description = "Media: Previous track" })
hl.bind(mediaMod .. " + SHIFT + right", qsIpc("mediaSeekForward"),  { repeating = true, description = "Media: Seek forward +10s" })
hl.bind(mediaMod .. " + SHIFT + left",  qsIpc("mediaSeekBackward"), { repeating = true, description = "Media: Seek backward -10s" })
