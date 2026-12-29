#!/usr/bin/env bash
set -euo pipefail

[[ ${2:-} == 1 && ${1:-} =~ ^0x[[:xdigit:]]+$ ]] || exit 0
workspace=$(hyprctl -j clients | jq -er --arg address "$1" '
  .[] | select(.address == $address) | .workspace
  | if ((.name // "") | startswith("special:")) then ["special", (.name | ltrimstr("special:") | @json)]
    elif .name == (.id | tostring) or .name == null then ["normal", (.id | tostring | @json)]
    else ["normal", ("name:" + .name | @json)]
    end | join(" ")
')
case "$workspace" in
    "special "*) dispatcher="hl.dsp.workspace.toggle_special(${workspace#* })" ;;
    "normal "*) dispatcher="hl.dsp.focus({ workspace = ${workspace#* } })" ;;
esac
hyprctl dispatch "$dispatcher"
