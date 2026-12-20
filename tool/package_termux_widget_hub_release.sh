#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "$0")/.." && pwd)"
HUB_SOURCE="$ROOT/termux-widget-hub"
tag="${1:-}"
output_dir="${2:-}"

if [[ ! "$tag" =~ ^termux-widget-hub-v[0-9]+\.[0-9]+\.[0-9]+([.-][A-Za-z0-9.-]+)?$ ||
      -z "$output_dir" ]]; then
  echo "Usage: $0 termux-widget-hub-vX.Y.Z[-preview] OUTPUT_DIRECTORY" >&2
  exit 2
fi

version="${tag#termux-widget-hub-v}"
[[ "$(<"$HUB_SOURCE/VERSION")" == "$version" ]] || {
  echo "Release-Tag stimmt nicht mit termux-widget-hub/VERSION überein." >&2
  exit 1
}

mkdir -p "$output_dir"
stage="$(mktemp -d)"
trap 'rm -rf -- "$stage"' EXIT
mkdir -p "$stage/termux-widget-hub"
cp -R "$HUB_SOURCE/." "$stage/termux-widget-hub/"
rm -rf -- "$stage/termux-widget-hub/tests"

(
  cd "$stage/termux-widget-hub"
  find install.sh VERSION lib help shortcuts config.example.sh -type f \
    -print0 | sort -z | xargs -0 sha256sum > SHA256SUMS
)

archive="termux-widget-hub-v$version.tar.gz"
tar --sort=name --mtime='@0' --owner=0 --group=0 --numeric-owner \
  -czf "$output_dir/$archive" -C "$stage" termux-widget-hub
archive_hash="$(sha256sum "$output_dir/$archive" | cut -d ' ' -f 1)"
{
  printf 'tag=%s\n' "$tag"
  printf 'archive=%s\n' "$archive"
  printf 'sha256=%s\n' "$archive_hash"
} > "$output_dir/termux-widget-hub-v$version.sha256"
echo "Erstellt: $output_dir/$archive"
echo "Erstellt: $output_dir/termux-widget-hub-v$version.sha256"
