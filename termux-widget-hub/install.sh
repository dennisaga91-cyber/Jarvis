#!/data/data/com.termux/files/usr/bin/bash
# JARVIS Termux Widget Hub installer
set -eo pipefail

SOURCE_DIR="$(cd -- "$(dirname -- "$0")" && pwd)"
HOME_DIR="$HOME"
PREFIX_DIR="$PREFIX"

case "$PREFIX_DIR" in
  */com.termux/files/usr) ;;
  *)
    echo "FEHLER: Diesen Installer bitte in der normalen Termux-Shell ausführen, nicht in Debian/Ubuntu."
    exit 1
    ;;
esac

[[ -f "$SOURCE_DIR/lib/common.sh" ]] || {
  echo "FEHLER: Paket unvollständig; lib/common.sh fehlt."
  exit 1
}

HUB_DIR="$HOME_DIR/.termux-widget-hub"
SHORTCUT_DIR="$HOME_DIR/.shortcuts"
BACKUP_DIR="$HUB_DIR/backups/$(date +%Y%m%d-%H%M%S)"
mkdir -p "$HUB_DIR/lib" "$HUB_DIR/help" "$HUB_DIR/logs" "$HUB_DIR/run" "$SHORTCUT_DIR"
chmod 700 "$HUB_DIR" "$HUB_DIR/lib" "$HUB_DIR/help" "$HUB_DIR/logs" "$HUB_DIR/run" "$SHORTCUT_DIR"

install -m 600 "$SOURCE_DIR/lib/common.sh" "$HUB_DIR/lib/common.sh"
install -m 600 "$SOURCE_DIR/help/START_HERE_DE.txt" "$HUB_DIR/START_HERE_DE.txt"
install -m 600 "$SOURCE_DIR/config.example.sh" "$HUB_DIR/config.example.sh"

if [[ ! -f "$HUB_DIR/config.sh" ]]; then
  install -m 600 "$SOURCE_DIR/config.example.sh" "$HUB_DIR/config.sh"
  echo "[OK] Neue Konfiguration angelegt: $HUB_DIR/config.sh"
else
  echo "[INFO] Vorhandene Konfiguration bleibt unverändert: $HUB_DIR/config.sh"
fi

# Retire outdated shortcuts previously managed by this hub (for example
# a project tile that is no longer part of the current launcher set). Keep a
# backup and never touch user-created shortcuts without the management marker.
for target in "$SHORTCUT_DIR"/JARVIS\ HUB*; do
  [[ -f "$target" ]] || continue
  name="$(basename "$target")"
  if [[ ! -f "$SOURCE_DIR/shortcuts/$name" ]] &&
     grep -q '^# MANAGED_BY_JARVIS_TERMUX_WIDGET_HUB=1
  [[ -f "$source_file" ]] || continue
  name="$(basename "$source_file")"
  target="$SHORTCUT_DIR/$name"

  if [[ -e "$target" ]] &&
     ! grep -q '^# MANAGED_BY_JARVIS_TERMUX_WIDGET_HUB=1$' "$target" 2>/dev/null; then
    mkdir -p "$BACKUP_DIR"
    cp -p "$target" "$BACKUP_DIR/$name"
    echo "[SICHERUNG] Vorhandener Starter gesichert: $BACKUP_DIR/$name"
  fi

  install -m 700 "$source_file" "$target"
  installed=$((installed + 1))
done

chmod 700 "$SHORTCUT_DIR"
echo
echo "Installation abgeschlossen. Widget-Starter installiert: $installed"
echo "Hilfedatei: $HUB_DIR/START_HERE_DE.txt"
echo "Konfiguration: $HUB_DIR/config.sh"
echo "Deine vorhandene Konfiguration bleibt erhalten."
echo

if command -v cmd >/dev/null 2>&1 &&
   cmd package list packages 2>/dev/null | grep -q '^package:com.termux.widget$'; then
  echo "[OK] Termux:Widget ist installiert."
  am broadcast -n com.termux.widget/.TermuxWidgetProvider \
    -a com.termux.widget.ACTION_REFRESH_WIDGET --ei appWidgetId 0 \
    >/dev/null 2>&1 || true
  echo "[OK] Widget-Aktualisierung angefordert."
else
  echo "[HINWEIS] Termux:Widget wurde nicht erkannt. Das Add-on separat installieren."
fi

if [[ ! -d "$HOME_DIR/storage/shared" ]]; then
  echo "[HINWEIS] Gemeinsamer Speicher ist nicht verknüpft. Bei Bedarf: termux-setup-storage"
fi

echo
echo "Widget öffnen oder starten:"
echo "  $SHORTCUT_DIR/JARVIS HUB - Widget Hub"
 "$target" 2>/dev/null; then
    mkdir -p "$BACKUP_DIR"
    mv "$target" "$BACKUP_DIR/$name.retired"
    echo "[SICHERUNG] Ausgemusterte Hub-Kachel gesichert: $BACKUP_DIR/$name.retired"
  fi
done

installed=0
for source_file in "$SOURCE_DIR"/shortcuts/*; do
  [[ -f "$source_file" ]] || continue
  name="$(basename "$source_file")"
  target="$SHORTCUT_DIR/$name"

  if [[ -e "$target" ]] &&
     ! grep -q '^# MANAGED_BY_JARVIS_TERMUX_WIDGET_HUB=1$' "$target" 2>/dev/null; then
    mkdir -p "$BACKUP_DIR"
    cp -p "$target" "$BACKUP_DIR/$name"
    echo "[SICHERUNG] Vorhandener Starter gesichert: $BACKUP_DIR/$name"
  fi

  install -m 700 "$source_file" "$target"
  installed=$((installed + 1))
done

chmod 700 "$SHORTCUT_DIR"
echo
echo "Installation abgeschlossen. Widget-Starter installiert: $installed"
echo "Hilfedatei: $HUB_DIR/START_HERE_DE.txt"
echo "Konfiguration: $HUB_DIR/config.sh"
echo "Deine vorhandene Konfiguration bleibt erhalten."
echo

if command -v cmd >/dev/null 2>&1 &&
   cmd package list packages 2>/dev/null | grep -q '^package:com.termux.widget$'; then
  echo "[OK] Termux:Widget ist installiert."
  am broadcast -n com.termux.widget/.TermuxWidgetProvider \
    -a com.termux.widget.ACTION_REFRESH_WIDGET --ei appWidgetId 0 \
    >/dev/null 2>&1 || true
  echo "[OK] Widget-Aktualisierung angefordert."
else
  echo "[HINWEIS] Termux:Widget wurde nicht erkannt. Das Add-on separat installieren."
fi

if [[ ! -d "$HOME_DIR/storage/shared" ]]; then
  echo "[HINWEIS] Gemeinsamer Speicher ist nicht verknüpft. Bei Bedarf: termux-setup-storage"
fi

echo
echo "Widget öffnen oder starten:"
echo "  $SHORTCUT_DIR/JARVIS HUB - Widget Hub"
