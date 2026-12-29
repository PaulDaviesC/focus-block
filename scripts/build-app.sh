#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

SIGN_MODE="adhoc"
VERSION_NAME=""
BUILD_NUMBER=""
DERIVED_DATA="${DERIVED_DATA:-$ROOT/DerivedData}"
OUTPUT_DIR="${OUTPUT_DIR:-$ROOT/dist}"

while [ $# -gt 0 ]; do
  case "$1" in
    --sign)
      SIGN_MODE="$2"
      shift 2
      ;;
    --version)
      VERSION_NAME="$2"
      shift 2
      ;;
    --build)
      BUILD_NUMBER="$2"
      shift 2
      ;;
    *)
      echo "Unknown argument: $1" >&2
      exit 1
      ;;
  esac
done

if ! command -v xcodegen >/dev/null 2>&1; then
  echo "xcodegen is required" >&2
  exit 1
fi

xcodegen generate

mkdir -p "$OUTPUT_DIR"
rm -rf "$OUTPUT_DIR/Focus Block.app"

xcodebuild \
  -project FocusBlock.xcodeproj \
  -scheme "Focus Block" \
  -configuration Release \
  -destination "generic/platform=macOS" \
  -derivedDataPath "$DERIVED_DATA" \
  ARCHS="arm64 x86_64" \
  ONLY_ACTIVE_ARCH=NO \
  CODE_SIGNING_ALLOWED=NO \
  build

BUILT_APP="$DERIVED_DATA/Build/Products/Release/Focus Block.app"
if [ ! -d "$BUILT_APP" ]; then
  echo "Built app not found at $BUILT_APP" >&2
  exit 1
fi

cp -R "$BUILT_APP" "$OUTPUT_DIR/Focus Block.app"
APP="$OUTPUT_DIR/Focus Block.app"

if [ -n "$VERSION_NAME" ]; then
  /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION_NAME" "$APP/Contents/Info.plist"
fi
if [ -n "$BUILD_NUMBER" ]; then
  /usr/libexec/PlistBuddy -c "Set :CFBundleVersion $BUILD_NUMBER" "$APP/Contents/Info.plist"
fi

if [ "$SIGN_MODE" = "certificate" ]; then
  STATE_DIR="${SIGNING_STATE_DIR:-${RUNNER_TEMP:-/tmp}/focus-block-signing}"
  # shellcheck disable=SC1091
  source "$STATE_DIR/signing.env"
  "$ROOT/scripts/sign-app.sh" "$APP" "$SIGNING_IDENTITY" "$KEYCHAIN_PATH"
  "$ROOT/scripts/verify-designated-requirement.sh" "$APP" --require-certificate
else
  "$ROOT/scripts/sign-app.sh" "$APP" "-"
  "$ROOT/scripts/verify-designated-requirement.sh" "$APP"
fi

echo "Built $APP"
