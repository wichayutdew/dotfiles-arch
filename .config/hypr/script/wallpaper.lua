#!/usr/bin/lua5.1
local directory = arg[0]:match("^(.*)/") or "."
local desktop = dofile(directory .. "/../desktop.lua")
local lgi = require("lgi")
local Gio, GLib = lgi.Gio, lgi.GLib
local pictures = GLib.get_home_dir() .. "/Pictures/"
local settings = Gio.Settings.new("org.gnome.desktop.interface")
local cli = os.getenv("HYPRCTL") or "hyprctl"

local function desired()
    local dark = settings:get_string("color-scheme") == "prefer-dark"
    local normal, dim = pictures .. "wallpaper.jpg", pictures .. "wallpaper-dim.jpg"
    local preferred, fallback = normal, dim
    if dark then preferred, fallback = dim, normal end
    for _, path in ipairs({ preferred, fallback }) do
        if GLib.file_test(path, "IS_REGULAR") then return path end
    end
    return nil, "no wallpaper.jpg or wallpaper-dim.jpg in " .. pictures
end

local function active_wallpapers()
    local response, failure = desktop.run({ cli, "hyprpaper", "listactive" })
    if not response then return nil, failure end
    local active = {}
    for line in response:gmatch("[^\r\n]+") do
        local output, path = line:match("^([^:]+): (.+)$")
        if output then active[output] = path end
    end
    return active, response
end

local function source_outputs()
    local monitors, failure = desktop.monitors()
    if not monitors then return nil, failure end
    local outputs = {}
    for _, monitor in ipairs(monitors) do
        if not monitor.disabled and not monitor.mirror then
            outputs[#outputs + 1] = monitor.name
        end
    end
    table.sort(outputs)
    return outputs
end

local function same_image(current, requested)
    if not current or current == "" then return false end
    if current == requested then return true end
    local function identity(path)
        local info = Gio.File.new_for_path(path):query_info("id::file", 0)
        return info and info:get_attribute_string("id::file")
    end
    local current_id = identity(current)
    return current_id ~= nil and current_id == identity(requested)
end

local function apply(outputs, path, sent, attempt, force)
    local active, response = active_wallpapers()
    if not active then return nil, response end
    local awaiting = {}
    for _, name in ipairs(outputs) do
        if not same_image(active[name], path) or (force and not sent[name]) then
            if not sent[name] or attempt - sent[name] >= 4 then
                local output, failure = desktop.run({ cli, "hyprpaper", "wallpaper", name .. "," .. path })
                if not output then return nil, failure end
                sent[name] = attempt
            end
            awaiting[#awaiting + 1] = name
        end
    end
    if #awaiting == 0 then return true end
    return nil, "waiting for " .. table.concat(awaiting, ", ") .. " to display " .. path
end

local function report(message)
    io.stderr:write("wallpaper: " .. message .. "\n")
end

local action = arg[1] or "watch"
if action == "status" then
    local active, response = active_wallpapers()
    if not active then report(response or "Hyprpaper did not respond"); os.exit(1) end
    io.write(response)
    return
end
if action == "apply" then
    local path, failure = desired()
    if not path then report(failure); os.exit(1) end
    local sent = {}
    for attempt = 1, 16 do
        local outputs, monitor_error = source_outputs()
        if outputs and #outputs > 0 then
            local ok
            ok, failure = apply(outputs, path, sent, attempt, true)
            if ok then return end
        else
            failure = monitor_error or "no source display is ready"
        end
        if attempt < 16 then GLib.usleep(400000) end
    end
    report(failure or "Hyprpaper did not confirm the requested wallpaper")
    os.exit(1)
end
if action ~= "watch" then
    report("usage: wallpaper.lua {watch|apply|status}")
    os.exit(64)
end

local watching, last_error, pending
local function update()
    local outputs, monitor_error = source_outputs()
    local path, image_error = desired()
    if not path or not outputs or #outputs == 0 then
        local failure = image_error or monitor_error or "no source display is ready"
        if last_error ~= failure then report(failure); last_error = failure end
        pending = nil
        return
    end
    last_error = nil
    local identity = path .. "\n" .. table.concat(outputs, "\n")
    if not pending or pending.identity ~= identity then
        pending = { identity = identity, sent = {}, attempt = 0 }
    end
    if pending.done then return end
    pending.attempt = pending.attempt + 1
    local success, failure = apply(outputs, path, pending.sent, pending.attempt)
    if success then
        pending.done = true
    elseif pending.attempt == 16 then
        report(failure or "Hyprpaper did not confirm the requested wallpaper")
        pending.done = true
    end
end

local app = desktop.application("io.github.wichayutdew.DesktopWallpaper", function(app)
    if not watching then
        watching = true
        settings.on_changed["color-scheme"] = update
        app:hold()
        GLib.timeout_add(GLib.PRIORITY_DEFAULT, 1000, function()
            update()
            return true
        end)
    end
    pending = nil
    update()
end)
os.exit(app:run({ arg[0], action }))
