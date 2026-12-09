-- Window and workspace keybindings (Super-based, inspired by ExposedCat/dotfiles).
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

-- Applications & Quickshell overlays
hl.bind(mainMod .. " + Return", hl.dsp.exec_cmd(programs.terminal))
hl.bind(mainMod .. " + E", hl.dsp.exec_cmd(programs.fileManager))
hl.bind(mainMod .. " + space", qsIpc("toggleLauncher"))
hl.bind(mainMod .. " + D", qsIpc("toggleControlCenter"))
hl.bind(mainMod .. " + Tab", qsIpc("toggleOverview"))
hl.bind(mainMod .. " + B", qsIpc("toggleBluetooth"))
hl.bind(mainMod .. " + N", qsIpc("toggleNotifications"))
hl.bind(mainMod .. " + SHIFT + V", qsIpc("toggleClipboard"))
hl.bind(mainMod .. " + M", qsIpc("togglePower"))
hl.bind(mainMod .. " + CTRL + SHIFT + F", qsIpc("toggleBar"))

-- Screenshots & color picker (saves to ~/Pictures/Screenshots and copies to clipboard)
local shotRegion = "PATH=\"" .. nixBin .. ":$PATH\" sh -c 'mkdir -p \"$HOME/Pictures/Screenshots\" && FILE=\"$HOME/Pictures/Screenshots/shot-$(date +%Y%m%d-%H%M%S).png\" && GEOM=\"$(slurp)\" && [ -n \"$GEOM\" ] && grim -g \"$GEOM\" - | tee \"$FILE\" | wl-copy && notify-send \"Screenshot saved\" \"Copied & saved to $(basename \"$FILE\")\"'"
local shotScreen = "PATH=\"" .. nixBin .. ":$PATH\" sh -c 'mkdir -p \"$HOME/Pictures/Screenshots\" && FILE=\"$HOME/Pictures/Screenshots/shot-$(date +%Y%m%d-%H%M%S).png\" && grim - | tee \"$FILE\" | wl-copy && notify-send \"Screenshot saved\" \"Copied & saved to $(basename \"$FILE\")\"'"
local pickColor  = "PATH=\"" .. nixBin .. ":$PATH\" sh -c 'COLOR=\"$(hyprpicker -a)\" && [ -n \"$COLOR\" ] && notify-send \"Color copied\" \"$COLOR\"'"

hl.bind("Print", hl.dsp.exec_cmd(shotRegion))
hl.bind(mainMod .. " + SHIFT + P", hl.dsp.exec_cmd(shotRegion))
hl.bind("ALT + Print", hl.dsp.exec_cmd(shotScreen))
hl.bind(mainMod .. " + 0", hl.dsp.exec_cmd(pickColor))

-- Smart close: short press closes gracefully; long press force-kills hung windows
local closeShortcut = mainMod .. " + Q"
local closeTarget
hl.bind(closeShortcut, function()
    closeTarget = hl.get_active_window()
end, { dont_inhibit = true })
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
hl.bind(mainMod .. " + F", hl.dsp.window.fullscreen({ action = "toggle", mode = "fullscreen" }))
hl.bind(mainMod .. " + T", hl.dsp.window.float({ action = "toggle" }))
hl.bind(mainMod .. " + P", hl.dsp.window.pseudo())
hl.bind(mainMod .. " + slash", hl.dsp.layout("togglesplit"))

-- Exit Hyprland session cleanly back to GDM
hl.bind(mainMod .. " + SHIFT + M", hl.dsp.exec_cmd("uwsm stop || hyprctl dispatch exit"))

-- Focus windows (arrows + Vim H/J/K/L)
for _, pair in ipairs({
    { "left", "left" },   { "H", "left" },
    { "right", "right" }, { "L", "right" },
    { "up", "up" },       { "K", "up" },
    { "down", "down" },   { "J", "down" },
}) do
    hl.bind(mainMod .. " + " .. pair[1], hl.dsp.focus({ direction = pair[2] }))
    hl.bind(mainMod .. " + SHIFT + " .. pair[1], hl.dsp.window.move({ direction = pair[2] }))
end

-- Dynamic per-monitor workspace stepping (+ Shift carries active window)
hl.bind("SUPER + Page_Up",            function() workspaces.step(-1) end)
hl.bind("SUPER + Page_Down",          function() workspaces.step(1) end)
hl.bind("CTRL + ALT + left",          function() workspaces.step(-1) end)
hl.bind("CTRL + ALT + right",         function() workspaces.step(1) end)
hl.bind("SUPER + SHIFT + Page_Up",    function() workspaces.step(-1, true) end)
hl.bind("SUPER + SHIFT + Page_Down",  function() workspaces.step(1, true) end)
hl.bind("CTRL + ALT + SHIFT + left",  function() workspaces.step(-1, true) end)
hl.bind("CTRL + ALT + SHIFT + right", function() workspaces.step(1, true) end)

-- Select workspace 1..9 or carry active window to 1..10 (key 0 = 10th)
for i = 1, 10 do
    local key = i % 10
    if key ~= 0 then
        hl.bind(mainMod .. " + " .. key, function() workspaces.select(i) end)
    end
    hl.bind(mainMod .. " + SHIFT + " .. key, function() workspaces.select(i, true) end)
end

-- Special scratchpad workspace
hl.bind(mainMod .. " + S",         hl.dsp.workspace.toggle_special("magic"))
hl.bind(mainMod .. " + SHIFT + S", hl.dsp.window.move({ workspace = "special:magic" }))

-- Scroll wheel workspace switching (carries window if currently dragging)
local wheelSwitchPending = false
local grabbedWindow

local function windowBeingDragged()
    if grabbedWindow and grabbedWindow.mapped and grabbedWindow.floating then
        return grabbedWindow
    end
end

for direction, wheel in pairs({ [-1] = "mouse_up", [1] = "mouse_down" }) do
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
    end)
end

-- Move/resize windows with Super + LMB / RMB drag (replays short clicks)
local function bindWindowMouse(button, action, movesWindow)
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
    end, { mouse = true })

    local press = hl.dsp.send_key_state({ mods = "", key = button, state = "down" })
    local release = hl.dsp.send_key_state({ mods = "", key = button, state = "up" })
    hl.bind(mainMod .. " + " .. button, function()
        hl.dispatch(press)
        hl.dispatch(release)
    end, { click = true, non_consuming = true })
end

bindWindowMouse("mouse:272", hl.dsp.window.drag(), true)
bindWindowMouse("mouse:273", hl.dsp.window.resize(), false)
hl.on("input.keyboard.key", function() grabbedWindow = nil end)

-- Audio, brightness, and media controls (matches macOS Vicinae YouTube Music shortcuts)
hl.bind("XF86AudioRaiseVolume",  hl.dsp.exec_cmd("wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+"), { locked = true, repeating = true })
hl.bind("XF86AudioLowerVolume",  hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"),      { locked = true, repeating = true })
hl.bind("XF86AudioMute",         hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"),     { locked = true, repeating = true })
hl.bind("XF86AudioMicMute",      hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"),   { locked = true, repeating = true })
hl.bind("XF86MonBrightnessUp",   hl.dsp.exec_cmd(nixBin .. "/brightnessctl set +5%"),               { locked = true, repeating = true })
hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd(nixBin .. "/brightnessctl set 5%-"),               { locked = true, repeating = true })

hl.bind("XF86AudioPlay",         qsIpc("mediaPlayPause"), { locked = true })
hl.bind("XF86AudioPause",        qsIpc("mediaPlayPause"), { locked = true })
hl.bind("XF86AudioNext",         qsIpc("mediaNext"),      { locked = true })
hl.bind("XF86AudioPrev",         qsIpc("mediaPrev"),      { locked = true })

hl.bind(mainMod .. " + CTRL + N",             qsIpc("mediaNowPlaying"))
hl.bind(mainMod .. " + CTRL + Return",        qsIpc("mediaPlayPause"),    { locked = true })
hl.bind(mainMod .. " + CTRL + right",         qsIpc("mediaNext"),         { locked = true })
hl.bind(mainMod .. " + CTRL + left",          qsIpc("mediaPrev"),         { locked = true })
hl.bind(mainMod .. " + CTRL + SHIFT + right", qsIpc("mediaSeekForward"),  { repeating = true })
hl.bind(mainMod .. " + CTRL + SHIFT + left",  qsIpc("mediaSeekBackward"), { repeating = true })
