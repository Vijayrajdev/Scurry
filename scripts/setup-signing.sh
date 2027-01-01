#!/bin/bash
# Run once. Creates a free code-signing certificate, so macOS keeps Scurry's permission between builds.
# It goes in ~/.scurry-keys, outside the repository. Existing files are never replaced.
set -euo pipefail
cd "$(dirname "$0")/.."
umask 077
KEYS="$HOME/.scurry-keys"
mkdir -p "$KEYS"

if [ ! -f "$KEYS/signing.keychain-db" ]; then
  TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
  PASS=$(/usr/bin/openssl rand -hex 24)
  cat > "$TMP/cert.conf" <<CONF
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = Scurry Local Signing
[ext]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
CONF
  /usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -config "$TMP/cert.conf" -keyout "$TMP/key.pem" -out "$TMP/cert.pem" 2>/dev/null
  /usr/bin/openssl pkcs12 -export -inkey "$TMP/key.pem" -in "$TMP/cert.pem" -out "$TMP/id.p12" -passout "pass:$PASS"
  printf '%s' "$PASS" > "$KEYS/signing.password"
  security create-keychain -p "$PASS" "$KEYS/signing.keychain-db"
  security import "$TMP/id.p12" -k "$KEYS/signing.keychain-db" -P "$PASS" -T /usr/bin/codesign >/dev/null
  security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$PASS" "$KEYS/signing.keychain-db" >/dev/null
fi
echo "Signing is set up. Back up $KEYS somewhere safe and never share it."
