#!/usr/bin/env bash
# Ohne Argument: Status für Waybar (JSON).
# cycle / cycle-back: direkt zum nächsten / vorherigen Energieprofil wechseln.

if [[ "${1:-}" == cycle || "${1:-}" == cycle-back ]]; then
    mapfile -t profiles < <(powerprofilesctl list | awk '/^[* ]*[a-z-]+:$/ {gsub(/[* :]/, ""); print}')
    # Reihenfolge: Energiesparen -> Ausgeglichen -> Leistung
    order=()
    for p in power-saver balanced performance; do
        for q in "${profiles[@]}"; do [[ "$p" == "$q" ]] && order+=("$p"); done
    done
    ((${#order[@]})) || exit 1
    current=$(powerprofilesctl get) || exit 1
    idx=0
    for i in "${!order[@]}"; do [[ "${order[$i]}" == "$current" ]] && idx=$i; done
    if [[ "$1" == cycle ]]; then
        next=${order[$(( (idx + 1) % ${#order[@]} ))]}
    else
        next=${order[$(( (idx - 1 + ${#order[@]}) % ${#order[@]} ))]}
    fi
    exec powerprofilesctl set "$next"
fi

profile=$(powerprofilesctl get 2>/dev/null) || exit 1
case "$profile" in
    performance) icon=''; name='Leistung' ;;
    balanced)    icon=''; name='Ausgeglichen' ;;
    power-saver) icon='󰾆'; name='Energiesparen' ;;
    *)           icon=''; name="$profile" ;;
esac
jq -cn --arg text "<span size='14pt' rise='-1400'>$icon</span>" --arg class "$profile" \
    --arg tooltip "Energieprofil: $name
Linksklick: nächstes Profil · Rechtsklick: vorheriges" \
    '{text: $text, class: $class, tooltip: $tooltip}'
