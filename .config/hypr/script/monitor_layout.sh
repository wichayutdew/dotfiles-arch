#!/usr/bin/env bash
set -euo pipefail
source "${BASH_SOURCE[0]%/*}/../desktop.sh"

prefix=${HYPR_MONITOR_INTERNAL_PATTERN:-eDP-}
interval=${HYPR_MONITOR_POLL_INTERVAL_SECS:-1}
log_file=${HYPR_MONITOR_LOG_FILE:-${XDG_STATE_HOME:-$HOME/.local/state}/monitor_layout.log}
up_to_date=0

log() { printf '[monitor_layout] %s %s\n' "$(date +%FT%T)" "$*" >&2; }

live_monitors() {
    local socket signature
    local sockets=("$hypr_runtime"/hypr/*/.socket.sock)
    local index
    for ((index=${#sockets[@]}-1; index>=0; index--)); do
        socket=${sockets[index]}
        [[ -S $socket ]] || continue
        signature=${socket%/.socket.sock}
        signature=${signature##*/}
        if monitors=$(HYPRLAND_INSTANCE_SIGNATURE=$signature timeout 2 "$hyprctl_cmd" -j monitors all 2>/dev/null) &&
                jq -e 'type == "array" and length > 0' <<< "$monitors" >/dev/null; then
            export HYPRLAND_INSTANCE_SIGNATURE=$signature
            return
        fi
    done
    return 1
}

current_state() {
    jq -r '
        (map({key: (.id | tostring), value: .name}) | from_entries) as $ids
        | map(select(.disabled != true)
          | (.mirrorOf // "none" | tostring) as $mirror
          | "\(.name)=\(if $mirror == "none" or $mirror == "" then "" else ($ids[$mirror] // "unknown") end)")
        | sort[]' <<< "$monitors"
}

apply_layout() {
    local internal external panel monitor mode current desired int_json ext_json mode_json
    internal=$(jq -c --arg prefix "$prefix" '[.[] | select(.name | startswith($prefix))] | first // empty' <<< "$monitors")
    external=$(jq -c --arg prefix "$prefix" '[.[] | select(.name | startswith($prefix) | not)] | sort_by(.name) | first // empty' <<< "$monitors")
    if [[ -z $internal ]]; then
        log "no built-in monitor matched $prefix"
        return 1
    fi
    panel=$(jq -r '.name' <<< "$internal")
    int_json=$(jq -c '.name' <<< "$internal")
    current=$(current_state)
    desired="$panel="
    mode=preferred
    if [[ -n $external ]]; then
        monitor=$(jq -r '.name' <<< "$external")
        ext_json=$(jq -c '.name' <<< "$external")
        mode=$(jq -er 'select(.width > 0 and .height > 0) | "\(.width)x\(.height)"' <<< "$external") || return 1
        desired=$(printf '%s\n' "$panel=" "$monitor=$panel" | sort)
    fi
    if [[ $current == "$desired" ]] && { [[ -z $external ]] ||
        jq -e --argjson external "$external" '.width == $external.width and .height == $external.height and .scale == 1' <<< "$internal" >/dev/null; }; then
        if (( ! up_to_date )); then log "layout up to date ($panel)"; fi
        up_to_date=1
        return 0
    fi
    up_to_date=0
    log "applying layout (internal=$panel, external=${monitor:-none})"
    if [[ -n $external ]]; then
        mode_json=$(jq -Rn --arg mode "$mode" '$mode')
        timeout 2 "$hyprctl_cmd" eval "hl.monitor({ output = $ext_json, mode = \"preferred\", position = \"0x0\", scale = \"auto\", mirror = $int_json })" &&
        timeout 2 "$hyprctl_cmd" eval "hl.monitor({ output = $int_json, mode = $mode_json, position = \"0x0\", scale = \"1\" })" &&
        timeout 2 "$hyprctl_cmd" eval "hl.dispatch(hl.dsp.focus({ monitor = $int_json }))"
    else
        timeout 2 "$hyprctl_cmd" eval "hl.monitor({ output = $int_json, mode = \"preferred\", position = \"0x0\", scale = \"auto\" })"
    fi
}

case ${1:-} in
    apply) live_monitors && apply_layout; exit ;;
    dry-run) live_monitors && printf 'monitors reported:\n%s\n' "$(current_state)"; exit ;;
    watch) ;;
    *) printf 'usage: monitor_layout.sh {watch|apply|dry-run}\n' >&2; exit 64 ;;
esac

exec 9>"$hypr_runtime/dotfiles-monitor-layout.lock"
flock -n 9 || exit 0
mkdir -p -- "$(dirname -- "$log_file")"
exec >> "$log_file" 2>&1
last_signature= unavailable_since=$SECONDS
while :; do
    if live_monitors; then
        unavailable_since=$SECONDS
        if [[ $last_signature != "$HYPRLAND_INSTANCE_SIGNATURE" ]]; then
            up_to_date=0
            last_signature=$HYPRLAND_INSTANCE_SIGNATURE
        fi
        apply_layout || true
    else
        up_to_date=0
        if (( SECONDS - unavailable_since >= 30 )); then
            log "no live Hyprland instance for 30s, exiting"
            exit 0
        fi
    fi
    sleep "$interval"
done
