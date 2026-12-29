local lgi = require("lgi")
local Gio, GLib = lgi.Gio, lgi.GLib
local Json = lgi.require("Json", "1.0")
local desktop = { config = GLib.get_user_config_dir() }
local backlights = os.getenv("HYPR_BACKLIGHT_DIR") or "/sys/class/backlight"

function desktop.run(args)
    table.insert(args, 1, "2")
    table.insert(args, 1, "timeout")
    local launcher = Gio.SubprocessLauncher.new(Gio.SubprocessFlags.STDOUT_PIPE + Gio.SubprocessFlags.STDERR_PIPE)
    launcher:setenv("LC_ALL", "C", true)
    local process, error = launcher:spawnv(args)
    if not process then return nil, tostring(error) end
    local output, stderr = process:communicate_utf8()
    if not process:get_successful() then
        return nil, stderr ~= "" and stderr or output
    end
    return output
end

function desktop.json(output)
    local parser = Json.Parser()
    if output and parser:load_from_data(output, #output) then return parser:get_root() end
end

function desktop.backlight_config()
    local parser = Json.Parser()
    if parser:load_from_file(desktop.config .. "/swaync/config.json") then
        local root = parser:get_root()
        local widgets = root:get_object():get_object_member("widget-config")
        return root, widgets and widgets:get_object_member("backlight")
    end
end

function desktop.backlight()
    local _, settings = desktop.backlight_config()
    local preferred = settings and settings:get_string_member_with_default("device", "") or ""
    local function valid(name)
        return name ~= "" and GLib.file_test(backlights .. "/" .. name .. "/brightness", "IS_REGULAR")
    end
    if valid(preferred) then return preferred, backlights .. "/" .. preferred end

    local entries = Gio.File.new_for_path(backlights):enumerate_children("standard::name", 0)
    if not entries then return end
    local devices = {}
    for entry in function() return entries:next_file() end do
        local name = entry:get_name()
        if valid(name) then devices[#devices + 1] = name end
    end
    entries:close()
    table.sort(devices)
    if devices[1] then return devices[1], backlights .. "/" .. devices[1] end
end

function desktop.application(id, callback)
    local app = Gio.Application.new(id, Gio.ApplicationFlags.HANDLES_COMMAND_LINE)
    app.on_command_line = function(_, line)
        local arguments = line:get_arguments()
        local ok, status = pcall(callback, app, arguments[2], arguments[3])
        if not ok then
            line:printerr_literal(tostring(status) .. "\n")
            status = 1
        end
        status = status or 0
        line:set_exit_status(status)
        if line:get_is_remote() then line:done() end
        return status
    end
    return app
end

return desktop
