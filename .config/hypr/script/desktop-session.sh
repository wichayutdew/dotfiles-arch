#!/usr/bin/env bash
set -euo pipefail
source "${BASH_SOURCE[0]%/*}/../desktop.sh"

directory=${BASH_SOURCE[0]%/*}
exec 9>"$hypr_runtime/dotfiles-desktop-session.lock"
flock -n 9 || exit 0
mkdir -p -- "${XDG_STATE_HOME:-$HOME/.local/state}"
log=${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles-desktop.log

for process in /proc/[0-9]*; do
    [[ -O $process && -r $process/cmdline ]] || continue
    {
        IFS= read -r -d '' executable &&
        IFS= read -r -d '' script || continue
        IFS= read -r -d '' action || action=
    } < "$process/cmdline" 2>/dev/null || continue
    case "${executable##*/}" in
        lua5.1)
            case "$script" in
                "$config_home/hypr/adjustment/feedback.lua"|"$config_home/hypr/script/wallpaper.lua"|\
                "$config_home/hypr/script/monitor_layout.lua"|"$config_home/hypr/script/control-center.lua")
                    kill -TERM "${process##*/}" 2>/dev/null || true
                    ;;
            esac
            ;;
        bash)
            if [[ $script == "$directory/wallpaper.sh" && $action == watch ]]; then
                kill -TERM "${process##*/}" 2>/dev/null || true
            fi
            ;;
    esac
done

"$directory/wallpaper.sh" watch >> "$log" 2>&1 9>&- &
"$directory/monitor_layout.sh" watch >> "$log" 2>&1 9>&- &
"$directory/control-center.sh" >> "$log" 2>&1 9>&- &
