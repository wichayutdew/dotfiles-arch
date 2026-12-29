# SwayNC configuration

The Control Center opens from the Waybar bell. Its shortcuts select a screenshot
region, start or stop a region recording, copy a color, open the calculator, or
toggle mute. Recordings are saved in your Videos folder.

The volume and brightness keys, sliders, and mute control show a gauge at the
top-right notification position. The popup and panel use the Waybar Matugen
palette. The panel launcher uses the configured backlight device if present and
otherwise uses the first available backlight. Check devices with
`brightnessctl --list --class backlight`.

When a virtual audio output is present, the main volume slider uses WirePlumber
directly. It reads the current level each time the panel opens. SwayNC's built-in
per-app mixer is used if `show-per-app` is enabled.

## Update an existing session

Install the declared packages with `./.config/install-packages.sh` from the
repository root, then log out and back in to reload the Waybar glyph font and start the
Lua services. `hyprctl reload` applies key bindings but does not rerun startup
hooks. To restart only the Control Center, close the existing SwayNC process and run
the same launcher Hyprland uses.

```sh
pkill -x swaync
"${XDG_CONFIG_HOME:-$HOME/.config}/hypr/script/control-center.lua" start
```

For live adjustment diagnostics, run the helper from a terminal in the Hyprland
session. `watch` starts the observer, and `volume-up` also exercises on-demand
popup startup.

```sh
"${XDG_CONFIG_HOME:-$HOME/.config}/hypr/adjustment/feedback.lua" watch
```

## Credits

[SwayNC](https://github.com/ErikReider/SwayNotificationCenter) by Erik Reider
and contributors. Original dotfile configuration by Muhammad Haikal Hakim.
