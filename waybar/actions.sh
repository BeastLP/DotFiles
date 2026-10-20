#!/usr/bin/env bash

case "${1:-}" in
    brightness)
        choice=$(printf '%s\n' 10 25 50 75 100 | rofi -dmenu -p 'Helligkeit (%)') || exit 0
        [[ "$choice" =~ ^[0-9]{1,3}$ ]] || exit 0
        value=$((10#$choice))
        ((value >= 1 && value <= 100)) || exit 0
        brightnessctl set "${value}%"
        ;;
    profiles)
        profiles=$(powerprofilesctl list | awk '/^[* ]*[a-z-]+:$/ {gsub(/[* :]/, ""); print}') || exit 1
        [[ -n "$profiles" ]] || exit 1
        choice=$(printf '%s\n' "$profiles" | rofi -dmenu -p 'Energieprofil' -no-custom) || exit 0
        while IFS= read -r profile; do
            if [[ "$choice" == "$profile" ]]; then
                powerprofilesctl set "$profile"
                exit $?
            fi
        done <<< "$profiles"
        ;;
    *)
        printf 'Usage: %s {brightness|profiles}\n' "$0" >&2
        exit 1
        ;;
esac
