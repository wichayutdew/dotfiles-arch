#!/usr/bin/env bash
set -euo pipefail
source "${BASH_SOURCE[0]%/*}/../desktop.sh"

panel_volume=${BASH_SOURCE[0]%/*}/panel-volume.sh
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
    local kind=$1 output fifo
    (( value > 100 )) && value=100
    if (( muted )); then value=0; fi
    output=$("$hyprctl_cmd" -j monitors | jq -er '([.[] | select(.focused)] | first // empty).name') || return 0
    [[ $output =~ ^[[:alnum:]_.-]+$ ]] || return 0
    local directory=$hypr_runtime/dotfiles-adjustment
    [[ -p $directory/$output.fifo ]] || return 0

    exec 8>"$directory/updates.lock"
    flock -w .25 8 || return 0
    timeout .15 bash -c 'printf "%s\n" "$2" > "$1"' bash "$directory/$output.fifo" "$kind $value $muted" || return 0
    for fifo in "$directory/"*.fifo; do
        [[ -p $fifo && $fifo != "$directory/$output.fifo" ]] || continue
        timeout .15 bash -c 'printf "hide\n" > "$1"' bash "$fifo" || true
    done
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
        if (( muted )); then value=0; fi
        printf '%s\n' "$(( value > 100 ? 100 : value ))"
        exit
        ;;
    volume-set)
        [[ ${2:-} =~ ^(100|[0-9]{1,2})$ ]] || exit 64
        if "$panel_volume" consume "$2"; then exit 0; fi
        wpctl set-volume "$sink" "$2%"
        kind=volume
        ;;
    *) exit 64 ;;
esac

case $1 in
    volume-up|volume-down)
        pw-play --latency=20ms --volume=0.2 "${BASH_SOURCE[0]%/*}/volume-tick.wav" >/dev/null 2>&1 &
        ;;
esac

case $kind in
    volume)
        volume_state "$sink" || exit 0
        if [[ $1 != volume-set ]] || (( muted )); then
            "$panel_volume" sync >/dev/null 2>&1 &
        fi
        ;;
    mic) volume_state "$source_node" || exit 0 ;;
    brightness)
        if [[ -z $device ]]; then device=$(backlight_device) || device=; fi
        brightness_state "$device" || exit 0
        ;;
esac
display_gauge "$kind"
