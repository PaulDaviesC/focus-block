#!/usr/bin/env bash
set -euo pipefail

APP_PATH="${1:?usage: verify-designated-requirement.sh <Focus Block.app>}"
REQUIRE_CERT="${2:-}"

codesign --verify --deep --strict --verbose=2 "$APP_PATH"
DR="$(codesign -d -r- "$APP_PATH" 2>&1)"
echo "$DR"

if [ "$REQUIRE_CERT" = "--require-certificate" ]; then
  echo "$DR" | grep -q 'identifier "com.pauldaviesc.focusblock"'
  echo "$DR" | grep -q "certificate leaf"
  if echo "$DR" | grep -q "cdhash"; then
    echo "Designated requirement still contains cdhash; expected a certificate-based requirement." >&2
    exit 1
  fi
fi
