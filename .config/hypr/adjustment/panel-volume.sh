#!/usr/bin/env bash
set -euo pipefail
source "${BASH_SOURCE[0]%/*}/../desktop.sh"

state=$hypr_runtime/dotfiles-swaync-volume

case "${1:-}" in
    consume)
        [[ ${2:-} =~ ^(100|[0-9]{1,2})$ ]] || exit 1
        marker=$state/refresh-$((10#$2))
        [[ -r $marker ]] || exit 1
        exec 9>"$state/lock"
        flock -w .75 9 || exit 1
        read -r expires 2>/dev/null < "$marker" || exit 1
        rm -f -- "$marker"
        [[ $expires =~ ^[0-9]+$ ]] && (( ${EPOCHREALTIME/./} <= expires ))
        exit
        ;;
    sync) ;;
    *) exit 64 ;;
esac

label=$(jq -er '
    select(.widgets | index("slider#volume"))
    | ."widget-config"."slider#volume".label | strings
' "$hypr_runtime/dotfiles-swaync.json") || exit 0

session=(busctl --user --json=short --timeout=250ms)
endpoint=org.erikreider.swaync.cc
panel_path=/org/erikreider/swaync/cc
visibility=$("${session[@]}" call "$endpoint" "$panel_path" "$endpoint" GetVisibility) || exit 0
jq -e '.data[0] == true' <<< "$visibility" >/dev/null || exit 0

mkdir -p -m 700 -- "$state"
exec 9>"$state/lock"
flock -w .5 9 || exit 0

address=$("${session[@]}" call org.a11y.Bus /org/a11y/bus org.a11y.Bus GetAddress |
    jq -er '.data[0]') || exit 0
accessibility=(busctl --address="$address" --json=short --timeout=250ms)

connection_pid() {
    local name=$1
    shift
    "$@" call org.freedesktop.DBus /org/freedesktop/DBus \
        org.freedesktop.DBus GetConnectionUnixProcessID s "$name" | jq -er '.data[0]'
}

panel_pid=$(connection_pid "$endpoint" "${session[@]}") || exit 0
root=/org/a11y/atspi/accessible/root
applications=$("${accessibility[@]}" call org.a11y.atspi.Registry "$root" \
    org.a11y.atspi.Accessible GetChildren | jq -r '.data[0][] | .[0]') || exit 0
destination=
while IFS= read -r app; do
    if [[ -n $app && $(connection_pid "$app" "${accessibility[@]}") == "$panel_pid" ]]; then
        destination=$app
        break
    fi
done <<< "$applications"
[[ -n $destination ]] || exit 0

find_slider() {
    "${accessibility[@]}" call "$destination" /org/a11y/atspi/cache \
        org.a11y.atspi.Cache GetItems | jq -er --arg label "$label" '
        .data[0] | map({path: .[0][1], parent: .[2][1], name: .[6], role: .[7]}) as $widgets
        | [$widgets[] | select(.role == 29 and .name == $label) | .parent] as $rows
        | [$widgets[] | select(.role == 51 and (.parent as $parent | $rows | index($parent))) | .path]
        | select(length == 1) | first
    '
}

if ! slider=$(find_slider); then
    pending=("$root")
    deadline=$(( ${EPOCHREALTIME/./} + 750000 ))
    while (( ${#pending[@]} )); do
        next=()
        for object in "${pending[@]}"; do
            (( ${EPOCHREALTIME/./} < deadline )) || exit 0
            children=$("${accessibility[@]}" call "$destination" "$object" \
                org.a11y.atspi.Accessible GetChildren | jq -r '.data[0][] | .[1]') || continue
            if [[ -n $children ]]; then
                mapfile -t paths <<< "$children"
                next+=("${paths[@]}")
            fi
        done
        if slider=$(find_slider); then break; fi
        pending=("${next[@]}")
    done
    [[ -n $slider ]] || exit 0
fi

shown=$("${accessibility[@]}" get-property "$destination" "$slider" \
    org.a11y.atspi.Value CurrentValue | jq -er '.data | round') || exit 0
level=$("${BASH_SOURCE[0]%/*}/feedback.sh" volume-level) || exit 0
[[ $level =~ ^(100|[0-9]{1,2})$ && $shown != "$level" ]] || exit 0

marker=$state/refresh-$level
printf '%s\n' "$(( ${EPOCHREALTIME/./} + 750000 ))" > "$marker"
if ! "${accessibility[@]}" set-property "$destination" "$slider" org.a11y.atspi.Value CurrentValue d "$level"; then
    rm -f -- "$marker"
fi
