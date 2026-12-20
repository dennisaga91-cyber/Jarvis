#!/data/data/com.termux/files/usr/bin/bash
# Bootstrap: downloads the Widget Hub branch then runs its Termux installer.
set -eo pipefail

case "$PREFIX" in
  */com.termux/files/usr) ;;
  *)
    echo "Bitte diesen Befehl in der normalen Termux-Shell ausführen, nicht in Debian/Ubuntu."
    exit 1
    ;;
esac

command -v curl >/dev/null 2>&1 || {
  echo "curl fehlt. In Termux zuerst ausführen: pkg install curl"
  exit 1
}
command -v tar >/dev/null 2>&1 || {
  echo "tar fehlt. In Termux zuerst ausführen: pkg install tar"
  exit 1
}

REPOSITORY="dennisaga91-cyber/Jarvis"
BRANCH="termux-widget-hub"
TEMP_BASE="$HOME"
if [[ -n "$TMPDIR" ]]; then TEMP_BASE="$TMPDIR"; fi
TEMP_DIR="$(mktemp -d "$TEMP_BASE/widget-hub.XXXXXX")"
trap 'rm -rf "$TEMP_DIR"' EXIT

echo "Lade JARVIS Termux Widget Hub aus GitHub..."
curl -fL --retry 2 -H 'Accept: application/vnd.github+json' \
  "https://api.github.com/repos/$REPOSITORY/tarball/$BRANCH" \
  -o "$TEMP_DIR/repository.tar.gz"
tar -xzf "$TEMP_DIR/repository.tar.gz" -C "$TEMP_DIR"

INSTALLER="$(find "$TEMP_DIR" -type f -path '*/termux-widget-hub/install.sh' -print -quit)"
[[ -n "$INSTALLER" ]] || {
  echo "Installer im heruntergeladenen Paket nicht gefunden."
  exit 1
}
bash "$INSTALLER"
