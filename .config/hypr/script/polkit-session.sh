#!/usr/bin/env bash
set -euo pipefail
source "${BASH_SOURCE[0]%/*}/../desktop.sh"

signature=${HYPRLAND_INSTANCE_SIGNATURE:-}
[[ -n $signature ]] || exit 0
exec 9>"$hypr_runtime/dotfiles-polkit-session.lock"
flock -n 9 || exit 0

log_dir=${XDG_STATE_HOME:-$HOME/.local/state}
mkdir -p -- "$log_dir"
unit=hyprpolkitagent.service
ctl=(timeout 2 systemctl --user)
deadline=$(( SECONDS + 10 ))
last_error="No ready Wayland socket for the current Hyprland instance"
last_pid=
reset_used=0

ready_display() {
    local display
    display=$(timeout 1 "$hyprctl_cmd" -j instances 2>/dev/null |
        jq -er --arg signature "$signature" '.[] | select(.instance == $signature) | .wl_socket | strings | select(length > 0)') || return 1
    if [[ $display != /* ]]; then
        [[ -S $hypr_runtime/$display ]] || return 1
    else
        [[ -S $display ]] || return 1
    fi
    timeout 1 "$hyprctl_cmd" -j version >/dev/null 2>&1 || return 1
    printf '%s\n' "$display"
}

while (( SECONDS < deadline )); do
    if ! display=$(ready_display); then
        last_pid=
        last_error="No ready Wayland socket for the current Hyprland instance"
    elif ! status=$("${ctl[@]}" show -p LoadState -p ActiveState -p Result -p MainPID "$unit" 2>&1); then
        last_pid=
        last_error=$status
    else
        case $'\n'$status$'\n' in
            *$'\nLoadState=not-found\n'*)
                last_error="$unit is not installed"
                break
                ;;
            *$'\nActiveState=active\n'*)
                pid=$(awk -F= '$1 == "MainPID" {print $2}' <<< "$status")
                if [[ $pid =~ ^[1-9][0-9]*$ && $pid == "$last_pid" ]]; then
                    exit 0
                fi
                last_pid=$pid
                last_error=$status
                ;;
            *$'\nActiveState=inactive\n'*|*$'\nActiveState=failed\n'*)
                last_pid=
                last_error=$status
                if [[ $'\n'$status$'\n' == *$'\nResult=start-limit-hit\n'* ]] && (( ! reset_used )); then
                    if result=$("${ctl[@]}" reset-failed "$unit" 2>&1); then
                        reset_used=1
                    else
                        last_error=$result
                    fi
                fi
                environment=("WAYLAND_DISPLAY=$display")
                if [[ -n ${XDG_SESSION_ID:-} ]]; then
                    environment+=("XDG_SESSION_ID=$XDG_SESSION_ID")
                fi
                if ! result=$("${ctl[@]}" set-environment "${environment[@]}" 2>&1) ||
                    ! result=$("${ctl[@]}" --no-block start "$unit" 2>&1); then
                    last_error=$result
                fi
                ;;
            *)
                last_pid=
                last_error=$status
                ;;
        esac
    fi
    sleep .4
done

printf '[polkit-session] %s %s did not become active. %s\n' "$(date +%FT%T)" \
    "$unit" "${last_error//$'\n'/ }" >> "$log_dir/dotfiles-desktop.log"
exit 1
