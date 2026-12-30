#!/usr/bin/env bash
set -euo pipefail

install_desktop_entry() (
    local data_dir source launcher destination
    local -a data_dirs
    IFS=: read -r -a data_dirs <<< "${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"
    for data_dir in "${data_dirs[@]}"; do
        source=$data_dir/applications/bitwarden.desktop
        [[ $data_dir == /* && -f $source ]] && break
    done
    if [[ ${data_dir:-} != /* || ! -f ${source:-} ]]; then
        printf 'Could not find the packaged bitwarden.desktop.\n' >&2
        return 1
    fi

    destination=${XDG_DATA_HOME:-$HOME/.local/share}/applications/bitwarden.desktop
    launcher=$(realpath -s -- "${BASH_SOURCE[0]}")
    launcher=$(printf '%s' "$launcher" | sed -e 's/[\\"$`]/\\&/g' -e 's/\\/\\\\/g')
    mkdir -p -- "${destination%/*}"
    temporary=$(mktemp -- "${destination%/*}/.bitwarden.XXXXXX")
    trap 'rm -f -- "$temporary"' EXIT
    BITWARDEN_EXEC="Exec=\"$launcher\" %U" awk '
        /^\[/ { main = ($0 == "[Desktop Entry]") }
        main && /^Exec=/ { print ENVIRON["BITWARDEN_EXEC"]; next }
        main && /^DBusActivatable=/ { print "DBusActivatable=false"; next }
        { print }
    ' "$source" > "$temporary"
    if ! ln -T -- "$temporary" "$destination" 2>/dev/null &&
       [[ ! -f $destination || $(<"$temporary") != "$(<"$destination")" ]]; then
        printf 'Could not install the launcher at %s. An existing entry was preserved.\n' "$destination" >&2
        return 1
    fi
    printf '%s\n' "$destination"
)

wait_for_system_theme() {
    local deadline=$((SECONDS + 3)) mode expected appearance
    while (( SECONDS < deadline )); do
        mode=$(timeout 0.4s darkman get 2>/dev/null) || mode=
        case $mode in
            dark) expected=1 ;;
            light) expected=2 ;;
            *) sleep 0.15; continue ;;
        esac
        appearance=$(timeout 0.4s gdbus call --session \
            --dest org.freedesktop.portal.Desktop \
            --object-path /org/freedesktop/portal/desktop \
            --method org.freedesktop.portal.Settings.ReadOne \
            org.freedesktop.appearance color-scheme 2>/dev/null) || appearance=
        [[ $appearance == "(<uint32 $expected>,)" ]] && return 0
        sleep 0.15
    done
}

bitwarden_running() {
    pgrep -u "$UID" -x bitwarden-app >/dev/null ||
        pgrep -u "$UID" -x bitwarden >/dev/null
}

if [[ ${1:-} == --install-desktop-entry ]]; then
    install_desktop_entry
    exit
fi

if ! bitwarden_running; then
    wait_for_system_theme
fi
if [[ ${1:-} == --autostart ]] && bitwarden_running; then
    exit 0
fi
exec bitwarden "$@"
