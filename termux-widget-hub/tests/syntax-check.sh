#!/data/data/com.termux/files/usr/bin/bash
set -eo pipefail

ROOT="$(cd -- "$(dirname -- "$0")/.." && pwd)"
checked=0
for file in "$ROOT/install.sh" "$ROOT/install-from-github.sh" \
  "$ROOT/lib/common.sh" "$ROOT"/shortcuts/* \
  "$ROOT/tests/install-check.sh" "$ROOT/../tool/package_termux_widget_hub_release.sh"; do
  [[ -f "$file" ]] || continue
  bash -n "$file"
  checked=$((checked + 1))
done

python3 -c 'import ast, pathlib, sys; ast.parse(pathlib.Path(sys.argv[1]).read_text())' \
  "$ROOT/lib/preview_server.py"
python3 "$ROOT/tests/preview-server-check.py"
echo "Bash-Syntaxprüfung erfolgreich: $checked Dateien."
bash "$ROOT/tests/install-check.sh"
