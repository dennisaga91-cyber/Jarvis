#!/usr/bin/env bash
set -euo pipefail
umask 077

ALIAS="jarvis-release"
SIGNING_DIR="$HOME/.jarvis-signing"
KEYSTORE="$SIGNING_DIR/jarvis-release.jks"
LOCK_DIR="$SIGNING_DIR/.create-release-key.lock"
TEMP_KEYSTORE=""

for command_name in keytool openssl; do
  if ! command -v "$command_name" >/dev/null 2>&1; then
    echo "Fehlendes Werkzeug: $command_name"
    echo "Führe dieses Skript in Debian aus, nachdem ein JDK und OpenSSL installiert wurden."
    echo "Beispiel für Debian: apt install default-jdk-headless openssl"
    exit 1
  fi
done

mkdir -p "$SIGNING_DIR"
chmod 700 "$SIGNING_DIR"

if ! mkdir "$LOCK_DIR" 2>/dev/null; then
  echo "Ein anderer Keystore-Vorgang läuft oder die Sperre ist noch vorhanden."
  echo "Prüfe $LOCK_DIR manuell; die Sperre wird nicht automatisch entfernt."
  exit 1
fi

cleanup() {
  if [[ -n "$TEMP_KEYSTORE" ]]; then
    rm -f -- "$TEMP_KEYSTORE"
  fi
  rmdir "$LOCK_DIR" 2>/dev/null || true
}
trap cleanup EXIT

if [[ -e "$KEYSTORE" || -L "$KEYSTORE" ]]; then
  echo "Ein Release-Keystore existiert bereits: $KEYSTORE"
  echo "Aus Sicherheitsgründen wird er nicht überschrieben."
  echo "Verwende denselben Schlüssel für alle folgenden Releases."
  exit 1
fi

TEMP_KEYSTORE="$(mktemp "$SIGNING_DIR/.jarvis-release.XXXXXX")"

echo "Erzeuge den dauerhaften JARVIS-Release-Schlüssel."
echo "WICHTIG: Bewahre den Keystore und beide Passwörter dauerhaft an sicheren"
echo "Orten auf. Ohne diesen Schlüssel sind spätere In-place-App-Updates nicht möglich."
echo "Die Passwortabfragen von keytool sind verdeckt."
echo

keytool -genkeypair \
  -keystore "$TEMP_KEYSTORE" \
  -storetype JKS \
  -alias "$ALIAS" \
  -keyalg RSA \
  -keysize 4096 \
  -validity 10000 \
  -dname "CN=JARVIS Android Release, OU=Private Software, O=Dennis Aga, C=DE"

chmod 600 "$TEMP_KEYSTORE"

FINGERPRINT="$(
  keytool -exportcert -rfc \
    -keystore "$TEMP_KEYSTORE" \
    -alias "$ALIAS" |
  openssl x509 -noout -fingerprint -sha256 |
  sed 's/.*=//' | tr -d ':' | tr '[:upper:]' '[:lower:]'
)"

ln -- "$TEMP_KEYSTORE" "$KEYSTORE"
rm -f -- "$TEMP_KEYSTORE"
TEMP_KEYSTORE=""

echo
echo "Release-Keystore erstellt."
echo "Datei: $KEYSTORE"
echo "Alias: $ALIAS"
echo "Zertifikat SHA-256: $FINGERPRINT"
echo
echo "WICHTIG: Erstelle jetzt eine verschlüsselte Offline-Sicherung dieser JKS-Datei."
echo "Lade die JKS-Datei selbst NICHT in das öffentliche GitHub-Repository hoch."
echo
echo "Transferiere Keystore und Passwörter ausschließlich in die geschützte"
echo "GitHub-Actions-Umgebung jarvis-stable-release. Gib Keystore-Inhalt und"
echo "Passwörter niemals in ein Terminal, Chat, Log oder Repository aus."
echo "Siehe docs/ANDROID_RELEASE_AND_UPDATER_DE.md für Transfer und Wiederherstellung."
