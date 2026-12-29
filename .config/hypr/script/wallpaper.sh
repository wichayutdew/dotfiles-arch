#!/usr/bin/env bash
set -euo pipefail
source "${BASH_SOURCE[0]%/*}/../desktop.sh"

wallpaper_dir=$HOME/Pictures
declare -A sent

theme_mode() {
    local mode
    if command -v darkman >/dev/null && mode=$(timeout 1 darkman get 2>/dev/null); then
        case "$mode" in
            dark|light) printf '%s\n' "$mode"; return ;;
        esac
    fi
    mode=$(gsettings get org.gnome.desktop.interface color-scheme) || return 1
    if [[ $mode == "'prefer-dark'" ]]; then
        printf 'dark\n'
    else
        printf 'light\n'
    fi
}

wanted_image() {
    local mode preferred fallback
    mode=$(theme_mode) || return 1
    preferred=$wallpaper_dir/wallpaper.jpg
    fallback=$wallpaper_dir/wallpaper-dim.jpg
    if [[ $mode == dark ]]; then
        preferred=$wallpaper_dir/wallpaper-dim.jpg
        fallback=$wallpaper_dir/wallpaper.jpg
    fi
    if [[ -r $preferred && -f $preferred ]]; then
        realpath -e -- "$preferred"
    elif [[ -r $fallback && -f $fallback ]]; then
        realpath -e -- "$fallback"
    else
        printf 'wallpaper: no wallpaper.jpg or wallpaper-dim.jpg in %s\n' "$wallpaper_dir" >&2
        return 1
    fi
}

source_outputs() {
    local monitors=${1:-}
    if [[ -z $monitors ]]; then monitors=$(timeout 2 "$hyprctl_cmd" -j monitors) || return 1; fi
    jq -er '
        [.[] | select(.disabled != true)
            | select(.mirrorOf == null or .mirrorOf == "none" or .mirrorOf == "")
            | .name] | select(length > 0) | sort[]' <<< "$monitors"
}

active_paths() {
    timeout 2 "$hyprctl_cmd" hyprpaper listactive
}

refresh_wallpaper() {
    local outputs=$1 path=$2 attempt=$3 force=${4:-0} active output visible pending=0
    active=$(active_paths) || return 1
    while IFS= read -r output; do
        [[ -n $output ]] || continue
        visible=0
        if [[ $'\n'$active$'\n' == *$'\n'"$output: $path"$'\n'* ]]; then visible=1; fi
        if (( ! visible || (force && ! ${sent[$output]:-0}) )); then
            pending=1
            if (( ! ${sent[$output]:-0} || attempt - sent[$output] >= 4 )); then
                if timeout 2 "$hyprctl_cmd" hyprpaper wallpaper "$output,$path" >/dev/null; then
                    sent[$output]=$attempt
                fi
            fi
        fi
    done <<< "$outputs"
    (( ! pending ))
}

case "${1:-watch}" in
    status) active_paths; exit ;;
    apply)
        image=$(wanted_image) || exit 1
        for ((attempt=1; attempt<=16; attempt++)); do
            if outputs=$(source_outputs) && refresh_wallpaper "$outputs" "$image" "$attempt" 1; then exit; fi
            sleep .4
        done
        printf 'wallpaper: could not confirm %s on the active displays\n' "$image" >&2
        exit 1
        ;;
    watch) ;;
    *) printf 'usage: wallpaper.sh {watch|apply|status}\n' >&2; exit 64 ;;
esac

exec 9>"$hypr_runtime/dotfiles-wallpaper.lock"
flock -w 5 9 || exit 0
last_image= last_outputs= missing_image= attempt=0 force=0
unavailable_since=$SECONDS
while :; do
    if ! monitors=$(timeout 2 "$hyprctl_cmd" -j monitors 2>/dev/null); then
        (( SECONDS - unavailable_since < 30 )) || exit 0
        sleep 1
        continue
    fi
    unavailable_since=$SECONDS
    if ! image=$(wanted_image 2>&1); then
        if [[ $missing_image != "$image" ]]; then printf '%s\n' "$image" >&2; fi
        missing_image=$image
        last_image=
    elif outputs=$(source_outputs "$monitors" 2>/dev/null); then
        missing_image=
        fingerprint=$(stat -Lc '%d:%i:%y:%z:%s' -- "$image") || continue
        identity=$image:$fingerprint
        if [[ $last_image != "$identity" || $last_outputs != "$outputs" ]]; then
            force=0
            if [[ $last_image != "$identity" ]]; then force=1; fi
            last_image=$identity last_outputs=$outputs attempt=0
            sent=()
        fi
        attempt=$((attempt + 1))
        if refresh_wallpaper "$outputs" "$image" "$attempt" "$force" 2>/dev/null; then
            force=0
        elif (( attempt % 16 == 0 )); then
            printf 'wallpaper: Hyprpaper has not confirmed %s on the source displays\n' "$image" >&2
        fi
    fi
    sleep 1
done
