# Waybar-Popups

Die Waybar verwendet ihre bisherigen Module und ihr Rosé-Pine-Design.
Klicks öffnen das Control Center von Noctalia 5 als Layer-Shell-Popup oben
rechts, mit dem passenden Reiter. Escape oder ein Klick außerhalb schließt es.

`popup.sh` startet Noctalia bei Bedarf mit dem separaten Profil aus
`popup-profile/noctalia/config.toml`. Dieses Profil deaktiviert Noctalias
Leiste, Dock, Wallpaper, Benachrichtigungsdienst und Sperrbildschirm.
Hyprlock und das Rofi-Powermenü bleiben unabhängig davon.

Zustand und Startprotokoll liegen in `~/.local/state/waybar-popups/noctalia/`.
Falls bereits eine andere Noctalia-Instanz läuft, meldet das Skript den
Konflikt, statt deren Konfiguration zu überschreiben.

Nach Änderungen einmal im Desktop-Terminal ausführen:

```bash
pkill -SIGUSR2 -x waybar
```

Die erste Sicherung vor dieser Umstellung liegt unter:
`~/.local/state/waybar-backups/20261020_114204/waybar/`.
Zum Wiederherstellen diese Dateien zurück nach `~/dotFiles/waybar/` kopieren
und die Waybar neu laden. Die hinzugefügten Popup-Dateien werden von der
alten Konfiguration nicht verwendet.
