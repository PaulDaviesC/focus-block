#!/usr/bin/env bash
# Confirm a signed Focus Block.app can send Apple Events (hardened runtime off).
set -euo pipefail

APP_PATH="${1:?usage: verify-apple-events.sh <Focus Block.app>}"
BINARY="$APP_PATH/Contents/MacOS/Focus Block"
RESULT="$(mktemp "${TMPDIR:-/tmp}/focus-block-ae.XXXXXX")"

# Hardened runtime would require the Apple Events entitlement.
if codesign -dv "$APP_PATH" 2>&1 | grep -q "runtime"; then
  echo "Hardened runtime is enabled; Apple Events may be blocked without an entitlement." >&2
  exit 1
fi

"$BINARY" --verify-apple-events "$RESULT" --skip-welcome --disable-enforcement >/tmp/focus-block-ae.log 2>&1 &
PID=$!
for _ in $(seq 1 20); do
  if [ -s "$RESULT" ]; then
    break
  fi
  sleep 0.25
done
wait "$PID" || true

if [ ! -s "$RESULT" ]; then
  echo "Apple Events check produced no result" >&2
  cat /tmp/focus-block-ae.log >&2 || true
  exit 1
fi

python3 - "$RESULT" <<'PY'
import json, sys
payload = json.load(open(sys.argv[1]))
print(json.dumps(payload, indent=2))
if not payload.get("nsAppleScriptWorks"):
    sys.exit("NSAppleScript did not run inside the signed app")
if not payload.get("appleEventsSendable"):
    sys.exit("Signed app could not send Apple Events")
PY

rm -f "$RESULT"
echo "Apple Events check passed"
