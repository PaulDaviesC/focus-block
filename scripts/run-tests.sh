#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

if ! command -v xcodegen >/dev/null 2>&1; then
  echo "xcodegen is required" >&2
  exit 1
fi

xcodegen generate

swift test

xcodebuild \
  -project FocusBlock.xcodeproj \
  -scheme "Focus Block" \
  -configuration Debug \
  -destination "platform=macOS" \
  -derivedDataPath "${DERIVED_DATA:-$ROOT/DerivedData}" \
  test
