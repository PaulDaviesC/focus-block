#!/usr/bin/env bash
# Generate a throwaway self-signed code-signing certificate matching the
# owner's release certificate shape: CN "Focus Block Self-Signed", 2048-bit RSA,
# codeSigning EKU, exported with openssl pkcs12 -export -legacy.
set -euo pipefail

OUT_DIR="${1:-${RUNNER_TEMP:-/tmp}/focus-block-throwaway-cert}"
PASSWORD="${2:-throwaway-password}"
mkdir -p "$OUT_DIR"
chmod 700 "$OUT_DIR"

OPENSSL_BIN="${OPENSSL_BIN:-openssl}"
KEY="$OUT_DIR/throwaway.key"
CERT="$OUT_DIR/throwaway.crt"
P12="$OUT_DIR/throwaway.p12"
CNF="$OUT_DIR/throwaway.cnf"

cat > "$CNF" <<'EOF'
[req]
distinguished_name = req_distinguished_name
x509_extensions = v3_req
prompt = no

[req_distinguished_name]
CN = Focus Block Self-Signed

[v3_req]
basicConstraints = CA:FALSE
keyUsage = digitalSignature
extendedKeyUsage = codeSigning
EOF

"$OPENSSL_BIN" req -x509 -newkey rsa:2048 -keyout "$KEY" -out "$CERT" -days 2 -nodes -config "$CNF"
"$OPENSSL_BIN" pkcs12 -export -legacy -inkey "$KEY" -in "$CERT" -out "$P12" -passout "pass:${PASSWORD}" -name "Focus Block Self-Signed"

echo "$P12"
