#!/usr/bin/env bash
set -euo pipefail

output=${WAYBAR_OUTPUT_NAME:-}
[[ $output =~ ^[[:alnum:]_.-]+$ ]] || exit 0
directory=${XDG_RUNTIME_DIR:-/run/user/$UID}/dotfiles-adjustment
mkdir -p -m 700 -- "$directory"
fifo=$directory/$output.fifo
exec 9>"$directory/$output.lock"
flock -w 2 9 || exit 0
rm -f -- "$fifo"
mkfifo -- "$fifo"
trap 'rm -f -- "$fifo"' EXIT
trap 'exit' HUP INT TERM
exec 8<>"$fifo"

printf '{"text":""}\n'
while IFS=' ' read -r kind value muted <&8; do
    while [[ $kind != hide ]]; do
        case "$kind:$muted" in
            volume:0) icon=󰕾 ;;
            volume:1) icon=󰝟 ;;
            brightness:0) icon=󰃠 ;;
            mic:0) icon=󰍬 ;;
            mic:1) icon=󰍭 ;;
            *) break ;;
        esac
        [[ $value =~ ^(100|[0-9]{1,2})$ ]] || break
        filled=$(( (10#$value * 14 + 50) / 100 ))
        track=━━━━━━━━━━━━━━
        printf '{"text":"%s %s<span alpha=\\"40%%\\">%s</span>"}\n' "$icon" "${track:0:filled}" "${track:filled}"
        IFS=' ' read -r -t 1.15 kind value muted <&8 || break
    done
    printf '{"text":""}\n'
done
