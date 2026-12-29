#!/usr/bin/lua5.1
local directory = arg[0]:match("^(.*)/") or "."
local desktop = dofile(directory .. "/../desktop.lua")
local lgi = require("lgi")
local Gio, GLib = lgi.Gio, lgi.GLib
local Json = lgi.require("Json", "1.0")
local function use_volume_fallback(root)
    local widgets = root:get_object()
    local settings = widgets:get_object_member("widget-config")
    local volume = settings and settings:get_object_member("volume")
    if not volume or volume:get_boolean_member_with_default("show-per-app", false) then return false end
    local response = desktop.json(desktop.run({ "pactl", "-f", "json", "list", "sinks" }))
    local sinks = response and response:get_array()
    for index = 0, (sinks and sinks:get_length() or 0) - 1 do
        local card = sinks:get_object_element(index):get_member("card")
        if not card or card:is_null() or card:get_int() == 4294967295 then
            local existing = widgets:get_array_member("widgets")
            local replacement = Json.Array.new()
            for position = 0, existing:get_length() - 1 do
                local name = existing:get_string_element(position)
                replacement:add_string_element(name == "volume" and "slider#volume" or name)
            end
            local slider = Json.Object.new()
            local command = '\\"${XDG_CONFIG_HOME:-$HOME/.config}/hypr/adjustment/feedback.lua\\" '
            slider:set_string_member("label", volume:get_string_member_with_default("label", "Volume"))
            slider:set_string_member("cmd_getter", command .. "volume-level")
            slider:set_string_member("cmd_setter", command .. "volume-set $value")
            slider:set_int_member("min", 0)
            slider:set_int_member("max", 100)
            slider:set_int_member("min_limit", 0)
            slider:set_int_member("max_limit", 100)
            slider:set_int_member("value_scale", 0)
            widgets:set_array_member("widgets", replacement)
            settings:set_object_member("slider#volume", slider)
            return true
        end
    end
    return false
end

local function start_panel()
    local root, settings = desktop.backlight_config()
    local device = desktop.backlight()
    local args = { "swaync" }
    local custom = root and use_volume_fallback(root)
    if settings and device and device ~= settings:get_string_member_with_default("device", "") then
        settings:set_string_member("device", device)
        custom = true
    end
    if custom then
        local generated = Json.Generator.new()
        generated:set_root(root)
        local path = GLib.get_user_runtime_dir() .. "/dotfiles-swaync.json"
        assert(generated:to_file(path))
        args = { "swaync", "-c", path }
    end
    local process = assert(Gio.Subprocess.new(args, Gio.SubprocessFlags.NONE))
    process:wait(nil)
    return process:get_if_exited() and process:get_exit_status() or 1
end


if arg[1] and arg[1] ~= "start" then
    io.stderr:write("usage: control-center.lua [start]\n")
    os.exit(64)
end
os.exit(start_panel())
