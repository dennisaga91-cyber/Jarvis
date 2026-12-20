#!/data/data/com.termux/files/usr/bin/bash
# Verify, stage, back up, and transactionally activate the Widget Hub.
set -Eeuo pipefail

SOURCE_DIR="$(cd -- "$(dirname -- "$0")" && pwd)"
HOME_DIR="$HOME"
PREFIX_DIR="${PREFIX:-}"

case "$PREFIX_DIR" in
  */com.termux/files/usr) ;;
  *)
    echo "FEHLER: Diesen Installer bitte in der normalen Termux-Shell ausführen, nicht in Debian/Ubuntu." >&2
    exit 1
    ;;
esac

for command_name in sha256sum install; do
  command -v "$command_name" >/dev/null 2>&1 || {
    echo "FEHLER: Benötigtes Termux-Werkzeug fehlt: $command_name" >&2
    exit 1
  }
done

[[ -f "$SOURCE_DIR/lib/common.sh" && -f "$SOURCE_DIR/SHA256SUMS" ]] || {
  echo "FEHLER: Paket unvollständig; lib/common.sh oder SHA256SUMS fehlt." >&2
  exit 1
}

(
  cd "$SOURCE_DIR"
  sha256sum --check --strict SHA256SUMS
)

HUB_DIR="$HOME_DIR/.termux-widget-hub"
SHORTCUT_DIR="$HOME_DIR/.shortcuts"
TRANSACTION_DIR="$HUB_DIR/transactions/active"
if [[ -L "$HUB_DIR" || -L "$SHORTCUT_DIR" ]]; then
  echo "FEHLER: Hub- oder Shortcut-Verzeichnis ist ein Symlink; Installation abgebrochen." >&2
  exit 1
fi
mkdir -p "$HUB_DIR" "$SHORTCUT_DIR"
chmod 700 "$HUB_DIR" "$SHORTCUT_DIR"

restore_transaction() {
  local transaction="$1"
  local relative target saved
  [[ -d "$transaction" ]] || return 0
  [[ -f "$transaction/state" ]] || {
    rm -rf -- "$transaction"
    return 0
  }
  [[ "$(cat "$transaction/state")" == activating ]] || {
    rm -rf -- "$transaction"
    return 0
  }

  while IFS= read -r relative; do
    [[ -n "$relative" ]] || continue
    target="$HOME_DIR/$relative"
    saved="$transaction/files/$relative"
    if [[ -f "$saved" ]]; then
      mkdir -p "$(dirname -- "$target")"
      cp -p -- "$saved" "$target.rollback"
      mv -f -- "$target.rollback" "$target"
    else
      rm -f -- "$target"
    fi
  done < "$transaction/targets"
  rm -rf -- "$transaction"
  echo "[WIEDERHERSTELLUNG] Unvollständige Hub-Aktualisierung zurückgerollt."
}

restore_transaction "$TRANSACTION_DIR"

VERSION_FILE="$SOURCE_DIR/VERSION"
[[ -f "$VERSION_FILE" ]] || {
  echo "FEHLER: Release-Version fehlt." >&2
  exit 1
}
VERSION="$(<"$VERSION_FILE")"
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+([.-][A-Za-z0-9.-]+)?$ ]] || {
  echo "FEHLER: Ungültige Release-Version." >&2
  exit 1
}
if [[ -n "${JARVIS_WIDGET_HUB_RELEASE_TAG:-}" &&
      "$JARVIS_WIDGET_HUB_RELEASE_TAG" != "termux-widget-hub-v$VERSION" ]]; then
  echo "FEHLER: Archivversion stimmt nicht mit dem ausgewählten Release-Tag überein." >&2
  exit 1
fi

STAGE_DIR="$HUB_DIR/staging/$VERSION.$$"
BACKUP_DIR="$HUB_DIR/backups/$VERSION-$(date +%Y%m%d-%H%M%S)-$$"
mkdir -p "$STAGE_DIR/tree" "$BACKUP_DIR/files"
chmod 700 "$HUB_DIR/staging" "$HUB_DIR/backups" "$STAGE_DIR" "$BACKUP_DIR"

copy_release_file() {
  local relative="$1"
  [[ -f "$SOURCE_DIR/$relative" && ! -L "$SOURCE_DIR/$relative" ]] || {
    echo "FEHLER: Release-Datei fehlt oder ist ein Symlink: $relative" >&2
    return 1
  }
  mkdir -p "$(dirname -- "$STAGE_DIR/tree/$relative")"
  install -m 600 -- "$SOURCE_DIR/$relative" "$STAGE_DIR/tree/$relative"
}

managed_paths=(
  ".termux-widget-hub/lib/common.sh"
  ".termux-widget-hub/lib/preview_server.py"
  ".termux-widget-hub/START_HERE_DE.txt"
  ".termux-widget-hub/config.example.sh"
)
managed_shortcuts=()
for source_file in "$SOURCE_DIR"/shortcuts/*; do
  [[ -f "$source_file" ]] || continue
  name="$(basename -- "$source_file")"
  [[ "$name" != *$'\n'* && "$name" != */* ]] || {
    echo "FEHLER: Ungültiger Shortcut-Dateiname." >&2
    exit 1
  }
  target="$SHORTCUT_DIR/$name"
  if [[ -e "$target" ]] &&
     { [[ -L "$target" ]] ||
       ! grep -q '^# MANAGED_BY_JARVIS_TERMUX_WIDGET_HUB=1$' "$target"; }; then
    echo "[UNBERÜHRT] Benutzerdefinierter Starter bleibt erhalten: $name"
    continue
  fi
  managed_paths+=(".shortcuts/$name")
  managed_shortcuts+=("$name")
done
mkdir -p "$STAGE_DIR/tree/.shortcuts"
for name in "${managed_shortcuts[@]}"; do
  copy_release_file "shortcuts/$name"
  install -m 700 -- "$SOURCE_DIR/shortcuts/$name" \
    "$STAGE_DIR/tree/.shortcuts/$name"
done
copy_release_file "lib/common.sh"
copy_release_file "lib/preview_server.py"
copy_release_file "help/START_HERE_DE.txt"
copy_release_file "config.example.sh"

mkdir -p "$STAGE_DIR/tree/.termux-widget-hub/lib" \
  "$STAGE_DIR/tree/.termux-widget-hub"
mv "$STAGE_DIR/tree/lib/common.sh" \
  "$STAGE_DIR/tree/.termux-widget-hub/lib/common.sh"
mv "$STAGE_DIR/tree/lib/preview_server.py" \
  "$STAGE_DIR/tree/.termux-widget-hub/lib/preview_server.py"
mv "$STAGE_DIR/tree/help/START_HERE_DE.txt" \
  "$STAGE_DIR/tree/.termux-widget-hub/START_HERE_DE.txt"
mv "$STAGE_DIR/tree/config.example.sh" \
  "$STAGE_DIR/tree/.termux-widget-hub/config.example.sh"

mkdir -p "$TRANSACTION_DIR/files"
chmod 700 "$TRANSACTION_DIR" "$TRANSACTION_DIR/files"
: > "$TRANSACTION_DIR/targets"
for relative in "${managed_paths[@]}"; do
  [[ -n "$relative" ]] || continue
  printf '%s\n' "$relative" >> "$TRANSACTION_DIR/targets"
  target="$HOME_DIR/$relative"
  if [[ -L "$target" || ( -e "$target" && ! -f "$target" ) ]]; then
    echo "FEHLER: Verwaltetes Installationsziel ist keine reguläre Datei: $target" >&2
    rm -rf -- "$TRANSACTION_DIR" "$STAGE_DIR"
    exit 1
  fi
  if [[ -f "$target" ]]; then
    mkdir -p "$TRANSACTION_DIR/files/$(dirname -- "$relative")"
    cp -p -- "$target" "$TRANSACTION_DIR/files/$relative"
    mkdir -p "$BACKUP_DIR/files/$(dirname -- "$relative")"
    cp -p -- "$target" "$BACKUP_DIR/files/$relative"
  fi
done
printf 'prepared\n' > "$TRANSACTION_DIR/state"
printf 'activating\n' > "$TRANSACTION_DIR/state"

rollback_on_error() {
  local status=$?
  if (( status != 0 )); then
    restore_transaction "$TRANSACTION_DIR"
    echo "FEHLER: Installation fehlgeschlagen; vorherige Dateien wurden wiederhergestellt." >&2
  fi
  rm -rf -- "$STAGE_DIR"
  exit "$status"
}
trap rollback_on_error EXIT

while IFS= read -r relative; do
  [[ -n "$relative" ]] || continue
  staged="$STAGE_DIR/tree/$relative"
  target="$HOME_DIR/$relative"
  [[ -f "$staged" ]] || continue
  mkdir -p "$(dirname -- "$target")"
  mv -f -- "$staged" "$target"
done < "$TRANSACTION_DIR/targets"

if [[ ! -e "$HUB_DIR/config.sh" ]]; then
  install -m 600 -- "$SOURCE_DIR/config.example.sh" "$STAGE_DIR/config.sh"
  if ! ln -- "$STAGE_DIR/config.sh" "$HUB_DIR/config.sh"; then
    [[ -e "$HUB_DIR/config.sh" ]] || {
      echo "FEHLER: Neue Hub-Konfiguration konnte nicht atomar angelegt werden." >&2
      exit 1
    }
  fi
fi
printf 'committed\n' > "$TRANSACTION_DIR/state"
rm -rf -- "$TRANSACTION_DIR"
rm -rf -- "$STAGE_DIR"
trap - EXIT

echo "[OK] JARVIS Termux Widget Hub $VERSION installiert."
echo "[OK] Backup: $BACKUP_DIR"
echo "[OK] Vorhandene Konfiguration und nicht verwaltete Dateien bleiben erhalten."

if command -v cmd >/dev/null 2>&1 &&
   cmd package list packages 2>/dev/null | grep -q '^package:com.termux.widget$'; then
  am broadcast -n com.termux.widget/.TermuxWidgetProvider \
    -a com.termux.widget.ACTION_REFRESH_WIDGET --ei appWidgetId 0 \
    >/dev/null 2>&1 || true
fi
