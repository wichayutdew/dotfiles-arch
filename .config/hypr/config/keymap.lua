-- https://wiki.hypr.land/Configuring/Basics/Binds
---------------------
---- KEYBINDINGS ----
---------------------
---- APPS ----
local spotlight = "vicinae toggle"
local terminal = "ghostty"
local browser = "ladybird"
local pwdManager = "bitwarden"
local notes = "obsidian"
local music = "spotify"
-- local agentHarness = "grok-build"

local cmd = "ALT"
local opt = "SUPER"

---- BASIC COMMAND ----
hl.bind(cmd .. " + Q", hl.dsp.window.close())
hl.bind(cmd .. " + Space", hl.dsp.exec_cmd(spotlight))
hl.bind(cmd .. " + grave", hl.dsp.exec_cmd("hyprctl switchxkblayout all next")) -- language switch

---- SCREENSHOT ----
local screenshot = '"${XDG_CONFIG_HOME:-$HOME/.config}/hypr/script/screenshot.lua" '
-- Region selection + annotate
hl.bind(cmd .. " + SHIFT + F", hl.dsp.exec_cmd(screenshot .. "region"))
-- Focused window capture
hl.bind(cmd .. " + SHIFT + G", hl.dsp.exec_cmd(screenshot .. "window"))
-- Full screen capture
hl.bind(cmd .. " + SHIFT + H", hl.dsp.exec_cmd(screenshot .. "full"))
hl.bind(cmd .. " + SHIFT + K", hl.dsp.exec_cmd(screenshot .. "ocr"))

---- SCREEN LOCK ----
hl.bind("CTRL + ALT + Q", hl.dsp.exec_cmd("swaylock"))

---- APP LAUNCHER ----
hl.define_submap("🚀", function()
	hl.bind("C", hl.dsp.exec_cmd(terminal))
	hl.bind("B", hl.dsp.exec_cmd(browser))
	hl.bind("P", hl.dsp.exec_cmd(pwdManager))
	hl.bind("N", hl.dsp.exec_cmd(notes))
	hl.bind("M", hl.dsp.exec_cmd(music))
	-- hl.bind("J", hl.dsp.exec_cmd(agentHarness))
	hl.bind("catchall", hl.dsp.submap("reset"))
end)
hl.bind(opt .. " + A", hl.dsp.submap("🚀"))

---- WINDOW MANAGEMENT ----
hl.define_submap("🪟", function()
	hl.bind("H", hl.dsp.focus({ direction = "left" }))
	hl.bind("L", hl.dsp.focus({ direction = "right" }))
	hl.bind("K", hl.dsp.focus({ direction = "up" }))
	hl.bind("J", hl.dsp.focus({ direction = "down" }))
	hl.bind("Tab", hl.dsp.window.cycle_next())
	hl.bind("SHIFT + H", hl.dsp.window.move({ direction = "left" }))
	hl.bind("SHIFT + L", hl.dsp.window.move({ direction = "right" }))
	hl.bind("SHIFT + K", hl.dsp.window.move({ direction = "up" }))
	hl.bind("SHIFT + J", hl.dsp.window.move({ direction = "down" }))
	hl.bind("T", hl.dsp.window.float({ action = "toggle" }))
	hl.bind("F", function()
		local window = hl.get_active_window()
		if window then
			hl.dispatch(hl.dsp.window.fullscreen({ window = window, mode = "fullscreen", action = "toggle" }))
		end
	end)
	hl.bind("Q", hl.dsp.submap("reset"))
end)
hl.bind(opt .. " + B", hl.dsp.submap("🪟"))

---- WORKSPACE ----
hl.bind(opt .. " + S", hl.dsp.focus({ workspace = 1 }))
hl.bind(opt .. " + D", hl.dsp.focus({ workspace = 2 }))
hl.bind(opt .. " + F", hl.dsp.focus({ workspace = 3 }))
hl.bind(opt .. " + G", hl.dsp.focus({ workspace = 4 }))
hl.bind(opt .. " + SHIFT + S", hl.dsp.window.move({ workspace = 1 }))
hl.bind(opt .. " + SHIFT + D", hl.dsp.window.move({ workspace = 2 }))
hl.bind(opt .. " + SHIFT + F", hl.dsp.window.move({ workspace = 3 }))
hl.bind(opt .. " + SHIFT + G", hl.dsp.window.move({ workspace = 4 }))

---- MOUSE ----
hl.bind(opt .. " + mouse:272", hl.dsp.window.drag(), { mouse = true })
hl.bind(opt .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })

---- SYSTEM ----
local controls = '"${XDG_CONFIG_HOME:-$HOME/.config}/hypr/adjustment/feedback.lua" '
local brightness = 'device=$(' .. controls .. 'backlight-device 2>/dev/null); '
	.. 'set -- -c backlight -e4 -n2; [ -z "$device" ] || set -- "$@" -d "$device"; '
	.. 'brightnessctl "$@" set '
local feedback_keys = {
	{ "XF86AudioRaiseVolume", "wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+", "volume", true },
	{ "XF86AudioLowerVolume", "wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-", "volume", true },
	{ "XF86AudioMute", "wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle", "volume", false },
	{ "XF86AudioMicMute", "wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle", "mic", false },
	{ "XF86MonBrightnessUp", brightness .. "5%+", "brightness", true },
	{ "XF86MonBrightnessDown", brightness .. "5%-", "brightness", true },
}
for _, binding in ipairs(feedback_keys) do
	local key, command, gauge, repeat_key = binding[1], binding[2], binding[3], binding[4]
	hl.bind(key, hl.dsp.exec_cmd(command .. " && " .. controls .. "show " .. gauge), {
		locked = true,
		repeating = repeat_key,
		submap_universal = true,
	})
end

-- Requires playerctl
hl.bind("XF86AudioNext", hl.dsp.exec_cmd("playerctl next"), { locked = true })
hl.bind("XF86AudioPause", hl.dsp.exec_cmd("playerctl play-pause"), { locked = true })
hl.bind("XF86AudioPlay", hl.dsp.exec_cmd("playerctl play-pause"), { locked = true })
hl.bind("XF86AudioPrev", hl.dsp.exec_cmd("playerctl previous"), { locked = true })
hl.bind("F7", hl.dsp.exec_cmd("playerctl play-pause"), { locked = true })
