-- Automatic display configuration with laptop lid (clamshell) handling.
-- No hardcoded external monitor names: external displays stay automatic,
-- while eDP-1 is disabled whenever the lid is closed and another display is connected.
hl.monitor({ output = "", mode = "preferred", position = "auto", scale = "auto" })

local internalDisplay = "eDP-1"
local pending = false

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

local function inspectMonitors()
    local internalEnabled = false
    local externalEnabled = false
    for _, monitor in ipairs(hl.get_monitors()) do
        if monitor.name == internalDisplay then
            internalEnabled = monitor.enabled == true
        elseif monitor.enabled then
            externalEnabled = true
        end
    end
    return internalEnabled, externalEnabled
end

local function syncLid()
    local internalEnabled, externalEnabled = inspectMonitors()
    local shouldDisable = isLidClosed() and externalEnabled

    if shouldDisable then
        if internalEnabled then
            hl.monitor({ output = internalDisplay, disabled = true })
        end
    else
        if not internalEnabled then
            hl.monitor({
                output = internalDisplay,
                disabled = false,
                mode = "preferred",
                position = "auto",
                scale = "auto",
            })
        end
    end
end

local function scheduleSync()
    if pending then return end
    if not os.getenv("WAYLAND_DISPLAY") then return end
    pending = true
    hl.timer(function()
        pending = false
        syncLid()
    end, { timeout = 80, type = "oneshot" })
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
