#!/bin/bash
# Owner only, run once. Creates the licence key and a free code-signing certificate
# in ~/.scurry-keys, outside the repository. Existing files are never replaced.
set -euo pipefail
cd "$(dirname "$0")/.."
umask 077
KEYS="$HOME/.scurry-keys"
mkdir -p "$KEYS"

[ -f "$KEYS/license.key" ] || swift run -q scurry-license keygen >/dev/null
[ -f "$KEYS/mailbox.key" ] || swift run -q scurry-license mailbox-keygen
MAILBOX=$(swift run -q scurry-license mailbox-key)
PUBLIC=$(swift run -q scurry-license public-key)
printf '/// Public half of the owner key. Safe to commit: it can check licences but not create them.\nlet ownerPublicKey = "%s"\n/// Requests are encrypted to this key, so only the owner can open them.\nlet ownerMailboxKey = "%s"\n' "$PUBLIC" "$MAILBOX" > Sources/Scurry/OwnerKey.swift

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
echo "Owner setup is complete. Back up $KEYS somewhere safe and never share it."
