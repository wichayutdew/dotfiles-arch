-- https://wiki.hypr.land/Configuring/Basics/Autostart/
-------------------
---- AUTOSTART ----
-------------------
hl.on("hyprland.start", function()
	hl.exec_cmd("hypridle")
	hl.exec_cmd("hyprpaper")
	hl.exec_cmd('"${XDG_CONFIG_HOME:-$HOME/.config}/hypr/script/wallpaper.lua" watch')
	hl.exec_cmd('"${XDG_CONFIG_HOME:-$HOME/.config}/hypr/adjustment/feedback.lua" watch')
	hl.exec_cmd('"${XDG_CONFIG_HOME:-$HOME/.config}/hypr/script/control-center.lua" start')
	hl.exec_cmd('"${XDG_CONFIG_HOME:-$HOME/.config}/waybar/scripts/run-waybar.sh"')
	hl.exec_cmd("vicinae server")
	hl.exec_cmd("~/.config/hypr/script/monitor_layout.sh watch")
	hl.exec_cmd("/usr/lib/hyprpolkitagent")
end)
