# JARVIS Termux Widget Hub

Ein deutscher, modularer Start-Hub für Termux:Widget auf Android. Er bündelt Linux-Container, GitHub Copilot, JARVIS-Entwicklung, bestehende Blender-/Soulmonsters-Starter sowie persönliche Projekte.

## Geplante Startkacheln

- Widget Hub – nummeriertes Startmenü
- Debian
- Ubuntu
- GitHub Copilot CLI
- JARVIS Dev – Copilot mit eigener D-Bus-/GNOME-Keyring-Sitzung und gesperrten Shell- und Schreibwerkzeugen
- JARVIS App – öffnet die installierte Android-App
- Blender – ruft einen vorhandenen Benutzerstarter auf
- Soulmonsters Studio – ruft einen vorhandenen Benutzerstarter auf
- DSA Dashboard Hub – findet und öffnet die lokale HTML-App
- MediaForge
- BuchWerkstatt
- Hilfe
- Diagnose

## Installation auf dem Gerät

**Nicht innerhalb von Debian/Ubuntu ausführen.** Zuerst mit `exit` zurück zur normalen Termux-Shell. Nach Freigabe dieses Branches:

```bash
curl -fsSL "https://raw.githubusercontent.com/dennisaga91-cyber/Jarvis/termux-widget-hub/termux-widget-hub/install-from-github.sh" | bash
```

Der Bootstrap lädt den Branch über die GitHub-API herunter und startet den Termux-Installer. Er benötigt `curl` und `tar`, die in einer üblichen Termux-Installation vorhanden sind.

Die Copilot-Starter starten eine frische D-Bus-Sitzung und rufen den auf dem Gerät angelegten GNOME-Keyring-Entsperrer `~/.local/bin/unlock-keyring` auf. Das Schlüsselbund-Passwort wird pro neu gestarteter Copilot-Sitzung verdeckt abgefragt. Ist der Entsperrer nicht vorhanden, wird Copilot nicht mit einer Klartext-Fallback-Option gestartet.

## Bestehende Starter bleiben erhalten

Blender und Soulmonsters werden nicht neu erfunden oder ersetzt. Die entsprechenden Hub-Kacheln suchen nach Dateinamen mit `blender` bzw. `soulmon` in `~/.shortcuts` und `~/.shortcuts/tasks`. Bei mehreren Treffern oder abweichenden Namen kann in `~/.termux-widget-hub/config.sh` ein exakter Pfad gesetzt werden.

## Konfiguration

Die Installation erzeugt eine lokale Kopie von `config.example.sh`. Die Datei `~/.termux-widget-hub/config.sh` wird bei Updates nicht überschrieben. Dort können vorhandene Dateien, Android-Paket-IDs oder App-URLs hinterlegt werden.

MediaForge-Paket-IDs werden nicht geraten. Der Hub erkennt sie anhand des Paketnamens oder verwendet einen ausdrücklich eingetragenen Wert. Synapse ist noch in Entwicklung und deshalb nicht als Kachel enthalten.

## DSA Hub und lokale HTML-Projekte

Wenn keine Android-App-Paket-ID hinterlegt ist, sucht der DSA-Hub-Starter nach `DSA_Hub*.html` in typischen Speicherorten. Lokale HTML-Apps werden über einen kleinen Python-Webserver auf `127.0.0.1` geöffnet; sie werden nicht an einen Cloud-Dienst übertragen.

Bei fehlendem Android-Speicherzugriff einmalig:
```bash
termux-setup-storage
```

## Dateiaufbau

- `install-from-github.sh` – Bootstrap für die normale Termux-Shell
- `install.sh` – legt Hilfsdateien und echte Shortcut-Dateien an
- `lib/common.sh` – gemeinsame Start-, Such-, Browser- und Diagnosefunktionen
- `shortcuts/` – Vordergrund-Skripte für Termux:Widget
- `config.example.sh` – Konfigurationsvorlage
- `help/START_HERE_DE.txt` – ausführliche deutsche Hilfe

Termux:Widget verwendet `~/.shortcuts/` für Vordergrund-Skripte und `~/.shortcuts/tasks/` für Hintergrundaufgaben. Dieser Hub installiert seine interaktiven Starter bewusst in den Vordergrundbereich.
