# SwayNC Configuration

Simple SwayNC configuration for Hyprland with:

- Notification Center
- Do Not Disturb toggle
- Buttons Grid shortcuts
- Volume slider
- Backlight slider
- MPRIS media controls
- Notification history

---

### Dependencies

| Dependency | Purpose |
| :--- | :--- |
| **`grimblast`** | Screenshot utility. |
| **`hyprpicker`** | Color picker utility. |
| **`wl-screenrec`** | Screen and audio recorder. |
| **`galculator`** | Calculator with scientific and algebraic modes. |

---

### Buttons Grid

The `buttons-grid` section uses custom scripts for screenshot and screen recording commands to keep the configuration clean and easier to manage.

Example:

```json
"actions": [
  {
    "label": "",
    "command": "swaync-client -cp; sleep 0.3; path/to/your/script.sh"
  },
  {
    "label": "󰹑",
    "command": "swaync-client -cp; sleep 0.3; path/to/your/script.sh"
  }
]
```

> [!NOTE]
> Make sure your script has been given permission.

---

### Backlight Device

The brightness keys and overlay use the backlight device selected in SwayNC
when available. Check available devices with `brightnessctl --list --class backlight`
and set `widget-config.backlight.device` if your display uses a different name.

### Adjustment overlay

Hyprland starts the GTK layer-shell overlay with `hypr/adjustment/controls.py watch`.
The volume, mute and backlight controls show a short gauge in the top-right
notification area. The overlay and panel follow Waybar's Matugen palette.

---

# Credits

* **[SwayNC](https://github.com/ErikReider/SwayNotificationCenter)** - Created by **ErikReider**. Thanks for the customizable notifications and panel center.
* Along with the developers and contributors.

---
Developed by Muhammad Haikal Hakim.
