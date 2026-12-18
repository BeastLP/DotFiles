#!/usr/bin/env bash
set -u

tab=${1:-home}
case "$tab" in
    home|network|bluetooth|audio|monitor|system|calendar|power|media|weather) ;;
    *) exit 1 ;;
esac
# Optional: where the popup opens (next to the clicked bar section).
pos=${2:-top_right}
case "$pos" in
    top_left|top_center|top_right) ;;
    *) pos=top_right ;;
esac

waybar_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
export NOCTALIA_CONFIG_HOME="$waybar_dir/popup-profile"
export NOCTALIA_STATE_HOME="${XDG_STATE_HOME:-$HOME/.local/state}/waybar-popups"
state_dir="$NOCTALIA_STATE_HOME/noctalia"
mkdir -p "$state_dir"
# The dedicated profile is already configured; do not open the setup wizard.
touch "$state_dir/.setup-complete"

exec 9>"$state_dir/start.lock"
flock 9

backend_running=false
if [[ -r "$state_dir/backend.pid" ]]; then
    read -r backend_pid < "$state_dir/backend.pid"
    if [[ "$backend_pid" =~ ^[0-9]+$ ]] && kill -0 "$backend_pid" 2>/dev/null; then
        # Guard against a stale PID file whose PID was reused by another app.
        if [[ $(readlink "/proc/$backend_pid/exe" 2>/dev/null) == /usr/bin/noctalia ]]; then
            backend_running=true
        fi
    fi
fi

if [[ "$backend_running" == false ]]; then
    if noctalia msg wifi-status >/dev/null 2>&1; then
        notify-send 'Waybar-Popups' 'Es läuft bereits eine andere Noctalia-Instanz. Bitte diese beenden, damit das separate Popup-Profil starten kann.'
        exit 1
    fi
    nohup noctalia >"$state_dir/backend.log" 2>&1 9>&- &
    backend_pid=$!
    printf '%s\n' "$backend_pid" > "$state_dir/backend.pid"
fi

# Startup may take a moment. Open only after IPC is available.
for ((attempt = 0; attempt < 50; attempt++)); do
    if noctalia msg wifi-status >/dev/null 2>&1; then
        if [[ $(noctalia msg config-get shell.panel.control_center_position 2>/dev/null) != "'$pos'" ]]; then
            noctalia msg panel-close >/dev/null 2>&1
            noctalia msg config-set shell.panel.control_center_position "\"$pos\"" >/dev/null 2>&1
        fi
        exec noctalia msg panel-toggle control-center "$tab" 9>&-
    fi
    kill -0 "$backend_pid" 2>/dev/null || break
    sleep 0.1
done

notify-send -u critical 'Waybar-Popups' "Noctalia konnte nicht starten. Protokoll: $state_dir/backend.log"
exit 1
