#!/usr/bin/env bash
set -euo pipefail
source "${BASH_SOURCE[0]%/*}/../desktop.sh"

config=$config_home/swaync/config.json
generated=$hypr_runtime/dotfiles-swaync.json
device=$(backlight_device) || device=
virtual=false
if timeout 2 pactl -f json list sinks 2>/dev/null |
    jq -e 'any(.[]; .card == null or .card == 4294967295)' >/dev/null; then
    virtual=true
fi
command_prefix='\"${XDG_CONFIG_HOME:-$HOME/.config}/hypr/adjustment/feedback.sh\" '
temp=$(mktemp "$hypr_runtime/dotfiles-swaync.XXXXXXXX")
trap 'rm -f -- "$temp"' EXIT
jq --arg device "$device" --argjson virtual "$virtual" --arg command "$command_prefix" '
    if $device != "" and ."widget-config".backlight then
        ."widget-config".backlight.device = $device
    else . end
    | if $virtual and ."widget-config".volume and (."widget-config".volume."show-per-app" != true) then
        .widgets |= map(if . == "volume" then "slider#volume" else . end)
        | ."widget-config"."slider#volume" = {
            label: (."widget-config".volume.label // "Volume"),
            cmd_getter: ($command + "volume-level"),
            cmd_setter: ($command + "volume-set $value"),
            min: 0, max: 100, min_limit: 0, max_limit: 100, value_scale: 0
        }
    else . end' "$config" > "$temp"
mv -f -- "$temp" "$generated"

if owner=$(gdbus call --session --timeout 1 --dest org.freedesktop.DBus \
        --object-path /org/freedesktop/DBus --method org.freedesktop.DBus.NameHasOwner \
        org.erikreider.swaync.cc 2>/dev/null) && [[ $owner == '(true,)' ]]; then
    endpoint=(--session --timeout 2 --dest org.erikreider.swaync.cc --object-path /org/erikreider/swaync/cc)
    gdbus call "${endpoint[@]}" --method org.erikreider.swaync.cc.ReloadConfig >/dev/null || true
    gdbus call "${endpoint[@]}" --method org.erikreider.swaync.cc.ReloadCss >/dev/null || true
    exit
fi

exec swaync -c "$generated"
