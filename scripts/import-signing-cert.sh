#!/usr/bin/env bash
# Import a PKCS#12 code-signing certificate into a temporary keychain.
# Used by both release.yml and the CI throwaway-certificate check.
set -euo pipefail

if [ -z "${MACOS_SIGNING_CERT_P12_BASE64:-}" ]; then
  echo "MACOS_SIGNING_CERT_P12_BASE64 is required" >&2
  exit 1
fi
if [ -z "${MACOS_SIGNING_CERT_PASSWORD:-}" ]; then
  echo "MACOS_SIGNING_CERT_PASSWORD is required" >&2
  exit 1
fi

STATE_DIR="${SIGNING_STATE_DIR:-${RUNNER_TEMP:-/tmp}/focus-block-signing}"
mkdir -p "$STATE_DIR"
chmod 700 "$STATE_DIR"

P12_PATH="$STATE_DIR/signing.p12"
KEYCHAIN_PATH="$STATE_DIR/focus-block-signing.keychain-db"
KEYCHAIN_PASSWORD="$(openssl rand -base64 32)"
IDENTITY_NAME="${SIGNING_IDENTITY_NAME:-Focus Block Self-Signed}"

cleanup_partial() {
  rm -f "$P12_PATH"
}
trap cleanup_partial EXIT

umask 077
printf '%s' "$MACOS_SIGNING_CERT_P12_BASE64" | base64 --decode > "$P12_PATH"
chmod 600 "$P12_PATH"
test -s "$P12_PATH"

security create-keychain -p "$KEYCHAIN_PASSWORD" "$KEYCHAIN_PATH"
security set-keychain-settings -lut 21600 "$KEYCHAIN_PATH"
security unlock-keychain -p "$KEYCHAIN_PASSWORD" "$KEYCHAIN_PATH"

# Keep existing keychains on the search list and add the temporary one.
EXISTING="$(security list-keychains -d user | sed 's/[ "]//g' | tr '\n' ' ')"
# shellcheck disable=SC2086
security list-keychains -d user -s "$KEYCHAIN_PATH" $EXISTING

security import "$P12_PATH" -k "$KEYCHAIN_PATH" -P "$MACOS_SIGNING_CERT_PASSWORD" -T /usr/bin/codesign -T /usr/bin/security
security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$KEYCHAIN_PASSWORD" "$KEYCHAIN_PATH" >/dev/null

# Self-signed certificates are not trusted, so do not pass -v.
IDENTITY_LINE="$(security find-identity -p codesigning "$KEYCHAIN_PATH" | grep -F "$IDENTITY_NAME" | head -n 1 || true)"
if [ -z "$IDENTITY_LINE" ]; then
  echo "Could not find codesigning identity named ${IDENTITY_NAME}" >&2
  security find-identity -p codesigning "$KEYCHAIN_PATH" >&2 || true
  exit 1
fi

cat > "$STATE_DIR/signing.env" <<EOF
KEYCHAIN_PATH="$KEYCHAIN_PATH"
KEYCHAIN_PASSWORD="$KEYCHAIN_PASSWORD"
SIGNING_IDENTITY="$IDENTITY_NAME"
P12_PATH="$P12_PATH"
EOF
chmod 600 "$STATE_DIR/signing.env"

# The decoded p12 is no longer needed after import.
rm -f "$P12_PATH"
trap - EXIT

echo "Imported signing identity ${IDENTITY_NAME} into temporary keychain"
