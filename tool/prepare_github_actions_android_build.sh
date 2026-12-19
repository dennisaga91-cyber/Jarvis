#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ANDROID_DIR="$ROOT/android"
WRAPPER_DIR="$ANDROID_DIR/gradle/wrapper"

command -v flutter >/dev/null 2>&1 || {
  echo "ERROR: Flutter SDK is missing from PATH." >&2
  exit 10
}

FLUTTER_BIN="$(readlink -f "$(command -v flutter)")"
FLUTTER_SDK="${FLUTTER_ROOT:-$(cd "$(dirname "$FLUTTER_BIN")/.." && pwd)}"
ANDROID_SDK="${ANDROID_SDK_ROOT:-${ANDROID_HOME:-}}"

[[ -d "$FLUTTER_SDK/packages/flutter_tools/gradle" ]] || {
  echo "ERROR: Flutter SDK path is invalid: $FLUTTER_SDK" >&2
  exit 11
}
[[ -n "$ANDROID_SDK" && -d "$ANDROID_SDK" ]] || {
  echo "ERROR: Android SDK is missing. Set ANDROID_SDK_ROOT or ANDROID_HOME." >&2
  exit 12
}

mkdir -p "$WRAPPER_DIR"

# The source archive intentionally omits machine-local wrapper scripts/JAR.
# Generate a temporary Flutter host and copy only its wrapper launchers.
if [[ ! -f "$ANDROID_DIR/gradlew" || ! -f "$WRAPPER_DIR/gradle-wrapper.jar" ]]; then
  TMP_DIR="$(mktemp -d)"
  trap 'rm -rf "$TMP_DIR"' EXIT
  flutter create \
    --platforms=android \
    --project-name=jarvis_ci_wrapper_seed \
    --org=com.privateagent \
    "$TMP_DIR/wrapper_seed"
  cp "$TMP_DIR/wrapper_seed/android/gradlew" "$ANDROID_DIR/gradlew"
  cp "$TMP_DIR/wrapper_seed/android/gradlew.bat" "$ANDROID_DIR/gradlew.bat"
  cp "$TMP_DIR/wrapper_seed/android/gradle/wrapper/gradle-wrapper.jar" "$WRAPPER_DIR/gradle-wrapper.jar"
  if [[ ! -f "$WRAPPER_DIR/gradle-wrapper.properties" ]]; then
    cp "$TMP_DIR/wrapper_seed/android/gradle/wrapper/gradle-wrapper.properties" "$WRAPPER_DIR/gradle-wrapper.properties"
  fi
  chmod +x "$ANDROID_DIR/gradlew"
fi

# Pin the Gradle wrapper independently of the temporary Flutter template.
# Flutter 3.50 supports Gradle >=9.3.1; AGP 9.3.1 requires Gradle >=9.5.0.
cat > "$WRAPPER_DIR/gradle-wrapper.properties" <<'EOF'
distributionBase=GRADLE_USER_HOME
distributionPath=wrapper/dists
zipStoreBase=GRADLE_USER_HOME
zipStorePath=wrapper/dists
distributionUrl=https://services.gradle.org/distributions/gradle-9.5.0-all.zip
EOF

# settings.gradle.kts needs both SDK locations before project configuration.
{
  printf 'flutter.sdk=%s\n' "$FLUTTER_SDK"
  printf 'sdk.dir=%s\n' "$ANDROID_SDK"
} > "$ANDROID_DIR/local.properties"

test -x "$ANDROID_DIR/gradlew"
test -f "$WRAPPER_DIR/gradle-wrapper.jar"
test -f "$ANDROID_DIR/local.properties"

printf 'Flutter SDK: %s\n' "$FLUTTER_SDK"
printf 'Android SDK: %s\n' "$ANDROID_SDK"
printf 'Gradle distribution: '
grep '^distributionUrl=' "$WRAPPER_DIR/gradle-wrapper.properties"
