#!/usr/bin/env bash
set -euo pipefail
source "${BASH_SOURCE[0]%/*}/../desktop.sh"

sink=@DEFAULT_AUDIO_SINK@
source_node=@DEFAULT_AUDIO_SOURCE@

volume_state() {
    local result
    result=$(LC_ALL=C wpctl get-volume "$1") || return 1
    [[ $result =~ ^Volume:[[:space:]]+([[:digit:]]+([.][[:digit:]]+)?) ]] || return 1
    value=$(awk -v level="${BASH_REMATCH[1]}" 'BEGIN { printf "%.0f", (level > 1 ? 1 : level) * 100 }')
    muted=0
    if [[ $result == *'[MUTED]'* ]]; then muted=1; fi
}

brightness_state() {
    local device=$1 current maximum
    [[ -n $device ]] || return 1
    read -r current < "$backlight_root/$device/brightness" || return 1
    read -r maximum < "$backlight_root/$device/max_brightness" || return 1
    [[ $current =~ ^[0-9]+$ && $maximum =~ ^[0-9]+$ ]] || return 1
    (( maximum > 0 )) || return 1
    value=$(( (100 * current + maximum / 2) / maximum ))
    muted=0
}

display_gauge() {
    local kind=$1 visibility icon
    (( value > 100 )) && value=100
    case $kind in
        volume)
            icon=audio-volume-high-symbolic
            if (( muted )); then icon=audio-volume-muted-symbolic; fi
            ;;
        mic)
            icon=audio-input-microphone-symbolic
            if (( muted )); then icon=microphone-sensitivity-muted-symbolic; fi
            ;;
        brightness) icon=display-brightness-symbolic ;;
    esac
    if (( muted )); then value=0; fi

    if visibility=$(gdbus call --session --timeout 1 --dest org.erikreider.swaync.cc \
            --object-path /org/erikreider/swaync/cc --method org.erikreider.swaync.cc.GetVisibility 2>/dev/null) &&
            [[ $visibility == '(false,)' ]] &&
            gdbus call --session --timeout 1 --dest org.freedesktop.Notifications \
                --object-path /org/freedesktop/Notifications --method org.freedesktop.Notifications.Notify \
                'Desktop Adjustment' 0 "$icon" '' '' '[]' \
                "{'value': <int32 $value>, 'transient': <true>, 'synchronous': <'desktop-adjustment'>, 'SWAYNC_BYPASS_DND': <true>}" \
                1250 >/dev/null 2>&1; then
        return
    fi
    "$hyprctl_cmd" eval "dotfiles_adjustment_popup('$kind', $value, $muted)" >/dev/null
}

case "${1:-}" in
    volume-up) wpctl set-volume -l 1 "$sink" 5%+; kind=volume ;;
    volume-down) wpctl set-volume "$sink" 5%-; kind=volume ;;
    volume-mute) wpctl set-mute "$sink" toggle; kind=volume ;;
    mic-mute) wpctl set-mute "$source_node" toggle; kind=mic ;;
    brightness-up|brightness-down)
        device=$(backlight_device) || device=
        options=(-c backlight -e4 -n2)
        if [[ -n $device ]]; then options+=(-d "$device"); fi
        step=5%+
        if [[ $1 == brightness-down ]]; then step=5%-; fi
        brightnessctl "${options[@]}" set "$step" >/dev/null
        kind=brightness
        ;;
    volume-level)
        volume_state "$sink"
        printf '%s\n' "$(( value > 100 ? 100 : value ))"
        exit
        ;;
    volume-set)
        [[ ${2:-} =~ ^(100|[0-9]{1,2})$ ]] || exit 64
        wpctl set-volume "$sink" "$2%"
        kind=volume
        ;;
    *) exit 64 ;;
esac

case $kind in
    volume) volume_state "$sink" || exit 0 ;;
    mic) volume_state "$source_node" || exit 0 ;;
    brightness)
        if [[ -z $device ]]; then device=$(backlight_device) || device=; fi
        brightness_state "$device" || exit 0
        ;;
esac
display_gauge "$kind"
