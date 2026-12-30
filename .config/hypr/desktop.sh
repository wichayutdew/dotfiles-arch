#!/usr/bin/env bash

config_home=${XDG_CONFIG_HOME:-$HOME/.config}
hypr_runtime=${XDG_RUNTIME_DIR:-/run/user/$UID}
hyprctl_cmd=${HYPRCTL:-hyprctl}
backlight_root=${HYPR_BACKLIGHT_DIR:-/sys/class/backlight}

backlight_device() {
    local preferred entry
    preferred=$(jq -r '."widget-config".backlight.device // empty' "$config_home/swaync/config.json" 2>/dev/null) || preferred=
    if [[ -n $preferred && -r $backlight_root/$preferred/brightness ]]; then
        printf '%s\n' "$preferred"
        return
    fi
    for entry in "$backlight_root"/*; do
        if [[ -r $entry/brightness ]]; then
            printf '%s\n' "${entry##*/}"
            return
        fi
    done
    return 1
}

show_message() {
    "$hyprctl_cmd" notify -1 2400 0 "$*" >/dev/null 2>&1 || printf '%s\n' "$*" >&2
}
