# Native Noctalia-Leiste

`config.toml` übernimmt die Anordnung und Rosé-Pine-Farben der vorherigen
Waybar. WLAN, Bluetooth, Audio, Helligkeit, Akku, Kalender und Systemwerte
verwenden Noctalias eingebaute Popups. Hyprlock und Super+X bleiben erhalten.
Die Aktion „Sperren und Standby“ wartet auf die bestätigte Hyprland-Sperre.

Die Dateien sind aus `~/.config/noctalia/` hierher verlinkt. Hyprland startet
`bash ~/.config/noctalia/start.sh` statt Waybar. Für die erste Umschaltung
denselben Befehl einmal im Desktop-Terminal ausführen.

Die Sicherung vor der Umstellung liegt unter
`~/.local/state/bar-backups/20261020_121237/` und enthält Waybar, Hyprland
sowie Noctalias vorherige Konfiguration und Zustand.
