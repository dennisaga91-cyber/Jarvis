#!/usr/bin/env bash
set -euo pipefail

ALIAS="jarvis-release"
SIGNING_DIR="$HOME/.jarvis-signing"
KEYSTORE="$SIGNING_DIR/jarvis-release.jks"

for command_name in keytool openssl base64; do
  if ! command -v "$command_name" >/dev/null 2>&1; then
    echo "Fehlendes Werkzeug: $command_name"
    echo "Führe dieses Skript in Debian aus, nachdem ein JDK und OpenSSL installiert wurden."
    echo "Beispiel für Debian: apt install default-jdk-headless openssl"
    exit 1
  fi
done

mkdir -p "$SIGNING_DIR"
chmod 700 "$SIGNING_DIR"

if [[ -e "$KEYSTORE" ]]; then
  echo "Ein Release-Keystore existiert bereits: $KEYSTORE"
  echo "Aus Sicherheitsgründen wird er nicht überschrieben."
  echo "Verwende denselben Schlüssel für alle folgenden Releases."
  exit 1
fi

echo "Erzeuge den dauerhaften JARVIS-Release-Schlüssel."
echo "WICHTIG: Bewahre den Keystore und beide Passwörter dauerhaft an sicheren"
echo "Orten auf. Ohne diesen Schlüssel sind spätere In-place-App-Updates nicht möglich."
echo "Die Passwortabfragen von keytool sind verdeckt."
echo

keytool -genkeypair -v \
  -keystore "$KEYSTORE" \
  -storetype JKS \
  -alias "$ALIAS" \
  -keyalg RSA \
  -keysize 4096 \
  -validity 10000 \
  -dname "CN=JARVIS Android Release, OU=Private Software, O=Dennis Aga, C=DE"

chmod 600 "$KEYSTORE"

FINGERPRINT="$(
  keytool -exportcert -rfc \
    -keystore "$KEYSTORE" \
    -alias "$ALIAS" |
  openssl x509 -noout -fingerprint -sha256 |
  sed 's/.*=//' | tr -d ':' | tr '[:upper:]' '[:lower:]'
)"

echo
echo "Release-Keystore erstellt."
echo "Datei: $KEYSTORE"
echo "Alias: $ALIAS"
echo "Zertifikat SHA-256: $FINGERPRINT"
echo
echo "WICHTIG: Erstelle jetzt eine verschlüsselte Offline-Sicherung dieser JKS-Datei."
echo "Lade die JKS-Datei selbst NICHT in das öffentliche GitHub-Repository hoch."
echo
echo "GitHub Repository -> Settings -> Secrets and variables -> Actions"
echo "Lege diese vier Repository-Secrets an:"
echo "  ANDROID_RELEASE_KEYSTORE_BASE64"
echo "  ANDROID_RELEASE_STORE_PASSWORD"
echo "  ANDROID_RELEASE_KEY_ALIAS             Wert: $ALIAS"
echo "  ANDROID_RELEASE_KEY_PASSWORD"
echo
echo "Base64-Wert für ANDROID_RELEASE_KEYSTORE_BASE64 (vollständig kopieren):"
base64 "$KEYSTORE" | tr -d '\n'
echo
echo
echo "Passwörter werden nicht ausgegeben. Trage exakt die beiden Passwörter ein,"
echo "die du eben in keytool vergeben hast."
