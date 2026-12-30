#!/usr/bin/env bash
set -euo pipefail
source "${BASH_SOURCE[0]%/*}/../desktop.sh"

mode=${1:-full}
capture_args=()

case $mode in
    region|window|full|ocr) ;;
    *) printf 'usage: screenshot.sh [full|region|window|ocr]\n' >&2; exit 64 ;;
esac

if [[ $mode == ocr ]]; then
    if ! command -v tesseract >/dev/null; then
        show_message "OCR needs an existing Tesseract installation."
        exit 1
    fi
    if command -v wl-copy >/dev/null; then
        clipboard=(wl-copy --type 'text/plain;charset=utf-8')
    elif [[ -n ${DISPLAY:-} ]] && command -v xclip >/dev/null; then
        clipboard=(xclip -selection clipboard -in)
    elif [[ -n ${DISPLAY:-} ]] && command -v xsel >/dev/null; then
        clipboard=(xsel --clipboard --input)
    else
        show_message "OCR needs an existing clipboard tool."
        exit 1
    fi

    available=$(tesseract --list-langs 2>/dev/null) || available=
    languages=()
    for candidate in eng tha; do
        if [[ $'\n'$available$'\n' == *$'\n'"$candidate"$'\n'* ]]; then
            languages+=("$candidate")
        fi
    done
    if (( ${#languages[@]} == 0 )); then
        while IFS= read -r candidate; do
            if [[ $candidate =~ ^[a-zA-Z][a-zA-Z0-9_/-]+$ && $candidate != osd ]]; then
                languages+=("$candidate")
                break
            fi
        done <<< "$available"
    fi
    if (( ${#languages[@]} == 0 )); then
        show_message "OCR needs an installed Tesseract language model."
        exit 1
    fi
    language=$(IFS=+; printf '%s' "${languages[*]}")
fi

case $mode in
    region|ocr)
        geometry=$(slurp) || exit 0
        [[ -n $geometry ]] || exit 0
        capture_args=(-g "$geometry")
        ;;
    window)
        if ! geometry=$("$hyprctl_cmd" -j activewindow | jq -er '
            select(.at | type == "array" and length == 2)
            | select(.size | type == "array" and length == 2 and min > 0)
            | "\(.at[0]),\(.at[1]) \(.size[0])x\(.size[1])"'); then
            show_message "No focused window to capture."
            exit 1
        fi
        capture_args=(-g "$geometry")
        ;;
esac

if [[ $mode == ocr ]]; then
    if ! text=$(grim "${capture_args[@]}" - | tesseract stdin stdout -l "$language" --psm 6); then
        show_message "Could not capture or recognize the selected text."
        exit 1
    fi
    text=${text//$'\f'/}
    if [[ $text != *[![:space:]]* ]]; then
        show_message "No readable text found."
        exit 0
    fi
    if ! printf '%s' "$text" | "${clipboard[@]}"; then
        show_message "Could not copy the recognized text."
        exit 1
    fi
    show_message "Copied text to the clipboard."
    exit 0
fi

capture=$(mktemp "$hypr_runtime/dotfiles-screenshot.XXXXXXXX") || exit 1
trap 'rm -f -- "$capture"' EXIT
if ! grim "${capture_args[@]}" "$capture" || [[ ! -s $capture ]]; then
    show_message "Could not capture the screenshot."
    exit 1
fi
mkdir -p -- "$HOME/Pictures/Screenshots"
satty_args=(--filename -)
if command -v wl-copy >/dev/null; then
    satty_args+=(--copy-command 'wl-copy --type image/png'
        --actions-on-enter save-to-clipboard,exit --actions-on-escape save-to-clipboard,exit)
fi
if ! satty "${satty_args[@]}" < "$capture"; then
    show_message "Satty could not open the screenshot."
    exit 1
fi
