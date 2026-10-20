#!/usr/bin/env bash

lock_before_sleep() {
	local locked attempt
	locked="$(hyprctl locked 2>/dev/null)" || return 1
	[[ "$locked" == "true" ]] && return 0
	[[ "$locked" == "false" ]] || return 1

	hyprlock --grace 0 --immediate-render &
	local locker_pid=$!
	for ((attempt = 0; attempt < 100; attempt++)); do
		locked="$(hyprctl locked 2>/dev/null)" || return 1
		[[ "$locked" == "true" ]] && return 0
		kill -0 "$locker_pid" 2>/dev/null || return 1
		sleep 0.1
	done
	return 1
}

sleep_locked() {
	if ! lock_before_sleep; then
		printf '%s\n' 'Ruhemodus abgebrochen: Bildschirmsperre nicht bestätigt.' >&2
		notify-send -u critical 'Ruhemodus abgebrochen' 'Die Bildschirmsperre konnte nicht bestätigt werden.'
		return 1
	fi
	systemctl "$1"
}


case "${1:-}" in
    suspend|hibernate) sleep_locked "$1" ;;
    *) exit 1 ;;
esac
