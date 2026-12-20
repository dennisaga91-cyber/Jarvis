#!/data/data/com.termux/files/usr/bin/bash
set -eo pipefail

ROOT="$(cd -- "$(dirname -- "$0")/.." && pwd)"
checked=0
for file in "$ROOT/install.sh" "$ROOT/install-from-github.sh" "$ROOT/lib/common.sh" "$ROOT"/shortcuts/*; do
  [[ -f "$file" ]] || continue
  bash -n "$file"
  checked=$((checked + 1))
done

echo "Bash-Syntaxprüfung erfolgreich: $checked Dateien."
