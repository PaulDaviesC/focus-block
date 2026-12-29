#!/usr/bin/env bash
set -euo pipefail

STATE_DIR="${SIGNING_STATE_DIR:-${RUNNER_TEMP:-/tmp}/focus-block-signing}"
if [ -f "$STATE_DIR/signing.env" ]; then
  # shellcheck disable=SC1091
  source "$STATE_DIR/signing.env"
  if [ -n "${KEYCHAIN_PATH:-}" ] && [ -f "$KEYCHAIN_PATH" ]; then
    security delete-keychain "$KEYCHAIN_PATH" || true
  fi
fi
rm -rf "$STATE_DIR"
