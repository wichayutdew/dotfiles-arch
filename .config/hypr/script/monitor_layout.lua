#!/usr/bin/lua5.1
local directory = arg[0]:match("^(.*)/") or "."
local desktop = dofile(directory .. "/../desktop.lua")
local lgi = require("lgi")
local Gio, GLib = lgi.Gio, lgi.GLib
local runtime = GLib.get_user_runtime_dir()
local prefix = os.getenv("HYPR_MONITOR_INTERNAL_PATTERN") or "eDP-"
local interval = tonumber(os.getenv("HYPR_MONITOR_POLL_INTERVAL_SECS") or "1")
local log_path = os.getenv("HYPR_MONITOR_LOG_FILE") or (GLib.get_user_state_dir() .. "/monitor_layout.log")
local cli = os.getenv("HYPRCTL") or "hyprctl"
local up_to_date = false

local function log(message, file)
    local line = ("[monitor_layout] %s %s\n"):format(os.date("%Y-%m-%d %H:%M:%S"), message)
    if file then
        GLib.mkdir_with_parents(GLib.path_get_dirname(log_path), 493)
        local handle = io.open(log_path, "a")
        if handle then
            handle:write(line)
            handle:close()
            return
        end
    end
    io.stderr:write(line)
end

local function live_monitors()
    local root = Gio.File.new_for_path(runtime .. "/hypr")
    local entries = root:enumerate_children("standard::name", 0)
    if not entries then return nil, "no live Hyprland instance" end
    local instances = {}
    for entry in function() return entries:next_file() end do
        local name = entry:get_name()
        local socket = root:get_child(name):get_child(".socket.sock")
        if socket:query_file_type(0) == "SPECIAL" then instances[#instances + 1] = name end
    end
    entries:close()
    table.sort(instances, function(left, right) return left > right end)
    for _, signature in ipairs(instances) do
        local environment = { HYPRLAND_INSTANCE_SIGNATURE = signature }
        local monitors = desktop.monitors(true, environment)
        if monitors then return monitors, environment end
    end
    return nil, "Hyprland unreachable"
end

local function layout(monitors)
    local names, external, internal = {}, nil, nil
    for _, monitor in ipairs(monitors) do
        names[tostring(monitor.id)] = monitor.name
        if monitor.name:sub(1, #prefix) == prefix then
            internal = internal or monitor
        elseif not external or monitor.name < external.name then
            external = monitor
        end
    end
    local active = {}
    for _, monitor in ipairs(monitors) do
        if not monitor.disabled then
            local target = monitor.mirror and (names[monitor.mirror] or "unknown") or ""
            active[#active + 1] = monitor.name .. "=" .. target
        end
    end
    table.sort(active)
    return table.concat(active, "\n"), internal, external
end

local function apply(monitors, environment, watch)
    local current, internal, external = layout(monitors)
    if not internal then return nil, "no built-in monitor matched " .. prefix end
    local desired = { internal.name .. "=" }
    local mode = "preferred"
    if external then
        desired[#desired + 1] = external.name .. "=" .. internal.name
        mode = ("%dx%d"):format(external.width, external.height)
        if external.width <= 0 or external.height <= 0 then
            return nil, "external display has no active mode"
        end
    end
    table.sort(desired)
    if current == table.concat(desired, "\n") and (not external
        or (internal.width == external.width and internal.height == external.height and internal.scale == 1)) then
        if not up_to_date then log("layout up to date (" .. internal.name .. ")", watch) end
        up_to_date = true
        return true
    end
    up_to_date = false

    local commands = {}
    if external then
        commands[#commands + 1] = ('hl.monitor({ output = %q, mode = "preferred", position = "0x0", scale = "auto", mirror = %q })')
            :format(external.name, internal.name)
    end
    commands[#commands + 1] = ('hl.monitor({ output = %q, mode = %q, position = "0x0", scale = %q })')
        :format(internal.name, mode, external and "1" or "auto")
    if external then
        commands[#commands + 1] = ('hl.dispatch(hl.dsp.focus({ monitor = %q }))'):format(internal.name)
    end
    log("applying layout (internal=" .. internal.name .. ", external=" .. (external and external.name or "none") .. ")", watch)
    for _, command in ipairs(commands) do
        local output, failure = desktop.run({ cli, "eval", command }, environment)
        if not output then return nil, failure end
    end
    return true
end

local action = arg[1]
if action == "apply" or action == "dry-run" then
    local monitors, environment = live_monitors()
    if not monitors then log(environment); os.exit(1) end
    if action == "dry-run" then
        local state = layout(monitors)
        print("monitors reported:\n" .. state)
        return
    end
    local success, failure = apply(monitors, environment)
    if not success then log(failure); os.exit(1) end
    return
end

if action ~= "watch" then
    io.stderr:write("usage: monitor_layout.lua {watch|apply|dry-run}\n")
    os.exit(64)
end
assert(interval and interval > 0, "invalid monitor watch interval")
local active, failures, signature = false, 0, nil
local app = desktop.application("io.github.wichayutdew.MonitorLayout", function(app)
    if active then return 0 end
    active = true
    app:hold()
    local function tick()
        local monitors, environment = live_monitors()
        if monitors then
            failures = 0
            if signature ~= environment.HYPRLAND_INSTANCE_SIGNATURE then
                signature = environment.HYPRLAND_INSTANCE_SIGNATURE
                up_to_date = false
            end
            local success, failure = apply(monitors, environment, true)
            if not success then log(failure, true) end
        else
            if failures == 0 then log(environment .. ", retrying", true) end
            failures = failures + interval
            up_to_date = false
            if failures >= 30 then
                log("no live Hyprland instance for 30s, exiting", true)
                app:quit()
                return false
            end
        end
        return true
    end
    if tick() then GLib.timeout_add(GLib.PRIORITY_DEFAULT, math.max(1, math.floor(interval * 1000)), tick) end
end)
os.exit(app:run({ arg[0], action }))
