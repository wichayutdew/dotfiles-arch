-- https://wiki.hypr.land/Configuring/Basics/Autostart/
-------------------
---- AUTOSTART ----
-------------------
local desktop_session = '"${XDG_CONFIG_HOME:-$HOME/.config}/hypr/script/desktop-session.sh"'

hl.on("hyprland.start", function()
	hl.exec_cmd("hypridle")
	hl.exec_cmd("hyprpaper")
	hl.exec_cmd(desktop_session)
	hl.exec_cmd('"${XDG_CONFIG_HOME:-$HOME/.config}/waybar/scripts/run-waybar.sh"')
	hl.exec_cmd("vicinae server")
	hl.exec_cmd("systemctl --user import-environment WAYLAND_DISPLAY && systemctl --user start hyprpolkitagent.service")
end)

hl.on("config.reloaded", function()
	hl.exec_cmd(desktop_session)
end)
