#!/usr/bin/lua5.1
local directory = arg[0]:match("^(.*)/") or "."
local desktop = dofile(directory .. "/../desktop.lua")
local lgi = require("lgi")
local Gio, GLib = lgi.Gio, lgi.GLib
local flags = Gio.SubprocessFlags
local mode = arg[1] or "full"

local function run(command, input, options)
    if input then options = options + flags.STDIN_PIPE end
    local process, error = Gio.Subprocess.new(command, options)
    assert(process, tostring(error))
    local output = process:communicate(input)
    return output, process:get_successful()
end

local function window_geometry()
    local reply = desktop.json(desktop.run({ "hyprctl", "-j", "activewindow" }))
    local window = reply and reply:get_object()
    assert(window and window:has_member("at") and window:has_member("size"), "no focused window to capture")
    local position = window:get_array_member("at")
    local size = window:get_array_member("size")
    assert(position and size and position:get_length() == 2 and size:get_length() == 2,
        "no focused window to capture")
    return ("%d,%d %dx%d"):format(position:get_int_element(0), position:get_int_element(1),
        size:get_int_element(0), size:get_int_element(1))
end

local function capture()
    local geometry
    if mode == "region" or mode == "ocr" then
        local output, selected = run({ "slurp" }, nil, flags.STDOUT_PIPE)
        if not selected or not output or output:get_size() == 0 then return end
        geometry = output:get_data():match("^%s*([%-]?%d+,[%-]?%d+ %d+x%d+)%s*$")
        assert(geometry, "invalid selection geometry")
    elseif mode == "window" then
        geometry = window_geometry()
    elseif mode ~= "full" then
        error("usage: screenshot.lua [full|region|window|ocr]")
    end

    local capture_args = geometry and { "grim", "-g", geometry, "-" } or { "grim", "-" }
    local image, captured = run(capture_args, nil, flags.STDOUT_PIPE)
    assert(captured and image and image:get_size() > 0, "could not capture the selected area")
    return image
end

local function notify(title, message)
    Gio.Subprocess.new({ "notify-send", title, message }, flags.NONE)
end

local function main()
    local image = capture()
    if not image then return end
    if mode == "ocr" then
        local output, recognized = run({ "tesseract", "stdin", "stdout", "-l", "eng+tha", "--psm", "6" },
            image, flags.STDOUT_PIPE)
        assert(recognized and output, "text recognition failed")
        local text = (output:get_data() or ""):gsub("\f", "\n"):match("^%s*(.-)%s*$")
        if text == "" then
            notify("Text capture", "No readable text found.")
            return
        end
        local _, copied = run({ "wl-copy", "--type", "text/plain;charset=utf-8" }, GLib.Bytes.new(text), flags.NONE)
        assert(copied, "could not copy text to the clipboard")
        notify("Text capture", "Copied text to the clipboard.")
        return
    end

    local folder = GLib.get_home_dir() .. "/Pictures/Screenshots"
    assert(GLib.mkdir_with_parents(folder, 493) == 0, "could not create the screenshot folder")
    local _, annotated = run({ "satty", "--filename", "-" }, image, flags.NONE)
    assert(annotated, "Satty could not open the screenshot")
end

local ok, failure = pcall(main)
if not ok then
    local message = tostring(failure):match("^.-:%d+: (.*)$") or tostring(failure)
    io.stderr:write(message .. "\n")
    notify(mode == "ocr" and "Text capture failed" or "Screenshot failed", message)
    os.exit(1)
end
