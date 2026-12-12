#!/usr/bin/env bash
set -euo pipefail

# Sends one of each notification shape the shell handles
image=$(find "$HOME/Pictures" -maxdepth 3 -type f \( -iname '*.png' -o -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.webp' \) -print -quit 2>/dev/null || true)
[[ -n "$image" ]] || image=/usr/share/pixmaps/archlinux-logo.png
[[ -f "$image" ]] || image=""

notify-send -t 15000 -a "Plain Test" "Plain" "A plain notification."
notify-send -t 15000 -a "Icon Test" -i dialog-information "Icon" "An app icon in the round thumbnail."

if [[ -n "$image" ]]; then
    notify-send -t 15000 -a "Image Test" "Image" "A notification image from $image." -h "string:image-path:$image"
fi

notify-send -t 15000 -a "Urgent Test" -u critical "Urgent" "Critical urgency."

# Kept in the background: it stays open until an action is picked
notify-send -t 30000 -a "Actions Test" "Actions" "Default, inline reply and a second action." \
    -A "default=Open" -A "inline-reply=Reply" -A "second=Second action" >/dev/null 2>&1 &

for i in 1 2 3; do
    notify-send -t 15000 -a "Stack Test" "Stacked message $i" "Body $i. All three share one card."
    sleep 0.25
done
