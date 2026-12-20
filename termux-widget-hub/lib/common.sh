#!/data/data/com.termux/files/usr/bin/bash
# MANAGED_BY_JARVIS_TERMUX_WIDGET_HUB=1
set -eo pipefail

WH_HOME="$HOME"
WH_ROOT="$WH_HOME/.termux-widget-hub"
WH_SHORTCUTS="$WH_HOME/.shortcuts"
WH_CONFIG="$WH_ROOT/config.sh"
WH_LOGS="$WH_ROOT/logs"
WH_RUN="$WH_ROOT/run"
WH_HELP="$WH_ROOT/START_HERE_DE.txt"

if [[ -f "$WH_CONFIG" ]]; then
  source "$WH_CONFIG"
fi

wh_msg() {
  printf '\n[Widget Hub] %s\n' "$*"
  if command -v termux-toast >/dev/null 2>&1; then
    termux-toast "$*" >/dev/null 2>&1 || true
  fi
}

wh_error() {
  printf '\n[Widget Hub – Fehler] %s\n' "$*" >&2
  if command -v termux-toast >/dev/null 2>&1; then
    termux-toast "$*" >/dev/null 2>&1 || true
  fi
}

wh_launch_distro() {
  local distro="$1"
  if ! command -v proot-distro >/dev/null 2>&1; then
    wh_error "proot-distro wurde in Termux nicht gefunden."
    return 1
  fi
  if ! proot-distro list 2>/dev/null | grep -qi "$distro"; then
    wh_error "$distro ist nicht als installierter Container aufgeführt."
    return 1
  fi
  wh_msg "Starte $distro. Die Eingabeaufforderung gehört jetzt zur Linux-Umgebung."
  exec proot-distro login "$distro"
}

wh_debian_command() {
  local command_text="$1"
  if ! command -v proot-distro >/dev/null 2>&1; then
    wh_error "proot-distro ist in Termux nicht verfügbar."
    return 1
  fi
  exec proot-distro login debian -- bash -lc "$command_text"
}

wh_launch_copilot() {
  wh_msg "Starte GitHub Copilot CLI mit eigener D-Bus- und Schlüsselbund-Sitzung."
  wh_debian_command '
    if [[ -f "$HOME/.profile" ]]; then source "$HOME/.profile"; fi
    if ! command -v copilot >/dev/null 2>&1; then
      echo "Copilot CLI ist in Debian nicht installiert."
      exec bash -l
    fi
    if ! command -v dbus-run-session >/dev/null 2>&1; then
      echo "dbus-run-session fehlt. Sichere Copilot-Anmeldung wird nicht gestartet."
      exit 1
    fi
    if [[ ! -x "$HOME/.local/bin/unlock-keyring" ]]; then
      echo "Der GNOME-Keyring-Entsperrer fehlt. Bitte nicht die Klartextspeicherung wählen."
      exit 1
    fi
    exec dbus-run-session -- bash -lc "source \"\$HOME/.profile\" 2>/dev/null || true; \"\$HOME/.local/bin/unlock-keyring\" || exit; cd \"\$HOME/Jarvis-Copilot-Setup\" 2>/dev/null || cd \"\$HOME\"; exec copilot"
  '
}

wh_launch_jarvis_dev() {
  wh_msg "Starte JARVIS-Entwicklung mit sicherem Schlüsselbund und gesperrten Shell-/Schreibwerkzeugen."
  wh_debian_command '
    if [[ -f "$HOME/.profile" ]]; then source "$HOME/.profile"; fi
    repo="/root/Jarvis-Copilot-Setup"
    if [[ ! -d "$repo/.git" ]]; then
      echo "JARVIS-Repository nicht gefunden: $repo"
      echo "Passe den Pfad bei Bedarf in der Hilfe an."
      exit 1
    fi
    if ! command -v copilot >/dev/null 2>&1; then
      echo "Copilot CLI ist in Debian nicht installiert."
      exit 1
    fi
    if ! command -v dbus-run-session >/dev/null 2>&1; then
      echo "dbus-run-session fehlt. Sichere Copilot-Anmeldung wird nicht gestartet."
      exit 1
    fi
    if [[ ! -x "$HOME/.local/bin/unlock-keyring" ]]; then
      echo "Der GNOME-Keyring-Entsperrer fehlt. Bitte nicht die Klartextspeicherung wählen."
      exit 1
    fi
    exec dbus-run-session -- bash -lc "source \"\$HOME/.profile\" 2>/dev/null || true; \"\$HOME/.local/bin/unlock-keyring\" || exit; cd \"\$HOME/Jarvis-Copilot-Setup\"; exec copilot --deny-tool=shell --deny-tool=write"
  '
}

wh_run_existing_script() {
  local configured="$1"
  local pattern="$2"
  local label="$3"
  local candidate matches count

  if [[ -n "$configured" ]]; then
    if [[ -f "$configured" ]]; then
      wh_msg "Starte vorhandenen $label-Starter: $configured"
      exec bash "$configured"
    fi
    wh_error "Konfigurierter Starter wurde nicht gefunden: $configured"
    return 1
  fi

  matches="$(find "$WH_SHORTCUTS" -maxdepth 1 -type f ! -name 'JARVIS HUB*' -iname "*$pattern*" -print 2>/dev/null || true)"
  matches="$matches"$'\n'"$(find "$WH_SHORTCUTS/tasks" -maxdepth 1 -type f ! -name 'JARVIS HUB*' -iname "*$pattern*" -print 2>/dev/null || true)"
  count="$(printf '%s\n' "$matches" | grep -c '[^[:space:]]' || true)"

  if [[ "$count" == "1" ]]; then
    candidate="$(printf '%s\n' "$matches" | grep '[^[:space:]]' | head -n 1)"
    wh_msg "Vorhandenen $label-Starter erkannt: $(basename "$candidate")"
    exec bash "$candidate"
  elif [[ "$count" -gt 1 ]]; then
    printf '\nMehrere vorhandene %s-Starter gefunden:\n%s\n' "$label" "$matches"
    wh_error "Bitte den gewünschten vollständigen Dateipfad in ~/.termux-widget-hub/config.sh eintragen."
    return 1
  fi

  wh_error "Kein vorhandener $label-Starter gefunden. Bestehende Starter bleiben unverändert. Pfad bei Bedarf in ~/.termux-widget-hub/config.sh eintragen."
  return 1
}

wh_package_list() {
  if command -v cmd >/dev/null 2>&1; then
    cmd package list packages 2>/dev/null | sed 's/^package://' | sort -u
  elif command -v pm >/dev/null 2>&1; then
    pm list packages 2>/dev/null | sed 's/^package://' | sort -u
  fi
}

wh_launch_package() {
  local package="$1"
  if [[ -z "$package" ]]; then return 1; fi
  if ! wh_package_list | grep -Fxq "$package"; then
    wh_error "Android-App-Paket nicht installiert: $package"
    return 1
  fi
  if ! command -v monkey >/dev/null 2>&1; then
    wh_error "Android-Befehl monkey fehlt im Termux-PATH."
    return 1
  fi
  wh_msg "Öffne Android-App: $package"
  monkey -p "$package" 1 >/dev/null 2>&1
}

wh_detect_package() {
  local pattern="$1"
  local matches count package
  matches="$(wh_package_list | grep -Ei "$pattern" || true)"
  count="$(printf '%s\n' "$matches" | grep -c '[^[:space:]]' || true)"
  if [[ "$count" == "1" ]]; then
    package="$(printf '%s\n' "$matches" | head -n 1)"
    wh_launch_package "$package"
    return $?
  elif [[ "$count" -gt 1 ]]; then
    printf '\nMehrere installierte Pakete passen zum Suchbegriff %s:\n%s\n' "$pattern" "$matches"
    wh_error "Bitte die gewünschte Paket-ID in ~/.termux-widget-hub/config.sh eintragen."
    return 2
  fi
  return 1
}

wh_launch_jarvis_app() {
  local stable="com.privateagent.private_agent"
  local preview="com.privateagent.private_agent.preview"
  if [[ -n "${JARVIS_PACKAGE:-}" ]]; then
    wh_launch_package "$JARVIS_PACKAGE"
    return $?
  fi

  # Prefer the stable package when both variants are installed. A stable
  # in-place update retains this package ID, so the same widget stays current.
  if wh_package_list | grep -Fxq "$stable"; then
    wh_launch_package "$stable"
    return $?
  fi
  if wh_package_list | grep -Fxq "$preview"; then
    wh_launch_package "$preview"
    return $?
  fi

  if wh_detect_package 'jarvis|private.?agent'; then
    return 0
  else
    local result=$?
    if [[ "$result" -eq 1 ]]; then
      wh_error "JARVIS ist noch nicht installiert. Installiere zuerst eine Preview- oder Stable-APK."
    fi
    return "$result"
  fi
}

wh_find_html() {
  local explicit="$1"
  local filename_pattern="$2"
  local root result
  if [[ -n "$explicit" && -f "$explicit" ]]; then
    printf '%s\n' "$explicit"
    return 0
  fi
  if [[ -n "$explicit" && -d "$explicit" ]]; then
    result="$(find "$explicit" -maxdepth 5 -type f -iname "$filename_pattern" -print -quit 2>/dev/null || true)"
    if [[ -n "$result" ]]; then printf '%s\n' "$result"; return 0; fi
  fi
  for root in \
    "$WH_HOME/storage/shared/Download" \
    "$WH_HOME/storage/shared/Documents" \
    "$WH_HOME/storage/shared/DSA" \
    "$WH_HOME/storage/shared/Projects" \
    "$WH_HOME/storage/shared/Termux" \
    "$WH_HOME/projects"; do
    [[ -d "$root" ]] || continue
    result="$(find "$root" -maxdepth 5 -type f -iname "$filename_pattern" -print -quit 2>/dev/null || true)"
    if [[ -n "$result" ]]; then printf '%s\n' "$result"; return 0; fi
  done
  return 1
}

wh_serve_html() {
  local html_file="$1"
  local port="$2"
  local key="$3"
  local pid_file log_file token_file token base encoded url
  [[ -f "$html_file" ]] || { wh_error "HTML-Datei nicht gefunden: $html_file"; return 1; }
  command -v python3 >/dev/null 2>&1 || {
    wh_error "Für lokale HTML-Vorschau fehlt Python. Einmalig in Termux: pkg install python"
    return 1
  }
  mkdir -p "$WH_LOGS" "$WH_RUN"
  pid_file="$WH_RUN/$key.pid"
  log_file="$WH_LOGS/$key.log"
  token_file="$WH_RUN/$key.token"
  if [[ -L "$pid_file" || -L "$log_file" || -L "$token_file" ]]; then
    wh_error "Vorschau-Steuerdatei ist ein Symlink; Serverstart abgebrochen."
    return 1
  fi
  base="$(basename "$html_file")"
  encoded="$(python3 -c 'import sys,urllib.parse; print(urllib.parse.quote(sys.argv[1]))' "$base")"
  if [[ -f "$token_file" ]] &&
     IFS= read -r token < "$token_file" &&
     [[ "$token" =~ ^[A-Za-z0-9_-]{32}$ ]]; then
    token="$(<"$token_file")"
  else
    token=""
  fi

  if [[ -z "$token" ]] ||
     ! curl -fsS --max-time 1 \
       "http://127.0.0.1:$port/$token/$encoded" >/dev/null 2>&1; then
    token="$(python3 -c 'import secrets; print(secrets.token_urlsafe(24))')"
    umask 077
    printf '%s\n' "$token" > "$token_file"
    chmod 600 "$token_file"
    nohup python3 "$WH_ROOT/lib/preview_server.py" \
      --port "$port" --token "$token" \
      --directory "$(dirname "$html_file")" >"$log_file" 2>&1 </dev/null &
    echo "$!" > "$pid_file"
    sleep 1
  fi
  url="http://127.0.0.1:$port/$token/$encoded"
  if ! curl -fsS --max-time 3 "$url" >/dev/null 2>&1; then
    wh_error "Lokale Vorschau auf Port $port konnte nicht gestartet werden. Protokoll: $log_file"
    return 1
  fi

  wh_msg "Öffne $base im Browser."
  if command -v termux-open-url >/dev/null 2>&1; then
    termux-open-url "$url"
  elif command -v am >/dev/null 2>&1; then
    am start -a android.intent.action.VIEW -d "$url" >/dev/null 2>&1
  else
    printf 'Bitte im Browser öffnen: %s\n' "$url"
  fi
}

wh_open_project() {
  local path="$1"
  local label="$2"
  local port="$3"
  local key="$4"
  if [[ -f "$path" && "$path" == *.html ]]; then
    wh_serve_html "$path" "$port" "$key"
    return $?
  fi
  if [[ -d "$path" ]]; then
    if [[ -f "$path/index.html" ]]; then
      wh_serve_html "$path/index.html" "$port" "$key"
      return $?
    fi
    wh_msg "$label-Projektordner: $path"
    cd "$path"
    exec bash -l
  fi
  if [[ -f "$path" ]] && command -v termux-open >/dev/null 2>&1; then
    termux-open "$path"
    return $?
  fi
  wh_error "Projektpfad existiert nicht oder kann nicht geöffnet werden: $path"
  return 1
}

wh_launch_project() {
  local label="$1"
  local package="$2"
  local package_pattern="$3"
  local path="$4"
  local filename_pattern="$5"
  local url="$6"
  local port="$7"
  local key="$8"
  local found result

  if [[ -n "$package" ]]; then
    wh_launch_package "$package"
    return $?
  fi
  if wh_detect_package "$package_pattern"; then return 0; else result=$?; fi
  if [[ "$result" == "2" ]]; then return 1; fi

  if [[ -n "$url" ]]; then
    wh_msg "Öffne $label im Browser."
    termux-open-url "$url"
    return $?
  fi

  found="$(wh_find_html "$path" "$filename_pattern" || true)"
  if [[ -n "$found" ]]; then
    wh_open_project "$found" "$label" "$port" "$key"
    return $?
  fi
  if [[ -n "$path" && -d "$path" ]]; then
    wh_open_project "$path" "$label" "$port" "$key"
    return $?
  fi
  wh_error "$label wurde nicht automatisch gefunden. Ergänze Paket-ID, Projektpfad oder URL in ~/.termux-widget-hub/config.sh."
  return 1
}

wh_show_help() {
  if command -v less >/dev/null 2>&1; then
    less "$WH_HELP"
  else
    cat "$WH_HELP"
    printf '\nEnter zum Schließen...'
    read -r _
  fi
}

wh_diagnose() {
  printf '\n========== TERMUX WIDGET HUB – DIAGNOSE ==========\n'
  printf 'Datum: '; date '+%d.%m.%Y %H:%M:%S %Z'
  printf 'Termux HOME: %s\n' "$WH_HOME"
  printf 'PREFIX: %s\n' "$PREFIX"
  printf '\n-- Komponenten --\n'
  for cmd in proot-distro curl python3 termux-open-url termux-toast monkey; do
    if command -v "$cmd" >/dev/null 2>&1; then
      printf '[OK] %-18s %s\n' "$cmd" "$(command -v "$cmd")"
    else
      printf '[--] %-18s nicht gefunden\n' "$cmd"
    fi
  done
  printf '\n-- Linux-Container --\n'
  proot-distro list 2>/dev/null || true
  printf '\n-- Termux:Widget --\n'
  if wh_package_list | grep -Fxq 'com.termux.widget'; then
    echo '[OK] com.termux.widget installiert'
  else
    echo '[--] Termux:Widget-Paket nicht gefunden'
  fi
  printf '\n-- Vorhandene Blender-/Soulmonsters-Starter --\n'
  find "$WH_SHORTCUTS" -maxdepth 2 -type f ! -name 'JARVIS HUB*' \
    \( -iname '*blender*' -o -iname '*soul*mon*' \) -print 2>/dev/null || true
  printf '\n-- App-Pakete --\n'
  wh_package_list | grep -Ei 'media.?forge|buch.?werkstatt|blender|jarvis|private.?agent' || echo 'Keine passenden Paketnamen automatisch gefunden.'
  printf '\n-- Gemeinsamer Speicher --\n'
  [[ -d "$WH_HOME/storage/shared" ]] && echo '[OK] erreichbar' || echo '[--] nicht verknüpft; bei Bedarf: termux-setup-storage'
  printf '\nDiagnose beendet. Es wurden keine Dateien geändert.\n'
}

wh_menu() {
  local choice
  while true; do
    printf '\n'
    printf '╔══════════════════════════════════════════════╗\n'
    printf '║             JARVIS TERMUX WIDGET HUB         ║\n'
    printf '╚══════════════════════════════════════════════╝\n'
    printf ' 1) Debian starten\n'
    printf ' 2) Ubuntu starten\n'
    printf ' 3) GitHub Copilot CLI starten\n'
    printf ' 4) JARVIS-Entwicklung (read-only Copilot)\n'
    printf ' 5) JARVIS Android-App öffnen\n'
    printf ' 6) Blender (vorhandenen Starter verwenden)\n'
    printf ' 7) Soulmonsters Studio (vorhandenen Starter verwenden)\n'
    printf ' 8) DSA Dashboard Hub öffnen\n'
    printf ' 9) MediaForge öffnen\n'
    printf '10) BuchWerkstatt öffnen\n'
    printf '11) Hilfe öffnen\n'
    printf '12) Diagnose anzeigen\n'
    printf ' 0) Menü schließen\n\n'
    printf 'Auswahl: '
    read -r choice || return 0
    case "$choice" in
      1) bash "$WH_SHORTCUTS/JARVIS HUB - Debian" ;;
      2) bash "$WH_SHORTCUTS/JARVIS HUB - Ubuntu" ;;
      3) bash "$WH_SHORTCUTS/JARVIS HUB - Copilot" ;;
      4) bash "$WH_SHORTCUTS/JARVIS HUB - JARVIS Dev" ;;
      5) bash "$WH_SHORTCUTS/JARVIS HUB - JARVIS App" ;;
      6) bash "$WH_SHORTCUTS/JARVIS HUB - Blender" ;;
      7) bash "$WH_SHORTCUTS/JARVIS HUB - Soulmonsters" ;;
      8) bash "$WH_SHORTCUTS/JARVIS HUB - DSA Hub" ;;
      9) bash "$WH_SHORTCUTS/JARVIS HUB - MediaForge" ;;
      10) bash "$WH_SHORTCUTS/JARVIS HUB - BuchWerkstatt" ;;
      11) wh_show_help ;;
      12) wh_diagnose ;;
      0) return 0 ;;
      *) wh_error "Ungültige Auswahl." ;;
    esac
  done
}
