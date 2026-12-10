-- Keyboard, mouse, and touchpad settings.
hl.config({
    binds = {
        -- Keep grab point and wait for slight movement before starting a window drag
        drag_center_window = false,
        drag_threshold = 5,
    },

    input = {
        kb_layout = "us,ru",
        -- Use standard US layout and macOS Russian layout (`Russian (Macintosh)`)
        kb_variant = ",mac",
        kb_model = "",
        -- Caps Lock switches layout; Shift+Caps Lock toggles Caps Lock
        kb_options = "grp:caps_toggle",
        kb_rules = "",

        -- Hover and scroll follow the pointer; keyboard focus changes on click
        follow_mouse = 2,
        float_switch_override_focus = 0,

        sensitivity = 0,

        touchpad = {
            tap_to_click = true,
            natural_scroll = false,
        },
    },
})

-- 3-finger horizontal swipe switches workspaces
hl.gesture({
    fingers = 3,
    direction = "horizontal",
    action = "workspace",
})
