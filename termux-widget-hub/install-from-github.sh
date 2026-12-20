#!/data/data/com.termux/files/usr/bin/bash
# Download a version-pinned Widget Hub release and verify it before installing.
set -Eeuo pipefail

case "${PREFIX:-}" in
  */com.termux/files/usr) ;;
  *)
    echo "Bitte diesen Befehl in der normalen Termux-Shell ausführen, nicht in Debian/Ubuntu." >&2
    exit 1
    ;;
esac

for command_name in curl tar python3 sha256sum; do
  if ! command -v "$command_name" >/dev/null 2>&1; then
    echo "Benötigtes Termux-Werkzeug fehlt: $command_name" >&2
    exit 1
  fi
done

repository="dennisaga91-cyber/Jarvis"
channel="${JARVIS_WIDGET_HUB_CHANNEL:-stable}"
case "$channel" in
  stable|preview)
    releases_url="https://api.github.com/repos/$repository/releases?per_page=100"
    ;;
  *)
    echo "Ungültiger Update-Kanal: $channel (erlaubt: stable, preview)." >&2
    exit 1
    ;;
esac

temp_base="${TMPDIR:-$HOME}"
temp_dir="$(mktemp -d "$temp_base/widget-hub.XXXXXX")"
trap 'rm -rf -- "$temp_dir"' EXIT

max_archive_bytes=33554432
curl --fail --silent --show-error --location --retry 2 \
  --max-filesize 2097152 \
  -H 'Accept: application/vnd.github+json' \
  -H 'User-Agent: JARVIS-Termux-Widget-Hub' \
  "$releases_url" -o "$temp_dir/releases.json"

tag="$(
  python3 - "$temp_dir/releases.json" "$channel" <<'PY'
import json
import re
import sys

with open(sys.argv[1], encoding="utf-8") as release_file:
    value = json.load(release_file)
channel = sys.argv[2]
releases = value if isinstance(value, list) else [value]
for release in releases:
    if release.get("draft"):
        continue
    tag = release.get("tag_name", "")
    match = re.fullmatch(
        r"termux-widget-hub-v[0-9]+\.[0-9]+\.[0-9]+(?:-([A-Za-z0-9.-]+))?",
        tag,
    )
    if match is None:
        continue
    has_preview_suffix = match.group(1) is not None
    is_prerelease = release.get("prerelease") is True
    if channel == "preview" and not (is_prerelease and has_preview_suffix):
        continue
    if channel == "stable" and (is_prerelease or has_preview_suffix):
        continue
    print(tag)
    break
else:
    raise SystemExit("Kein passendes versioniertes Widget-Hub-Release gefunden.")
PY
)"
version="${tag#termux-widget-hub-}"
if [[ ! "$tag" == termux-widget-hub-v* ]]; then
  echo "Das Release-Tag gehört nicht zum Termux Widget Hub." >&2
  exit 1
fi
archive="termux-widget-hub-$version.tar.gz"
manifest="termux-widget-hub-$version.sha256"
release_base="https://github.com/$repository/releases/download/$tag"

curl --fail --silent --show-error --location --retry 2 \
  --max-filesize 4096 "$release_base/$manifest" -o "$temp_dir/release-manifest"
curl --fail --silent --show-error --location --retry 2 \
  --max-filesize "$max_archive_bytes" \
  "$release_base/$archive" -o "$temp_dir/$archive"
archive_bytes="$(wc -c < "$temp_dir/$archive")"
if (( archive_bytes > max_archive_bytes )); then
  echo "Das Widget-Hub-Archiv überschreitet das Größenlimit." >&2
  exit 1
fi

python3 - "$temp_dir/release-manifest" "$tag" "$archive" "$temp_dir/$archive" <<'PY'
import hashlib
import re
import sys

manifest_path, expected_tag, expected_archive, archive_path = sys.argv[1:]
with open(manifest_path, encoding="utf-8") as manifest_file:
    fields = {}
    for line in manifest_file:
        key, separator, value = line.rstrip("\n").partition("=")
        if not separator or key in fields:
            raise SystemExit("Ungültiges oder doppeltes Release-Manifest-Feld.")
        fields[key] = value
if set(fields) != {"tag", "archive", "sha256"}:
    raise SystemExit("Unbekanntes Release-Manifest-Schema.")
if fields["tag"] != expected_tag or fields["archive"] != expected_archive:
    raise SystemExit("Release-Manifest stimmt nicht mit dem versionierten Asset überein.")
if not re.fullmatch(r"[a-f0-9]{64}", fields["sha256"]):
    raise SystemExit("Release-Manifest enthält keinen gültigen SHA-256-Wert.")
digest = hashlib.sha256()
with open(archive_path, "rb") as archive_file:
    for chunk in iter(lambda: archive_file.read(1024 * 1024), b""):
        digest.update(chunk)
if digest.hexdigest() != fields["sha256"]:
    raise SystemExit("SHA-256-Prüfung des Widget-Hub-Releases fehlgeschlagen.")
PY

python3 - "$temp_dir/$archive" <<'PY'
import sys
import tarfile

with tarfile.open(sys.argv[1], "r:gz") as archive_file:
    for member in archive_file.getmembers():
        if member.name.startswith("/") or ".." in member.name.split("/"):
            raise SystemExit("Das Release-Archiv enthält einen unsicheren Pfad.")
        if not (member.isfile() or member.isdir()):
            raise SystemExit("Das Release-Archiv enthält einen unerlaubten Dateityp.")
PY
mkdir "$temp_dir/extracted"
tar -xzf "$temp_dir/$archive" -C "$temp_dir/extracted" --no-same-owner
installer="$(find "$temp_dir/extracted" -type f \
  -path '*/termux-widget-hub/install.sh' -print -quit)"
if [[ -z "$installer" ]]; then
  echo "Installer im versionierten Release nicht gefunden." >&2
  exit 1
fi
JARVIS_WIDGET_HUB_RELEASE_TAG="$tag" bash "$installer"
