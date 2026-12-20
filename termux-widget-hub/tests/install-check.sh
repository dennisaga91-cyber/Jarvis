#!/data/data/com.termux/files/usr/bin/bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "$0")/.." && pwd)"
TEST_ROOT="$(mktemp -d)"
trap 'rm -rf -- "$TEST_ROOT"' EXIT

fail() {
  echo "FAIL: $*" >&2
  exit 1
}

prepare_source() {
  local destination="$1"
  mkdir -p "$destination"
  cp -R "$ROOT/install.sh" "$ROOT/lib" "$ROOT/help" \
    "$ROOT/shortcuts" "$ROOT/config.example.sh" "$ROOT/VERSION" "$destination/"
  (
    cd "$destination"
    find install.sh VERSION lib help shortcuts config.example.sh -type f \
      -print0 | sort -z | xargs -0 sha256sum > SHA256SUMS
  )
}

run_install() {
  local source="$1" home="$2" prefix="$3"
  HOME="$home" PREFIX="$prefix" \
    JARVIS_WIDGET_HUB_RELEASE_TAG=termux-widget-hub-v1.0.0 \
    bash "$source/install.sh"
}

SOURCE="$TEST_ROOT/source"
HOME_FIXTURE="$TEST_ROOT/home"
PREFIX_FIXTURE="$TEST_ROOT/com.termux/files/usr"
prepare_source "$SOURCE"
mkdir -p "$HOME_FIXTURE/.shortcuts"
mkdir -p "$HOME_FIXTURE/.termux-widget-hub"
printf 'intentionally damaged configuration; preserve unchanged\n' \
  > "$HOME_FIXTURE/.termux-widget-hub/config.sh"
printf '# user shortcut\n' > "$HOME_FIXTURE/.shortcuts/my-personal-shortcut"
printf '# user-owned conflicting shortcut\n' \
  > "$HOME_FIXTURE/.shortcuts/JARVIS HUB - Debian"
printf '# MANAGED_BY_JARVIS_TERMUX_WIDGET_HUB=1\nold hub content\n' \
  > "$HOME_FIXTURE/.shortcuts/JARVIS HUB - Widget Hub"
cp "$HOME_FIXTURE/.termux-widget-hub/config.sh" "$TEST_ROOT/config.before"
cp "$HOME_FIXTURE/.shortcuts/JARVIS HUB - Debian" "$TEST_ROOT/user-shortcut.before"

run_install "$SOURCE" "$HOME_FIXTURE" "$PREFIX_FIXTURE" > "$TEST_ROOT/install.log"
cmp -s "$TEST_ROOT/config.before" "$HOME_FIXTURE/.termux-widget-hub/config.sh" ||
  fail "existing configuration was overwritten"
grep -q '# user shortcut' "$HOME_FIXTURE/.shortcuts/my-personal-shortcut" ||
  fail "unmanaged user shortcut was changed"
cmp -s "$TEST_ROOT/user-shortcut.before" \
  "$HOME_FIXTURE/.shortcuts/JARVIS HUB - Debian" ||
  fail "user-owned shortcut with a managed filename was overwritten"
grep -q 'old hub content' \
  "$HOME_FIXTURE/.termux-widget-hub/backups/"*/files/.shortcuts/'JARVIS HUB - Widget Hub' ||
  fail "managed shortcut was not backed up"
cmp -s "$SOURCE/shortcuts/JARVIS HUB - Widget Hub" \
  "$HOME_FIXTURE/.shortcuts/JARVIS HUB - Widget Hub" ||
  fail "managed shortcut was not installed"

BAD_SOURCE="$TEST_ROOT/bad-source"
cp -R "$SOURCE" "$BAD_SOURCE"
printf '\n# tampered after release manifest\n' >> "$BAD_SOURCE/lib/common.sh"
if run_install "$BAD_SOURCE" "$HOME_FIXTURE" "$PREFIX_FIXTURE" \
  > "$TEST_ROOT/bad-manifest.log" 2>&1; then
  fail "tampered release manifest was accepted"
fi

ROLLBACK_SOURCE="$TEST_ROOT/rollback-source"
cp -R "$SOURCE" "$ROLLBACK_SOURCE"
printf '\n# changed release content\n' >> "$ROLLBACK_SOURCE/shortcuts/JARVIS HUB - Widget Hub"
(
  cd "$ROLLBACK_SOURCE"
  find install.sh VERSION lib help shortcuts config.example.sh -type f \
    -print0 | sort -z | xargs -0 sha256sum > SHA256SUMS
)
OLD_MANAGED="$TEST_ROOT/old-managed"
printf '# MANAGED_BY_JARVIS_TERMUX_WIDGET_HUB=1\nrollback marker\n' > "$OLD_MANAGED"
cp "$OLD_MANAGED" "$HOME_FIXTURE/.shortcuts/JARVIS HUB - Widget Hub"
FAIL_BIN="$TEST_ROOT/fail-bin"
mkdir "$FAIL_BIN"
cat > "$FAIL_BIN/mv" <<'SH'
#!/bin/sh
last=
for arg do last=$arg; done
if [ "$last" = "$HOME/.shortcuts/JARVIS HUB - Widget Hub" ] &&
   [ ! -e "$TEST_FAIL_MARKER" ]; then
  : > "$TEST_FAIL_MARKER"
  exit 91
fi
exec /bin/mv "$@"
SH
chmod +x "$FAIL_BIN/mv"
if HOME="$HOME_FIXTURE" PREFIX="$PREFIX_FIXTURE" \
  JARVIS_WIDGET_HUB_RELEASE_TAG=termux-widget-hub-v1.0.0 \
  PATH="$FAIL_BIN:$PATH" \
  TEST_FAIL_MARKER="$TEST_ROOT/fail-once" bash "$ROLLBACK_SOURCE/install.sh" \
  > "$TEST_ROOT/rollback.log" 2>&1; then
  fail "injected activation failure unexpectedly succeeded"
fi
cmp -s "$OLD_MANAGED" "$HOME_FIXTURE/.shortcuts/JARVIS HUB - Widget Hub" ||
  fail "failed update did not restore the previous managed shortcut"

INTERRUPT_BIN="$TEST_ROOT/interrupt-bin"
mkdir "$INTERRUPT_BIN"
cat > "$INTERRUPT_BIN/mv" <<'SH'
#!/bin/sh
last=
for arg do last=$arg; done
if [ "$last" = "$HOME/.shortcuts/JARVIS HUB - Widget Hub" ]; then
  kill -9 "$PPID"
fi
exec /bin/mv "$@"
SH
chmod +x "$INTERRUPT_BIN/mv"
if (
  HOME="$HOME_FIXTURE" PREFIX="$PREFIX_FIXTURE" \
    JARVIS_WIDGET_HUB_RELEASE_TAG=termux-widget-hub-v1.0.0 \
    PATH="$INTERRUPT_BIN:$PATH" \
    bash "$ROLLBACK_SOURCE/install.sh"
) > "$TEST_ROOT/interrupted.log" 2>&1; then
  fail "simulated process termination unexpectedly succeeded"
fi
[[ -d "$HOME_FIXTURE/.termux-widget-hub/transactions/active" ]] ||
  fail "interrupted activation did not leave a recovery journal"
run_install "$ROLLBACK_SOURCE" "$HOME_FIXTURE" "$PREFIX_FIXTURE" \
  > "$TEST_ROOT/recovery.log"
grep -q 'Unvollständige Hub-Aktualisierung zurückgerollt' "$TEST_ROOT/recovery.log" ||
  fail "next install did not recover the interrupted transaction"

echo "Widget Hub Installations- und Rollback-Prüfungen erfolgreich."
