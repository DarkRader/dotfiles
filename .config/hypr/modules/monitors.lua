-- Automatic display configuration with laptop lid (clamshell) handling.
-- No hardcoded external monitor names: external displays stay automatic,
-- while eDP-1 is disabled whenever the lid is closed and another display is connected.
hl.monitor({ output = "", mode = "preferred", position = "auto", scale = "auto" })

local internalDisplay = "eDP-1"
local pending = false
local lastDisabled = nil

local function isLidClosed()
    for _, name in ipairs({ "LID", "LID0", "LID1" }) do
        local f = io.open("/proc/acpi/button/lid/" .. name .. "/state", "r")
        if f then
            local content = f:read("*a") or ""
            f:close()
            return content:find("closed", 1, true) ~= nil
        end
    end
    return false
end

local function hasExternalMonitor()
    for _, monitor in ipairs(hl.get_monitors()) do
        if monitor.name ~= internalDisplay and monitor.enabled then
            return true
        end
    end
    return false
end

local function syncLid()
    local shouldDisable = isLidClosed() and hasExternalMonitor()
    if lastDisabled == shouldDisable then return end
    lastDisabled = shouldDisable

    if shouldDisable then
        hl.monitor({ output = internalDisplay, disabled = true })
    else
        hl.monitor({
            output = internalDisplay,
            disabled = false,
            mode = "preferred",
            position = "auto",
            scale = "auto",
        })
    end
end

local function scheduleSync()
    if pending then return end
    if not os.getenv("WAYLAND_DISPLAY") then return end
    pending = true
    hl.timer(function()
        pending = false
        syncLid()
    end, { timeout = 50, type = "oneshot" })
end

-- React to lid close/open switches (even while locked)
hl.bind("switch:Lid Switch", scheduleSync, { locked = true })

for _, event in ipairs({
    "hyprland.start",
    "config.reloaded",
    "monitor.added",
    "monitor.removed",
}) do
    hl.on(event, scheduleSync)
end
