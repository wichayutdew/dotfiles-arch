#!/usr/bin/lua5.1
local directory = arg[0]:match("^(.*)/") or "."
local desktop = dofile(directory .. "/../desktop.lua")
local lgi = require("lgi")
local Gio, GLib = lgi.Gio, lgi.GLib
local pictures = GLib.get_home_dir() .. "/Pictures/"
local normal, dim = pictures .. "wallpaper.jpg", pictures .. "wallpaper-dim.jpg"
local settings = Gio.Settings.new("org.gnome.desktop.interface")
local retry, watching

local function path_for_scheme()
    local dark = settings:get_string("color-scheme") == "prefer-dark"
    local preferred, fallback = normal, dim
    if dark then preferred, fallback = dim, normal end
    for _, path in ipairs({ preferred, fallback }) do
        if GLib.file_test(path, "IS_REGULAR") then return path end
    end
end

local function apply()
    if retry then GLib.source_remove(retry); retry = nil end
    local path = path_for_scheme()
    if not path then
        io.stderr:write("wallpaper: no wallpaper.jpg or wallpaper-dim.jpg in " .. pictures .. "\n")
        return
    end
    local attempts = 0
    local function attempt()
        attempts = attempts + 1
        local reply = desktop.json(desktop.run({ "hyprctl", "monitors", "-j" }))
        local monitors = reply and reply:get_array()
        local error = "no monitor is ready"
        if monitors and monitors:get_length() > 0 then
            local monitor = monitors:get_object_element(0):get_string_member("name")
            local output
            output, error = desktop.run({ "hyprctl", "hyprpaper", "wallpaper", monitor .. "," .. path })
            if output then retry = nil; return false end
        end
        if attempts < 20 then return true end
        io.stderr:write("wallpaper: " .. tostring(error) .. "\n")
        retry = nil
        return false
    end
    if attempt() then retry = GLib.timeout_add(GLib.PRIORITY_DEFAULT, 400, attempt) end
end

local app = desktop.application("io.github.wichayutdew.DesktopWallpaper", function(app, action)
    if action ~= "watch" then return 64 end
    if not watching then
        watching = true
        settings.on_changed["color-scheme"] = apply
        app:hold()
    end
    apply()
end)
os.exit(app:run({ arg[0], arg[1] or "watch" }))
