#!/usr/bin/env bash
set -u

# Switch from Waybar and its popup backend to the native Noctalia shell.
unset NOCTALIA_CONFIG_HOME NOCTALIA_STATE_HOME
state_dir="${XDG_STATE_HOME:-$HOME/.local/state}/noctalia"
mkdir -p "$state_dir"
touch "$state_dir/.setup-complete"
exec 9>"$state_dir/bar-start.lock"
flock 9

pkill -u "$UID" -x waybar 2>/dev/null || true
pkill -u "$UID" -x noctalia 2>/dev/null || true
for ((attempt = 0; attempt < 50; attempt++)); do
    pgrep -u "$UID" -x noctalia >/dev/null || break
    sleep 0.1
done
if pgrep -u "$UID" -x noctalia >/dev/null; then
    notify-send -u critical 'Noctalia' 'Die bisherige Instanz konnte nicht beendet werden.'
    exit 1
fi

setsid -f noctalia </dev/null >>"$state_dir/bar.log" 2>&1 9>&-
for ((attempt = 0; attempt < 50; attempt++)); do
    if noctalia msg wifi-status >/dev/null 2>&1; then
        printf '%s\n' 'Noctalia-Leiste gestartet.'
        exit 0
    fi
    sleep 0.1
done
notify-send -u critical 'Noctalia' "Start fehlgeschlagen. Protokoll: $state_dir/bar.log"
exit 1
