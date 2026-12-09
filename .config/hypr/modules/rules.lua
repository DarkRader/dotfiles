-- Application window and Quickshell layer rules.
hl.layer_rule({
    name = "quickshell-glass-blur",
    match = { namespace = "^darkrader-(bar|launcher|overview|clipboard|bluetooth|mixer|stats|speedtest|shortcuts|power|notifications|osd)$" },
    blur = true,
    ignore_alpha = 0.2,
    no_anim = true,
})

local telegramClass = "^(org\\.telegram\\.desktop|telegram-desktop|TelegramDesktop)$"
local telegramViewer = "^(Media viewer|Просмотр медиа)$"

-- Prevent ordinary apps from breaking tiled layouts with maximize requests
hl.window_rule({
    name = "suppress-maximize-events",
    match = { class = "negative:" .. telegramClass },
    suppress_event = "maximize",
})
hl.window_rule({
    name = "suppress-telegram-main-maximize",
    match = { class = telegramClass, title = "negative:" .. telegramViewer },
    suppress_event = "maximize",
})

-- Telegram media viewer fullscreen fix (preserves click-to-close)
hl.window_rule({
    name = "telegram-media-viewer",
    match = { class = telegramClass, title = telegramViewer },
    float = true,
    fullscreen_state = "2 1",
    sync_fullscreen = false,
    no_anim = true,
    suppress_event = "maximize fullscreenoutput",
})

-- Telegram Wayland Mini Apps framing fix
local telegramMiniAppTag = "telegram-mini-app"

local function isTelegramMiniApp(window)
    if window.xwayland or window.pid <= 0 then return false end
    local cmdline = io.open("/proc/" .. window.pid .. "/cmdline", "rb")
    if not cmdline then return false end
    local raw = cmdline:read("*a")
    cmdline:close()
    return raw ~= nil and raw:find("\0-webviewhelper\0", 1, true) ~= nil
end

local function applyTelegramMiniAppState(window)
    if not window or not isTelegramMiniApp(window) then return end
    hl.dispatch(hl.dsp.window.tag({ window = window, tag = "+" .. telegramMiniAppTag }))
    if window.fullscreen_client ~= 2 then
        hl.dispatch(hl.dsp.window.fullscreen_state({
            internal = window.fullscreen,
            client = 2,
            action = "set",
            window = window,
        }))
    end
end

hl.window_rule({
    name = "telegram-mini-apps",
    match = { tag = telegramMiniAppTag },
    sync_fullscreen = false,
    suppress_event = "fullscreen",
})
hl.on("window.open", applyTelegramMiniAppState)
for _, window in ipairs(hl.get_windows()) do applyTelegramMiniAppState(window) end

-- Fix empty floating drag windows in XWayland apps
hl.window_rule({
    name = "fix-xwayland-drags",
    match = {
        class = "^$",
        title = "^$",
        xwayland = true,
        float = true,
        fullscreen = false,
        pin = false,
    },
    no_focus = true,
})
