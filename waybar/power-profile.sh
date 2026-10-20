#!/usr/bin/env bash

profile=$(powerprofilesctl get 2>/dev/null) || exit 1
case "$profile" in
    performance) icon='' ;;
    balanced) icon='' ;;
    power-saver) icon='󰾆' ;;
    *) icon='' ;;
esac
jq -cn --arg text "$icon" --arg class "$profile" \
    --arg tooltip "Energieprofil: $profile
Klick: Energie-Popup" \
    '{text: $text, class: $class, tooltip: $tooltip}'
