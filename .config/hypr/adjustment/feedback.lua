#!/usr/bin/lua5.1
local directory = arg[0]:match("^(.*)/") or "."
local desktop = dofile(directory .. "/../desktop.lua")
local lgi = require("lgi")
local Gio, GLib = lgi.Gio, lgi.GLib
local signal_add = lgi.require("GLibUnix", "2.0").signal_add

local sink, source = "@DEFAULT_AUDIO_SINK@", "@DEFAULT_AUDIO_SOURCE@"
local actions = {
    ["volume-up"] = { "volume", "set-volume", "-l", "1", sink, "5%+" },
    ["volume-down"] = { "volume", "set-volume", sink, "5%-" },
    ["volume-mute"] = { "volume", "set-mute", sink, "toggle" },
    ["mic-mute"] = { "mic", "set-mute", source, "toggle" },
}
local controls = { "volume", "mic", "brightness" }
local icons = {
    volume = { "audio-volume-high-symbolic", "audio-volume-muted-symbolic" },
    mic = { "audio-input-microphone-symbolic", "microphone-sensitivity-muted-symbolic" },
    brightness = { "display-brightness-symbolic" },
}
local function read_number(path)
    local file = io.open(path)
    if not file then return end
    local value = tonumber(file:read("*l"))
    file:close()
    return value
end

local backlight_path
local function read_state(control)
    if control == "brightness" then
        if not backlight_path then return end
        local value = read_number(backlight_path .. "/brightness")
        local maximum = read_number(backlight_path .. "/max_brightness")
        if value and maximum and maximum > 0 then return value / maximum, false end
        return
    end
    local output = desktop.run({ "wpctl", "get-volume", control == "volume" and sink or source })
    if output then return tonumber(output:match("Volume: ([%d.]+)")), output:find("[MUTED]", 1, true) ~= nil end
end

local function alter(action, input)
    if action == "volume-set" then
        local level = tonumber(input)
        assert(level and level >= 0 and level <= 100, "invalid volume percentage")
        return "volume", desktop.run({ "wpctl", "set-volume", sink, ("%.0f%%"):format(level) })
    end
    local audio = actions[action]
    if audio then
        local argv = { "wpctl" }
        for index = 2, #audio do argv[#argv + 1] = audio[index] end
        return audio[1], desktop.run(argv)
    end
    if action ~= "brightness-up" and action ~= "brightness-down" then
        return nil, nil, "unknown action " .. tostring(action)
    end
    local device, path = desktop.backlight()
    if not device then return nil, nil, "no backlight device found" end
    backlight_path = path
    return "brightness", desktop.run({ "brightnessctl", "-c", "backlight", "-d", device,
        "-e4", "-n2", "set", action == "brightness-up" and "5%+" or "5%-" })
end

local window, icon, gauge, layer, gtk
local style_monitor, hide_timer
local function build_popup()
    gtk = lgi.require("Gtk", "3.0")
    layer = lgi.require("GtkLayerShell", "0.1")
    assert(layer.is_supported(), "desktop adjustment: Wayland layer shell is unavailable")
    window = gtk.Window { decorated = false, resizable = false }
    window:get_style_context():add_class("adjustment-window")
    layer.init_for_window(window)
    layer.set_namespace(window, "desktop-adjustment")
    layer.set_layer(window, layer.Layer.OVERLAY)
    layer.set_keyboard_mode(window, layer.KeyboardMode.NONE)
    layer.set_exclusive_zone(window, 0)
    for _, edge in ipairs({ layer.Edge.TOP, layer.Edge.RIGHT }) do
        layer.set_anchor(window, edge, true)
        layer.set_margin(window, edge, 8)
    end
    window.on_map = function()
        window:get_window():input_shape_combine_region(lgi.cairo.Region.create(), 0, 0)
    end

    local content = gtk.Box { orientation = "HORIZONTAL", spacing = 12, width_request = 348 }
    content:get_style_context():add_class("adjustment")
    icon = gtk.Image { pixel_size = 24 }
    gauge = gtk.ProgressBar { hexpand = true, valign = "CENTER" }
    content:pack_start(icon, false, false, 0)
    content:pack_start(gauge, true, true, 0)
    window:add(content)

    local style = gtk.CssProvider()
    local function reload_style()
        style:load_from_path(directory .. "/style.css")
    end
    reload_style()
    gtk.StyleContext.add_provider_for_screen(window:get_screen(), style, gtk.STYLE_PROVIDER_PRIORITY_USER)
    local tokens = Gio.File.new_for_path(desktop.config .. "/waybar/tokens")
    style_monitor = tokens:monitor_directory(Gio.FileMonitorFlags.WATCH_MOVES)
    if style_monitor then
        style_monitor.on_changed = function(_, file, other, event)
            if (event == "CHANGES_DONE_HINT" or event == "MOVED_IN" or event == "RENAMED")
                and (file:get_basename() == "colors.css" or (other and other:get_basename() == "colors.css")) then
                reload_style()
            end
        end
    end
end

local function show(control, value, muted)
    if not window then build_popup() end
    icon:set_from_icon_name(icons[control][muted and 2 or 1], gtk.IconSize.LARGE_TOOLBAR)
    gauge:set_fraction(muted and 0 or math.min(1, math.max(0, value)))
    if not window:get_visible() then
        local display = window:get_display()
        if display:get_n_monitors() > 1 then
            local reply = desktop.json(desktop.run({ "hyprctl", "monitors", "-j" }))
            local monitors = reply and reply:get_array()
            local focused
            for index = 0, (monitors and monitors:get_length() or 0) - 1 do
                local monitor = monitors:get_object_element(index)
                if monitor:get_boolean_member_with_default("focused", false) then
                    focused = display:get_monitor_at_point(monitor:get_int_member("x"), monitor:get_int_member("y"))
                    break
                end
            end
            layer.set_monitor(window, focused)
        end
        window:show_all()
    end
    if hide_timer then GLib.source_remove(hide_timer) end
    hide_timer = GLib.timeout_add(GLib.PRIORITY_DEFAULT, 1350, function()
        window:hide()
        hide_timer = nil
        return false
    end)
end

local previous = {}
local function sample(control, explicit)
    local value, muted = read_state(control)
    local prior = previous[control]
    if not value then
        previous[control] = nil
        return false
    end
    previous[control] = { value, muted }
    if explicit or (prior and (value ~= prior[1] or muted ~= prior[2])) then
        show(control, value, muted)
    end
    return true
end

local watching, subscription
local function subscribe()
    local launcher = Gio.SubprocessLauncher.new(Gio.SubprocessFlags.STDOUT_PIPE + Gio.SubprocessFlags.STDERR_SILENCE)
    launcher:setenv("LC_ALL", "C", true)
    subscription = launcher:spawnv({ "pactl", "subscribe" })
    if not subscription then return false end
    local stream = Gio.DataInputStream.new(subscription:get_stdout_pipe())
    local function next_event()
        stream:read_line_async(GLib.PRIORITY_DEFAULT, nil, function(input, result)
            local line = input:read_line_finish_utf8(result)
            if not line then return end
            if line:find(" on sink ", 1, true) or line:find(" on server", 1, true) then sample("volume") end
            if line:find(" on source ", 1, true) or line:find(" on server", 1, true) then sample("mic") end
            next_event()
        end)
    end
    next_event()
    subscription:wait_async(nil, function(process, result)
        process:wait_finish(result)
        subscription = nil
    end)
    return true
end

local function start_watcher(app)
    if watching then return end
    watching = true
    app:hold()
    local _, path = desktop.backlight()
    backlight_path = path
    for _, control in ipairs(controls) do sample(control) end
    subscribe()
    GLib.timeout_add_seconds(GLib.PRIORITY_DEFAULT, 1, function()
        if not subscription then
            sample("volume")
            sample("mic")
            subscribe()
        end
        if not backlight_path then
            local _, device_path = desktop.backlight()
            backlight_path = device_path
        end
        return true
    end)
    GLib.timeout_add(GLib.PRIORITY_DEFAULT, 160, function()
        if not sample("brightness") then backlight_path = nil end
        return true
    end)
end

if arg[1] == "volume-level" then
    local value = assert(read_state("volume"), "could not read output volume")
    print(math.floor(math.min(value, 1) * 100 + 0.5))
    return
end

local app = desktop.application("io.github.wichayutdew.LuaDesktopAdjustment", function(app, action, input)
    if action == "watch" then start_watcher(app); return end
    local control, output, error = alter(action, input)
    assert(output, "desktop adjustment: " .. (error or "could not apply " .. tostring(action)))
    start_watcher(app)
    assert(sample(control, true), "desktop adjustment: could not read " .. control)
end)
local function quit()
    if subscription then subscription:force_exit() end
    app:quit()
    return false
end
signal_add(GLib.PRIORITY_DEFAULT, 15, quit)
signal_add(GLib.PRIORITY_DEFAULT, 2, quit)
os.exit(app:run({ arg[0], arg[1] or "watch", arg[2] }))
