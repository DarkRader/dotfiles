-- Core desktop applications.
-- Uses UWSM when launched from a UWSM-managed session, with direct fallback otherwise.
local inUwsm = os.getenv("UWSM_FINALIZE_VARNAMES") ~= nil
local prefix = inUwsm and "uwsm app -- " or ""

return {
    terminal = prefix .. "alacritty",
    fileManager = prefix .. "nautilus --new-window",
}
