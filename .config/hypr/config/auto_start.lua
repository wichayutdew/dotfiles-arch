-- https://wiki.hypr.land/Configuring/Basics/Autostart/
-------------------
---- AUTOSTART ----
-------------------
local desktop_session = '"${XDG_CONFIG_HOME:-$HOME/.config}/hypr/script/desktop-session.sh"'
local polkit_session = '"${XDG_CONFIG_HOME:-$HOME/.config}/hypr/script/polkit-session.sh"'

hl.on("hyprland.start", function()
	hl.exec_cmd("hypridle")
	hl.exec_cmd("hyprpaper")
	hl.exec_cmd(desktop_session)
	hl.exec_cmd('"${XDG_CONFIG_HOME:-$HOME/.config}/waybar/scripts/run-waybar.sh"')
	hl.exec_cmd("vicinae server")
	hl.exec_cmd('"${XDG_CONFIG_HOME:-$HOME/.config}/hypr/script/bitwarden-session.sh" --autostart')
	hl.exec_cmd(polkit_session)
end)

hl.on("config.reloaded", function()
	hl.exec_cmd(desktop_session)
	hl.exec_cmd(polkit_session)
end)
