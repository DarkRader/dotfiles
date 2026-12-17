-- Automatic display configuration with laptop lid (clamshell) handling
-- and automatic restore of saved multi-display profiles from Quickshell DisplaysPane.
-- Profiles are stored per connected monitor set in ~/.local/state/quickshell/displays.lua.
hl.monitor({ output = "", mode = "preferred", position = "auto", scale = "auto" })

local internalDisplay = "eDP-1"
local pending = false
local stateDir = os.getenv("XDG_STATE_HOME") or ((os.getenv("HOME") or "") .. "/.local/state")
local profilesFile = stateDir .. "/quickshell/displays.lua"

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

local function loadSavedProfiles()
    local ok, data = pcall(dofile, profilesFile)
    if ok and type(data) == "table" and type(data.profiles) == "table" then
        return data
    end
    return nil
end

local function buildProfileKey(names)
    local copy = {}
    for _, n in ipairs(names) do
        table.insert(copy, n)
    end
    table.sort(copy)
    return table.concat(copy, "+")
end

local function applySavedProfile(profile, skipInternal)
    if not profile or type(profile.monitors) ~= "table" then
        return false
    end

    local primary = profile.primary
    if skipInternal and primary == internalDisplay then
        primary = nil
    end

    for _, spec in ipairs(profile.monitors) do
        if type(spec) == "table" and spec.output then
            if skipInternal and spec.output == internalDisplay then
                hl.monitor({ output = internalDisplay, disabled = true })
            else
                hl.monitor(spec)
                if not primary and not spec.disabled then
                    primary = spec.output
                end
            end
        end
    end

    if primary and primary ~= "" then
        hl.config({ cursor = { default_monitor = primary } })
    end
    return true
end

local function syncMonitors()
    local monitors = hl.get_monitors()
    local allNames = {}
    local internalPresent = false
    local internalEnabled = false
    local externalPresent = false

    for _, monitor in ipairs(monitors) do
        table.insert(allNames, monitor.name)
        if monitor.name == internalDisplay then
            internalPresent = true
            internalEnabled = monitor.enabled == true
        else
            externalPresent = true
        end
    end

    local lidClosed = isLidClosed()
    local clamshellActive = lidClosed and externalPresent

    -- Try matching saved profile for the current hardware monitor set
    local saved = loadSavedProfiles()
    if saved then
        local key = buildProfileKey(allNames)
        local profile = saved.profiles[key]
        if profile then
            applySavedProfile(profile, clamshellActive)
            return
        end
    end

    -- Fallback: standard clamshell logic when no custom layout is saved for this monitor combo
    if clamshellActive then
        if internalEnabled then
            hl.monitor({ output = internalDisplay, disabled = true })
        end
    elseif internalPresent and not internalEnabled then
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
        syncMonitors()
    end, { timeout = 120, type = "oneshot" })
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
