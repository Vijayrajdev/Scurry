#!/bin/bash
# Run once. Creates a free code-signing certificate, so macOS keeps Scurry's permission between builds,
# and the key that signs updates.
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
if [ ! -f "$KEYS/updates.key" ]; then
  # Signs updates, so Scurry installs only what was made here. The public half belongs in Resources/Info.plist, as SUPublicEDKey.
  PUBLIC=$(swift - "$KEYS/updates.key" <<'SWIFT'
import CryptoKit
import Foundation
let key = Curve25519.Signing.PrivateKey()
try! Data(key.rawRepresentation.base64EncodedString().utf8).write(to: URL(fileURLWithPath: CommandLine.arguments[1]), options: .withoutOverwriting)
print(key.publicKey.rawRepresentation.base64EncodedString())
SWIFT
)
  chmod 600 "$KEYS/updates.key"
  plutil -replace SUPublicEDKey -string "$PUBLIC" Resources/Info.plist
fi
echo "Signing is set up. Back up $KEYS somewhere safe and never share it."
