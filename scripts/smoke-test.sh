#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DMG_PATH="${1:-$ROOT/dist/FocusBlock.dmg}"
EXPECT_CERT="${2:-}"

if [ ! -f "$DMG_PATH" ]; then
  echo "DMG not found: $DMG_PATH" >&2
  exit 1
fi

WORKDIR="$(mktemp -d "${TMPDIR:-/tmp}/focus-block-smoke.XXXXXX")"
MOUNT="$WORKDIR/mnt"
COPY_DIR="$WORKDIR/copy"
mkdir -p "$MOUNT" "$COPY_DIR"

cleanup() {
  if [ -n "${APP_PID:-}" ] && kill -0 "$APP_PID" 2>/dev/null; then
    kill "$APP_PID" 2>/dev/null || true
    wait "$APP_PID" 2>/dev/null || true
  fi
  hdiutil detach "$MOUNT" -quiet || true
  rm -rf "$WORKDIR"
}
trap cleanup EXIT

hdiutil attach "$DMG_PATH" -mountpoint "$MOUNT" -nobrowse -quiet

test -d "$MOUNT/Focus Block.app"
test -L "$MOUNT/Applications"
test "$(readlink "$MOUNT/Applications")" = "/Applications"

APP="$MOUNT/Focus Block.app"
INFO="$APP/Contents/Info.plist"
test "$(/usr/libexec/PlistBuddy -c 'Print :LSUIElement' "$INFO")" = "true"
test "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$INFO")" = "com.pauldaviesc.focusblock"
test -n "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$INFO")"
test -n "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$INFO")"

BINARY="$APP/Contents/MacOS/Focus Block"
ARCHS="$(lipo -archs "$BINARY")"
echo "$ARCHS" | grep -q "arm64"
echo "$ARCHS" | grep -q "x86_64"

if [ ! -d "$APP/Contents/Resources/KeyboardShortcuts_KeyboardShortcuts.bundle" ]; then
  echo "KeyboardShortcuts resource bundle missing from Contents/Resources" >&2
  ls -la "$APP/Contents/Resources" >&2 || true
  exit 1
fi

if [ "$EXPECT_CERT" = "--require-certificate" ]; then
  "$ROOT/scripts/verify-designated-requirement.sh" "$APP" --require-certificate
else
  codesign --verify --deep --strict --verbose=2 "$APP"
fi

cp -R "$APP" "$COPY_DIR/Focus Block.app"
hdiutil detach "$MOUNT" -quiet

COPIED="$COPY_DIR/Focus Block.app"
if strings "$COPIED/Contents/MacOS/Focus Block" | grep -q -- "--ui-testing-open-settings"; then
  echo "Release binary still contains the UI-testing Settings hook" >&2
  exit 1
fi
if strings "$COPIED/Contents/MacOS/Focus Block" | grep -q "FakeBrowserEngine"; then
  echo "Release binary still contains FakeBrowserEngine" >&2
  exit 1
fi

"$COPIED/Contents/MacOS/Focus Block" --smoke-test --skip-welcome >/tmp/focus-block-smoke.log 2>&1 &
APP_PID=$!
sleep 4
if ! kill -0 "$APP_PID" 2>/dev/null; then
  echo "Focus Block exited during launch smoke test" >&2
  cat /tmp/focus-block-smoke.log >&2 || true
  exit 1
fi
kill "$APP_PID"
wait "$APP_PID" 2>/dev/null || true
APP_PID=""

echo "Smoke test passed for $DMG_PATH"
