# SwayNC configuration

The Control Center opens from the Waybar bell. It shows Do Not Disturb, volume,
brightness, media controls, and notifications.

The volume and brightness keys, sliders, and mute control show a gauge at the
top-right notification position. The popup and panel use the Waybar Matugen
palette. The panel launcher uses the configured backlight device if present and
otherwise selects the first available backlight. Check devices with
`brightnessctl --list --class backlight`.

When a virtual audio output is present, the main volume slider uses WirePlumber
directly. It reads the current level each time the panel opens. SwayNC's built-in
per-app mixer is used if `show-per-app` is enabled.

## Update an existing session

After updating the dotfiles in your config directory, reload Hyprland. The
reload applies the key bindings and refreshes the desktop helpers and Control
Center configuration.

```sh
hyprctl reload
```

## Credits

[SwayNC](https://github.com/ErikReider/SwayNotificationCenter) by Erik Reider
and contributors. Original dotfile configuration by Muhammad Haikal Hakim.
