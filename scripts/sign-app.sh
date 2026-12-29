#!/usr/bin/env bash
# Sign Focus Block.app inside-out. Identity "-" means ad-hoc.
set -euo pipefail

APP_PATH="${1:?usage: sign-app.sh <Focus Block.app>}"
IDENTITY="${2:--}"
KEYCHAIN="${3:-}"

if [ ! -d "$APP_PATH" ]; then
  echo "App bundle not found: $APP_PATH" >&2
  exit 1
fi

sign_item() {
  local item="$1"
  if [ "$IDENTITY" = "-" ]; then
    codesign --force --sign - --identifier com.pauldaviesc.focusblock "$item"
  else
    if [ -n "$KEYCHAIN" ]; then
      codesign --force --sign "$IDENTITY" --keychain "$KEYCHAIN" --identifier com.pauldaviesc.focusblock "$item"
    else
      codesign --force --sign "$IDENTITY" --identifier com.pauldaviesc.focusblock "$item"
    fi
  fi
}

# Nested code and bundles first.
while IFS= read -r -d '' nested; do
  if file "$nested" | grep -q "Mach-O"; then
    sign_item "$nested"
  elif [[ "$nested" == *.framework || "$nested" == *.bundle || "$nested" == *.xpc || "$nested" == *.appex || "$nested" == *.app ]]; then
    # Sign Mach-O files inside nested bundles, then the bundle itself if it contains code.
    while IFS= read -r -d '' inner; do
      if file "$inner" | grep -q "Mach-O"; then
        sign_item "$inner"
      fi
    done < <(find "$nested" -type f -print0)
    if find "$nested" -type f -exec file {} \; | grep -q "Mach-O"; then
      sign_item "$nested"
    fi
  fi
done < <(find "$APP_PATH/Contents" -mindepth 1 -maxdepth 3 \( -name "*.framework" -o -name "*.bundle" -o -name "*.dylib" -o -name "*.xpc" \) -print0 2>/dev/null)

# Sign the outer app without --deep and without --timestamp.
if [ "$IDENTITY" = "-" ]; then
  codesign --force --sign - --identifier com.pauldaviesc.focusblock "$APP_PATH"
else
  if [ -n "$KEYCHAIN" ]; then
    codesign --force --sign "$IDENTITY" --keychain "$KEYCHAIN" --identifier com.pauldaviesc.focusblock "$APP_PATH"
  else
    codesign --force --sign "$IDENTITY" --identifier com.pauldaviesc.focusblock "$APP_PATH"
  fi
fi

codesign --verify --deep --strict --verbose=2 "$APP_PATH"
