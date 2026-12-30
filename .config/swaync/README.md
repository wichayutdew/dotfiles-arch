# SwayNC configuration

The Control Center opens from the Waybar bell. It shows Do Not Disturb, volume,
brightness, media controls, and notifications.

The volume and brightness keys and mute control show a compact gauge below the
middle of the menu bar while the panel is open or closed. Volume up and down
play a short tick through the active audio output. The panel and
notifications use the Waybar Matugen palette. The panel launcher uses the
configured backlight device if present and otherwise selects the first available
backlight. Check devices with
`brightnessctl --list --class backlight`.

When a virtual audio output is present, the main volume slider uses WirePlumber
directly. It reads the current level each time the panel opens and follows the
physical volume and mute keys while open when GTK accessibility is available.
Mute empties the track and unmute restores the saved level. SwayNC's built-in
per-app mixer is used if `show-per-app` is enabled.

## Update an existing session

After updating the dotfiles in your config directory, reload Hyprland and
Waybar to apply the key bindings, desktop helpers, and adjustment gauge.

```sh
hyprctl reload
pkill -USR2 -u "$(id -u)" -x waybar
```

## Credits

[SwayNC](https://github.com/ErikReider/SwayNotificationCenter) by Erik Reider
and contributors. Original dotfile configuration by Muhammad Haikal Hakim.
