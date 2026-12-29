#!/usr/bin/lua5.1
local directory = arg[0]:match("^(.*)/") or "."
local desktop = dofile(directory .. "/../desktop.lua")
local lgi = require("lgi")
local Gio, GLib = lgi.Gio, lgi.GLib
local Json = lgi.require("Json", "1.0")
local actions = {
    screenshot = { directory .. "/screenshot.sh", "region" },
    picker = { "hyprpicker", "-a" },
    calculator = { "galculator" },
}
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

local recorder, selecting
local function toggle_recording(app)
    if recorder then
        recorder:send_signal(2)
        return
    end
    if selecting then return end
    app:hold()
    selecting = true
    desktop.run({ "swaync-client", "--close-panel" })
    GLib.timeout_add(GLib.PRIORITY_DEFAULT, 230, function()
        local selector, error = Gio.Subprocess.new({ "slurp" }, Gio.SubprocessFlags.STDOUT_PIPE)
        if not selector then
            io.stderr:write("recording: " .. tostring(error) .. "\n")
            selecting = false
            app:release()
            return false
        end
        selector:communicate_utf8_async(nil, nil, function(process, result)
            local output = process:communicate_utf8_finish(result)
            selecting = false
            local geometry = output and output:match("^([%-%d]+,[%-%d]+ %d+x%d+)\n?$")
            if not process:get_successful() or not geometry then app:release(); return end

            local videos = GLib.get_user_special_dir(GLib.UserDirectory.DIRECTORY_VIDEOS)
                or (GLib.get_home_dir() .. "/Videos")
            GLib.mkdir_with_parents(videos, 493)
            local destination = videos .. "/Recording-" .. os.date("%Y%m%d-%H%M%S")
                .. "-" .. GLib.uuid_string_random():sub(1, 8) .. ".mp4"
            local failure
            recorder, failure = Gio.Subprocess.new({ "wf-recorder", "-g", geometry, "-f", destination,
                "-c", "libx264", "-p", "preset=ultrafast" }, Gio.SubprocessFlags.NONE)
            if not recorder then
                io.stderr:write("recording: " .. tostring(failure) .. "\n")
                app:release()
                return
            end
            recorder:wait_async(nil, function(recording, result)
                recording:wait_finish(result)
                if recording:get_successful() and GLib.file_test(destination, "IS_REGULAR") then
                    Gio.Subprocess.new({ "notify-send", "Recording saved", destination }, Gio.SubprocessFlags.NONE)
                else
                    Gio.Subprocess.new({ "notify-send", "Recording failed", "See the session log for details" },
                        Gio.SubprocessFlags.NONE)
                end
                recorder = nil
                app:release()
            end)
        end)
        return false
    end)
end

local action = arg[1]
if action == "start" then os.exit(start_panel()) end
if action == "record" then
    local app = desktop.application("io.github.wichayutdew.DesktopRecording", function(app)
        toggle_recording(app)
    end)
    os.exit(app:run({ arg[0], action }))
end

local command = actions[action]
assert(command, "unknown Control Center action")
desktop.run({ "swaync-client", "--close-panel" })
if action ~= "calculator" then GLib.usleep(230000) end
local process = assert(Gio.Subprocess.new(command, Gio.SubprocessFlags.NONE))
process:wait(nil)
os.exit(process:get_if_exited() and process:get_exit_status() or 1)
