#!/usr/bin/env bash
set -euo pipefail

fail() {
  printf 'ABBRUCH: %s\n' "$1" >&2
  exit 1
}

printf 'JARVIS – GitHub Copilot CLI Vorabprüfung\n\n'

[[ -r /etc/os-release ]] || fail 'Keine Linux-Distribution erkannt. Bitte dieses Skript innerhalb von Debian/Ubuntu unter proot-distro starten.'
# shellcheck disable=SC1091
. /etc/os-release

case "${ID:-}" in
  debian|ubuntu) ;;
  *) fail "Erwartet wird Debian oder Ubuntu; erkannt wurde: ${PRETTY_NAME:-unbekannt}" ;;
esac

arch="$(uname -m)"
case "$arch" in
  aarch64|arm64) ;;
  *) fail "Erwartet wird ARM64/aarch64; erkannt wurde: $arch" ;;
esac

glibc_version="$(getconf GNU_LIBC_VERSION 2>/dev/null || true)"
[[ "$glibc_version" == glibc* ]] || fail 'Keine glibc-Laufzeit erkannt. Nicht in der nativen Termux/Bionic-Shell ausführen.'

command -v curl >/dev/null 2>&1 || fail 'curl fehlt. Installiere es in Debian/Ubuntu mit: apt update && apt install -y curl ca-certificates'
command -v bash >/dev/null 2>&1 || fail 'bash fehlt.'
command -v openssl >/dev/null 2>&1 || fail 'OpenSSL fehlt. Installiere es in Debian/Ubuntu mit: apt update && apt install -y openssl'

openssl_version="$(openssl version 2>/dev/null | awk '{print $2}' | head -n 1)"
case "$openssl_version" in
  3.*|1.1.1*) ;;
  *) fail "GitHub Copilot CLI benötigt OpenSSL 3 oder eine passende OpenSSL-1.1.1-Laufzeit; erkannt: ${openssl_version:-unbekannt}" ;;
esac

printf 'Distribution: %s\n' "${PRETTY_NAME:-$ID}"
printf 'Architektur:  %s\n' "$arch"
printf 'C-Laufzeit:   %s\n' "$glibc_version"
printf 'OpenSSL:      %s\n\n' "$openssl_version"

if command -v copilot >/dev/null 2>&1; then
  printf 'Copilot CLI ist bereits installiert: '
  copilot --version
  exit 0
fi

tmp_script="$(mktemp)"
trap 'rm -f "$tmp_script"' EXIT

printf 'Lade das offizielle GitHub-Installationsskript ...\n'
curl -fsSL https://gh.io/copilot-install -o "$tmp_script"

install_prefix="$HOME/.local"
mkdir -p "$install_prefix/bin"
printf 'Installiere Copilot CLI nach %s ...\n' "$install_prefix"
PREFIX="$install_prefix" bash "$tmp_script"

export PATH="$install_prefix/bin:$PATH"
if ! grep -Fq 'export PATH="$HOME/.local/bin:$PATH"' "$HOME/.bashrc" 2>/dev/null; then
  printf '\n# GitHub Copilot CLI\nexport PATH="$HOME/.local/bin:$PATH"\n' >> "$HOME/.bashrc"
fi

command -v copilot >/dev/null 2>&1 || fail 'Installation abgeschlossen, aber copilot wurde nicht im PATH gefunden. Prüfe ~/.local/bin.'
printf '\nInstallation erfolgreich: '
copilot --version
printf '\nNächster Schritt: copilot starten und innerhalb der CLI /login eingeben.\n'
printf 'Es wurde keine Anmeldung vorgenommen und kein kostenpflichtiges Zusatzbudget aktiviert.\n'
