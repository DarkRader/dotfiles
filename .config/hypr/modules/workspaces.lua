-- Independent, dynamic per-monitor workspace strips (inspired by ExposedCat/dotfiles).
-- Each occupied monitor automatically keeps an empty workspace at both ends,
-- cleans up unused middle workspaces, and carries windows smoothly across slides.
local M = {}
local rules = {}
local pending = false
local listeners = {}
local carried = {}
local slideSpeed = 2.2
local carryTimeout = math.ceil(slideSpeed * 100) + 30

hl.animation({ leaf = "workspaces", enabled = true, speed = slideSpeed, bezier = "easeInOutCubic", style = "slide" })

local function setWorkspaceSlide(style)
    for _, leaf in ipairs({ "workspacesIn", "workspacesOut" }) do
        hl.animation({ leaf = leaf, enabled = true, speed = slideSpeed, bezier = "easeInOutCubic", style = style })
    end
end

setWorkspaceSlide("slide")

function M.list(monitor)
    local result = {}
    if not monitor then return result end
    for _, workspace in ipairs(hl.get_workspaces()) do
        if workspace.id and workspace.id > 0 and workspace.monitor
            and workspace.monitor.name == monitor.name and not workspace.special then
            table.insert(result, workspace)
        end
    end
    table.sort(result, function(a, b) return a.id < b.id end)
    return result
end

local function reconcile()
    local used, desired = {}, {}
    for _, workspace in ipairs(hl.get_workspaces()) do
        if workspace.id then used[workspace.id] = true end
    end
    local function allocate(preferred, direction)
        local id = preferred
        while id > 0 and used[id] do id = id + direction end
        if id <= 0 then
            id = 1
            while used[id] do id = id + 1 end
        end
        used[id] = true
        return id
    end
    local function make_room(workspaces)
        local hole = workspaces[1].id
        while used[hole] do hole = hole + 1 end
        for index = #workspaces, 1, -1 do
            local workspace = workspaces[index]
            local id = workspace.id
            if id < hole then
                if rules[id] then
                    rules[id].rule:set_enabled(false)
                    rules[id] = nil
                end
                hl.dispatch(hl.dsp.workspace.change_id({ workspace = id, id = hole }))
                used[hole], used[id] = true, nil
                hole = id
            end
        end
    end
    for _, monitor in ipairs(hl.get_monitors()) do
        if monitor.enabled and not monitor.is_mirror then
            local workspaces = M.list(monitor)
            local occupied, visible
            for _, workspace in ipairs(workspaces) do
                if workspace.windows > 0 then occupied = true end
                if workspace.visible then visible = workspace end
            end
            local first, last = workspaces[1], workspaces[#workspaces]
            local head, tail
            if occupied then
                head, tail = first.id, last.id
                if first.windows > 0 then
                    local available = first.id - 1
                    while available > 0 and used[available] do available = available - 1 end
                    if available == 0 then make_room(workspaces) end
                    head = allocate(first.id - 1, -1)
                    desired[head] = { monitor = monitor.name, persistent = true }
                end
                tail = last.id
                if last.windows > 0 then
                    tail = allocate(last.id + 1, 1)
                    desired[tail] = { monitor = monitor.name, persistent = true }
                end
            else
                head = (visible or first or {}).id or allocate(1, 1)
                tail = head
                if not first then desired[head] = { monitor = monitor.name, persistent = true } end
            end
            for _, workspace in ipairs(workspaces) do
                local persistent = workspace.id == head or workspace.id == tail
                if persistent or workspace.windows > 0 or workspace.visible then
                    desired[workspace.id] = {
                        monitor = monitor.name, persistent = persistent,
                    }
                end
            end
        end
    end
    for id, previous in pairs(rules) do
        if not desired[id] and previous.enabled then
            previous.rule:set_enabled(false)
            previous.enabled = false
        end
    end
    for id, spec in pairs(desired) do
        local previous = rules[id]
        if not previous or previous.monitor ~= spec.monitor
            or previous.persistent ~= spec.persistent then
            if previous then previous.rule:set_enabled(false) end
            spec.rule = hl.workspace_rule({
                workspace = tostring(id), monitor = spec.monitor,
                persistent = spec.persistent,
            })
            spec.enabled = true
            rules[id] = spec
        elseif not previous.enabled then
            previous.rule:set_enabled(true)
            previous.enabled = true
        end
    end
end

local function schedule()
    if pending then return end
    -- --verify-config emits config.reloaded without an event loop; skip timers there
    if not os.getenv("WAYLAND_DISPLAY") then return end
    pending = true
    hl.timer(function()
        pending = false
        reconcile()
        for _, listener in ipairs(listeners) do listener() end
    end, { timeout = 30, type = "oneshot" })
end

function M.onChange(listener)
    table.insert(listeners, listener)
end

local function finishCarry(monitor)
    local carry = carried[monitor]
    if not carry then return end
    carried[monitor] = nil
    if carry.timer then carry.timer:set_enabled(false) end
    local window = carry.window
    if not window.mapped then return end
    local destination = carry.restoreWorkspace and carry.destination or window.workspace
    if window.floating and window.pinned then
        hl.dispatch(hl.dsp.window.pin({ window = window, action = "unset" }))
    end
    if destination and destination.id and window.workspace ~= destination then
        hl.dispatch(hl.dsp.window.move({ window = window, workspace = destination.id, follow = false }))
    end
    if carry.retile and window.floating then
        hl.dispatch(hl.dsp.window.float({ window = window, action = "unset" }))
    end
end

local function moveWithShortSlide(window, workspace)
    local monitor = workspace.monitor
    local width = monitor.mode.width
    local x = window.at.x - monitor.x
    local visible = math.max(0, math.min(width, x + window.size.x) - math.max(0, x))
    local percent = math.max(1, math.min(25, math.floor(100 * visible / (3 * width))))
    local dispatch = hl.dsp.window.move({ workspace = workspace.id, window = window })
    setWorkspaceSlide(string.format("slide %d%%", percent))
    local ok, result = pcall(hl.dispatch, dispatch)
    setWorkspaceSlide("slide")
    if not ok then error(result, 0) end
end

local function target(workspace, move, window)
    if not workspace then return end
    local monitor = workspace.monitor.name
    if not move then
        finishCarry(monitor)
        hl.dispatch(hl.dsp.focus({ workspace = workspace.id }))
        return
    end

    window = window or hl.get_active_window()
    if not window or not window.mapped or window.workspace == workspace then return end
    local carry = carried[monitor]
    if carry and (carry.window ~= window or carry.restoreWorkspace) then
        finishCarry(monitor)
        carry = nil
    end
    if window.fullscreen ~= 0 or window.group or window.monitor ~= workspace.monitor
        or not window.workspace or window.workspace.special then
        finishCarry(monitor)
        moveWithShortSlide(window, workspace)
        return
    end
    local dispatch = hl.dsp.window.move({ workspace = workspace.id, window = window })
    if window.pinned and not carry then
        hl.dispatch(dispatch)
        return
    end
    if not carry then
        carry = { window = window, retile = not window.floating, destination = workspace }
        carried[monitor] = carry
        carry.timer = hl.timer(function() finishCarry(monitor) end, { timeout = carryTimeout, type = "oneshot" })
        if carry.retile then
            local position, size = window.at, window.size
            hl.dispatch(hl.dsp.window.float({ window = window, action = "set" }))
            hl.dispatch(hl.dsp.window.resize({ window = window, x = size.x, y = size.y }))
            hl.dispatch(hl.dsp.window.move({ window = window, x = position.x, y = position.y }))
        end
        hl.dispatch(hl.dsp.window.pin({ window = window, action = "set" }))
        if not window.pinned then
            finishCarry(monitor)
            moveWithShortSlide(window, workspace)
            return
        end
    else
        carry.destination = workspace
        carry.timer:set_timeout(carryTimeout)
    end
    hl.dispatch(dispatch)
    if window.workspace ~= workspace then finishCarry(monitor) end
end

function M.step(direction, move, window)
    local monitor = hl.get_active_monitor()
    if not monitor or not monitor.active_workspace then return end
    local workspaces = M.list(monitor)
    for index, workspace in ipairs(workspaces) do
        if workspace.id == monitor.active_workspace.id then
            target(workspaces[index + direction], move, window)
            return
        end
    end
end

function M.select(index, move)
    local list = M.list(hl.get_active_monitor())
    if #list == 0 then return end
    local ws = list[index]
    -- When carrying a window to a number beyond the current dynamic strip,
    -- drop it into the rightmost empty workspace so Alt+Shift+1..9 always works.
    if not ws and move and index > #list then
        ws = list[#list]
    end
    target(ws, move)
end

-- Swap the current occupied workspace (with all its windows) one position left (-1) or right (+1).
function M.reorder(direction)
    local monitor = hl.get_active_monitor()
    if not monitor or not monitor.active_workspace then return end
    local activeWs = monitor.active_workspace
    if activeWs.special or activeWs.windows <= 0 then return end

    local list = M.list(monitor)
    local curIdx
    for i, w in ipairs(list) do
        if w.id == activeWs.id then curIdx = i; break end
    end
    if not curIdx then return end

    local targetIdx = curIdx + direction
    while targetIdx >= 1 and targetIdx <= #list and list[targetIdx].windows <= 0 do
        targetIdx = targetIdx + direction
    end
    if targetIdx < 1 or targetIdx > #list then return end

    local idA = list[curIdx].id
    local idB = list[targetIdx].id
    if idA == idB then return end

    finishCarry(monitor.name)

    local maxId = 100
    for _, w in ipairs(hl.get_workspaces()) do
        if w.id and w.id > maxId then maxId = w.id end
    end
    local tempId = maxId + 100

    for _, id in ipairs({ idA, idB }) do
        if rules[id] then
            rules[id].rule:set_enabled(false)
            rules[id] = nil
        end
    end

    hl.dispatch(hl.dsp.workspace.change_id({ workspace = idA, id = tempId }))
    hl.dispatch(hl.dsp.workspace.change_id({ workspace = idB, id = idA }))
    hl.dispatch(hl.dsp.workspace.change_id({ workspace = tempId, id = idB }))
    schedule()
end

-- Create a brand-new workspace strictly to the left (-1) or right (+1) of the current
-- workspace (between it and its neighbor) and move the focused window there.
-- If the current workspace only contains 1 window, slides the workspace past its neighbor.
function M.insertAndCarry(direction)
    local monitor = hl.get_active_monitor()
    local window = hl.get_active_window()
    if not monitor or not monitor.active_workspace or not window or not window.mapped then return end

    local activeWs = monitor.active_workspace
    if activeWs.special then return end

    local list = M.list(monitor)
    local curIdx
    for i, w in ipairs(list) do
        if w.id == activeWs.id then curIdx = i; break end
    end
    if not curIdx then return end

    -- Lone window on this workspace: reorder it past its neighbor instead of creating an empty hole
    if activeWs.windows <= 1 then
        M.reorder(direction)
        return
    end

    -- If the adjacent workspace in `direction` is already empty, carry directly into it
    local neighbor = list[curIdx + direction]
    if neighbor and neighbor.windows == 0 then
        target(neighbor, true, window)
        return
    end

    local insertBeforeIdx = direction < 0 and curIdx or (curIdx + 1)
    if insertBeforeIdx < 1 or insertBeforeIdx > #list then
        target(neighbor, true, window)
        return
    end

    local used = {}
    for _, w in ipairs(hl.get_workspaces()) do
        if w.id and w.id > 0 then used[w.id] = true end
    end

    local prevId = insertBeforeIdx > 1 and list[insertBeforeIdx - 1].id or 0
    local nextId = list[insertBeforeIdx].id
    local newId = nil
    for cand = prevId + 1, nextId - 1 do
        if not used[cand] then
            newId = cand
            break
        end
    end

    finishCarry(monitor.name)

    if not newId then
        -- Consecutive IDs: shift occupied workspaces >= insertBeforeIdx rightwards to free `nextId`
        local toShift = {}
        for i = insertBeforeIdx, #list do
            if list[i].windows > 0 then table.insert(toShift, list[i]) end
        end
        if #toShift > 0 then
            local tailFree = toShift[#toShift].id + 1
            while used[tailFree] do tailFree = tailFree + 1 end
            for k = #toShift, 1, -1 do
                local oldId = toShift[k].id
                local destId = (k == #toShift) and tailFree or toShift[k + 1].id
                if rules[oldId] then
                    rules[oldId].rule:set_enabled(false)
                    rules[oldId] = nil
                end
                hl.dispatch(hl.dsp.workspace.change_id({ workspace = oldId, id = destId }))
            end
        end
        newId = nextId
    end

    hl.dispatch(hl.dsp.window.move({ window = window, workspace = newId, follow = true }))
    schedule()
end

-- =========================================================================
-- Multi-monitor helpers (focus, move focused app, move whole workspace, swap)
-- =========================================================================
local function enabledMonitors()
    local list = {}
    for _, m in ipairs(hl.get_monitors()) do
        if m.enabled and not m.is_mirror then
            table.insert(list, m)
        end
    end
    table.sort(list, function(a, b)
        if a.x ~= b.x then return a.x < b.x end
        if a.y ~= b.y then return a.y < b.y end
        return a.name < b.name
    end)
    return list
end

local function findMonitorByName(name)
    if not name or name == "" then return nil end
    for _, m in ipairs(enabledMonitors()) do
        if m.name == name then return m end
    end
    return nil
end

function M.otherMonitor(current, delta)
    local mons = enabledMonitors()
    if #mons < 2 then return nil end
    local cur = current or hl.get_active_monitor()
    local curIdx = 1
    if cur then
        for i, m in ipairs(mons) do
            if m.name == cur.name then curIdx = i; break end
        end
    end
    local step = (delta and delta < 0) and -1 or 1
    local nextIdx = ((curIdx - 1 + step) % #mons) + 1
    return mons[nextIdx]
end

function M.focusMonitor(delta)
    local target = M.otherMonitor(hl.get_active_monitor(), delta or 1)
    if not target then return end
    hl.dispatch(hl.dsp.focus({ monitor = target.name }))
end

function M.moveWindowToMonitor(targetName, window)
    local win = window or hl.get_active_window()
    if not win or not win.mapped then return end
    local srcMon = (win.workspace and win.workspace.monitor) or hl.get_active_monitor()
    local target = findMonitorByName(targetName) or M.otherMonitor(srcMon, 1)
    if not target or (srcMon and target.name == srcMon.name) then return end

    local destWs = target.active_workspace
    if not destWs or not destWs.id or destWs.id <= 0 then
        local tList = M.list(target)
        destWs = tList[1]
    end
    if not destWs or not destWs.id then return end

    if srcMon then finishCarry(srcMon.name) end
    hl.dispatch(hl.dsp.window.move({ window = win, workspace = destWs.id, follow = true }))
    hl.dispatch(hl.dsp.focus({ window = win }))
    schedule()
end

function M.moveWorkspaceToMonitor(wsId, targetName, follow)
    local ws = nil
    if wsId and wsId > 0 then
        for _, w in ipairs(hl.get_workspaces()) do
            if w.id == wsId then ws = w; break end
        end
    else
        local mon = hl.get_active_monitor()
        ws = mon and mon.active_workspace
    end
    if not ws or not ws.id or ws.id <= 0 or ws.special then return end
    if ws.windows <= 0 then return end

    local srcMon = ws.monitor or hl.get_active_monitor()
    local target = findMonitorByName(targetName) or M.otherMonitor(srcMon, 1)
    if not target or (srcMon and target.name == srcMon.name) then return end

    if srcMon then finishCarry(srcMon.name) end
    if rules[ws.id] then
        rules[ws.id].rule:set_enabled(false)
        rules[ws.id] = nil
    end

    hl.dispatch(hl.dsp.workspace.move({ workspace = ws.id, monitor = target.name }))
    if follow ~= false then
        hl.dispatch(hl.dsp.focus({ workspace = ws.id }))
    end
    schedule()
end

function M.swapMonitors()
    local cur = hl.get_active_monitor()
    local other = M.otherMonitor(cur, 1)
    if not cur or not other or cur.name == other.name then return end

    finishCarry(cur.name)
    finishCarry(other.name)

    local curAll = M.list(cur)
    local otherAll = M.list(other)
    local curOccupied, otherOccupied = {}, {}
    local curActiveId = cur.active_workspace and cur.active_workspace.id or nil
    local otherActiveId = other.active_workspace and other.active_workspace.id or nil
    local curActiveWasOccupied, otherActiveWasOccupied = false, false

    for _, w in ipairs(curAll) do
        if rules[w.id] then
            rules[w.id].rule:set_enabled(false)
            rules[w.id] = nil
        end
        if w.windows > 0 then
            table.insert(curOccupied, w.id)
            if w.id == curActiveId then curActiveWasOccupied = true end
        end
    end
    for _, w in ipairs(otherAll) do
        if rules[w.id] then
            rules[w.id].rule:set_enabled(false)
            rules[w.id] = nil
        end
        if w.windows > 0 then
            table.insert(otherOccupied, w.id)
            if w.id == otherActiveId then otherActiveWasOccupied = true end
        end
    end

    if #curOccupied == 0 and #otherOccupied == 0 then return end

    for _, id in ipairs(curOccupied) do
        hl.dispatch(hl.dsp.workspace.move({ workspace = id, monitor = other.name }))
    end
    for _, id in ipairs(otherOccupied) do
        hl.dispatch(hl.dsp.workspace.move({ workspace = id, monitor = cur.name }))
    end

    -- Restore active view on each swapped monitor
    if otherActiveWasOccupied and otherActiveId then
        hl.dispatch(hl.dsp.focus({ workspace = otherActiveId }))
    elseif #otherOccupied > 0 then
        hl.dispatch(hl.dsp.focus({ workspace = otherOccupied[1] }))
    end

    if curActiveWasOccupied and curActiveId then
        hl.dispatch(hl.dsp.focus({ workspace = curActiveId }))
    elseif #curOccupied > 0 then
        hl.dispatch(hl.dsp.focus({ workspace = curOccupied[1] }))
    end

    schedule()
end

_G.darkraderWorkspaces = M

hl.on("workspace.active", function(workspace)
    schedule()
    local carry = workspace.monitor and carried[workspace.monitor.name]
    if carry and carry.timer and carry.destination ~= workspace then
        carry.restoreWorkspace = carry.window.pinned and carry.window.workspace == workspace
        carry.timer:set_timeout(1)
    end
end)

hl.on("config.unload", function()
    for monitor in pairs(carried) do finishCarry(monitor) end
end)

for _, event in ipairs({
    "hyprland.start", "config.reloaded", "monitor.added", "monitor.removed",
    "workspace.created", "workspace.removed",
    "workspace.move_to_monitor", "window.open", "window.close",
    "window.destroy", "window.move_to_workspace",
}) do
    hl.on(event, schedule)
end

return M
