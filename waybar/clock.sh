#!/usr/bin/env bash
# Uhr mit deutschem Kalender-Tooltip für Waybar (JSON-Ausgabe).
# Ersetzt das eingebaute clock-Modul, dessen Kalender die Sprache ignoriert.
export LC_ALL=de_DE.UTF-8

text="<span size='14pt' rise='-1400'>󰥔</span>  $(date +'%a %d.%m.  %H:%M')"

day=$(date +%-d)
mapfile -t lines < <(cal -m --color=never | sed '/^[[:space:]]*$/d')
header=${lines[0]}
weekdays=${lines[1]}
body=$(printf '%s\n' "${lines[@]:2}" |
    sed -E "s/(^| )(${day})( |\$)/\1<span background='#8cc8ff' foreground='#0b1622'><b>\2<\/b><\/span>\3/")

tooltip="<span color='#8cc8ff'><b>${header}</b></span>
<span color='#a9c7e6'><b>${weekdays}</b></span>
${body}"

jq -cn --arg text "$text" --arg tooltip "$tooltip" '{text: $text, tooltip: $tooltip}'
