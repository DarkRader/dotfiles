-- Window, workspace, and Quickshell keybindings.
-- Every `description = "Category: Label"` automatically populates the live Shortcuts Sheet (Super+?).
-- Super+C and Super+V are intentionally left unbound so Alacritty copy/paste works.
local programs = require("modules.programs")
local workspaces = require("modules.workspaces")

local mainMod = "SUPER"
local nixBin = (os.getenv("HOME") or "") .. "/.nix-profile/bin"
local qs = nixBin .. "/quickshell"
local qsConfig = (os.getenv("HOME") or "") .. "/.config/quickshell/shell.qml"
local function qsIpc(fn)
    return hl.dsp.exec_cmd(qs .. " ipc -p " .. qsConfig .. " call shell " .. fn)
end

-- Applications
hl.bind(mainMod .. " + Return", hl.dsp.exec_cmd(programs.terminal),    { description = "Apps: Open Alacritty terminal" })
hl.bind(mainMod .. " + E",      hl.dsp.exec_cmd(programs.fileManager), { description = "Apps: Open Files (Nautilus)" })

-- Quickshell overlays
hl.bind(mainMod .. " + space",            qsIpc("toggleLauncher"),      { description = "Shell: Open Launcher (apps, windows, calc, commands)" })
hl.bind(mainMod .. " + D",                qsIpc("toggleControlCenter"), { description = "Shell: Pin / unpin Control Center" })
hl.bind(mainMod .. " + Tab",              qsIpc("toggleOverview"),      { description = "Shell: Workspace & Window Overview" })
hl.bind(mainMod .. " + B",                qsIpc("toggleBluetooth"),     { description = "Shell: Bluetooth Device Manager" })
hl.bind(mainMod .. " + A",                qsIpc("toggleMixer"),         { description = "Shell: Sound Mixer" })
hl.bind(mainMod .. " + N",                qsIpc("toggleNotifications"), { description = "Shell: Notification Center" })
hl.bind(mainMod .. " + SHIFT + V",        qsIpc("toggleClipboard"),     { description = "Shell: Clipboard History" })
hl.bind(mainMod .. " + M",                qsIpc("togglePower"),         { description = "Shell: Power & Session Menu" })
hl.bind(mainMod .. " + CTRL + L",         hl.dsp.exec_cmd("loginctl lock-session"), { description = "Shell: Lock screen" })
hl.bind(mainMod .. " + CTRL + SHIFT + F", qsIpc("toggleBar"),           { description = "Shell: Show / hide Top Pill" })
hl.bind(mainMod .. " + SHIFT + slash",    qsIpc("toggleShortcuts"),     { description = "Shell: Show Shortcuts Sheet" })

-- Screenshots & color picker (saves to ~/Pictures/Screenshots and copies to clipboard)
local shotRegion = "PATH=\"" .. nixBin .. ":$PATH\" sh -c 'mkdir -p \"$HOME/Pictures/Screenshots\" && FILE=\"$HOME/Pictures/Screenshots/shot-$(date +%Y%m%d-%H%M%S).png\" && GEOM=\"$(slurp)\" && [ -n \"$GEOM\" ] && grim -g \"$GEOM\" - | tee \"$FILE\" | wl-copy && notify-send \"Screenshot saved\" \"Copied & saved to $(basename \"$FILE\")\"'"
local shotScreen = "PATH=\"" .. nixBin .. ":$PATH\" sh -c 'mkdir -p \"$HOME/Pictures/Screenshots\" && FILE=\"$HOME/Pictures/Screenshots/shot-$(date +%Y%m%d-%H%M%S).png\" && grim - | tee \"$FILE\" | wl-copy && notify-send \"Screenshot saved\" \"Copied & saved to $(basename \"$FILE\")\"'"
local pickColor  = "PATH=\"" .. nixBin .. ":$PATH\" sh -c 'COLOR=\"$(hyprpicker -a)\" && [ -n \"$COLOR\" ] && notify-send \"Color copied\" \"$COLOR\"'"

hl.bind("Print",                    hl.dsp.exec_cmd(shotRegion), { description = "Capture: Region screenshot (clipboard & file)" })
hl.bind(mainMod .. " + SHIFT + P",  hl.dsp.exec_cmd(shotRegion), { description = "Capture: Region screenshot (clipboard & file)" })
hl.bind("ALT + Print",              hl.dsp.exec_cmd(shotScreen), { description = "Capture: Fullscreen screenshot (clipboard & file)" })
hl.bind(mainMod .. " + ALT + P",    hl.dsp.exec_cmd(shotScreen), { description = "Capture: Fullscreen screenshot (clipboard & file)" })
hl.bind(mainMod .. " + 0",          hl.dsp.exec_cmd(pickColor),  { description = "Capture: Pick screen hex color" })

-- Smart close: short press closes gracefully; long press force-kills hung windows
local closeShortcut = mainMod .. " + Q"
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

-- Window state & layout
hl.bind(mainMod .. " + F",     hl.dsp.window.fullscreen({ action = "toggle", mode = "fullscreen" }), { description = "Windows: Toggle fullscreen" })
hl.bind(mainMod .. " + T",     hl.dsp.window.float({ action = "toggle" }),                           { description = "Windows: Toggle floating" })
hl.bind(mainMod .. " + P",     hl.dsp.window.pseudo(),                                               { description = "Windows: Toggle pseudo-tiling" })
hl.bind(mainMod .. " + slash", hl.dsp.layout("togglesplit"),                                         { description = "Windows: Flip split direction" })

-- Exit Hyprland session cleanly back to GDM
hl.bind(mainMod .. " + SHIFT + M", hl.dsp.exec_cmd("uwsm stop || hyprctl dispatch exit"), { description = "Shell: Exit Hyprland back to login screen" })

-- Focus & move windows (arrows + Vim H/J/K/L)
for _, pair in ipairs({
    { "left", "left" },   { "H", "left" },
    { "right", "right" }, { "L", "right" },
    { "up", "up" },       { "K", "up" },
    { "down", "down" },   { "J", "down" },
}) do
    hl.bind(mainMod .. " + " .. pair[1],           hl.dsp.focus({ direction = pair[2] }),       { description = "Windows: Focus " .. pair[2] })
    hl.bind(mainMod .. " + SHIFT + " .. pair[1],   hl.dsp.window.move({ direction = pair[2] }), { description = "Windows: Move window " .. pair[2] })
end

-- Dynamic per-monitor workspace stepping (+ Shift carries active window)
hl.bind("SUPER + Page_Up",            function() workspaces.step(-1) end,       { description = "Workspaces: Previous workspace" })
hl.bind("SUPER + Page_Down",          function() workspaces.step(1) end,        { description = "Workspaces: Next workspace" })
hl.bind("CTRL + ALT + left",          function() workspaces.step(-1) end,       { description = "Workspaces: Previous workspace" })
hl.bind("CTRL + ALT + right",         function() workspaces.step(1) end,        { description = "Workspaces: Next workspace" })
hl.bind("SUPER + SHIFT + Page_Up",    function() workspaces.step(-1, true) end, { description = "Workspaces: Carry window to previous workspace" })
hl.bind("SUPER + SHIFT + Page_Down",  function() workspaces.step(1, true) end,  { description = "Workspaces: Carry window to next workspace" })
hl.bind("CTRL + ALT + SHIFT + left",  function() workspaces.step(-1, true) end, { description = "Workspaces: Carry window to previous workspace" })
hl.bind("CTRL + ALT + SHIFT + right", function() workspaces.step(1, true) end,  { description = "Workspaces: Carry window to next workspace" })

-- Select workspace 1..9 or carry active window to 1..10 (key 0 = 10th)
for i = 1, 10 do
    local key = i % 10
    if key ~= 0 then
        hl.bind(mainMod .. " + " .. key, function() workspaces.select(i) end, { description = "Workspaces: Switch to workspace " .. i })
    end
    hl.bind(mainMod .. " + SHIFT + " .. key, function() workspaces.select(i, true) end, { description = "Workspaces: Carry window to workspace " .. i })
end

-- Special scratchpad workspace
hl.bind(mainMod .. " + S",         hl.dsp.workspace.toggle_special("magic"),         { description = "Workspaces: Toggle scratchpad overlay" })
hl.bind(mainMod .. " + SHIFT + S", hl.dsp.window.move({ workspace = "special:magic" }), { description = "Workspaces: Send window to scratchpad" })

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
    hl.bind(mainMod .. " + " .. wheel, function()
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

-- Move/resize windows with Super + LMB / RMB drag (replays short clicks)
local function bindWindowMouse(button, action, movesWindow, desc)
    local dragging = false
    hl.bind(mainMod .. " + " .. button, function()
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
    hl.bind(mainMod .. " + " .. button, function()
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

hl.bind(mainMod .. " + CTRL + N",             qsIpc("mediaNowPlaying"),   { description = "Media: Show Now Playing preview" })
hl.bind(mainMod .. " + CTRL + Return",        qsIpc("mediaPlayPause"),    { locked = true, description = "Media: Play / Pause" })
hl.bind(mainMod .. " + CTRL + right",         qsIpc("mediaNext"),         { locked = true, description = "Media: Next track" })
hl.bind(mainMod .. " + CTRL + left",          qsIpc("mediaPrev"),         { locked = true, description = "Media: Previous track" })
hl.bind(mainMod .. " + CTRL + SHIFT + right", qsIpc("mediaSeekForward"),  { repeating = true, description = "Media: Seek forward +10s" })
hl.bind(mainMod .. " + CTRL + SHIFT + left",  qsIpc("mediaSeekBackward"), { repeating = true, description = "Media: Seek backward -10s" })
