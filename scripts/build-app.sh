#!/bin/bash
# Builds dist/Scurry.app. Add --zip to also pack it for a release.
set -euo pipefail
cd "$(dirname "$0")/.."
KEYS="$HOME/.scurry-keys"
swift build -c release --product Scurry
APP=dist/Scurry.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$(swift build -c release --show-bin-path)/Scurry" "$APP/Contents/MacOS/"
# Debug records name the folders on the computer that built it.
strip -S "$APP/Contents/MacOS/Scurry"
cp Resources/Info.plist "$APP/Contents/"
CONTACT="${SCURRY_CONTACT:-$(cat "$KEYS/contact.txt" 2>/dev/null || true)}"
# Contact address for the app's feedback button. Kept out of the source, in ~/.scurry-keys/contact.txt.
if [ -n "$CONTACT" ]; then plutil -insert ScurryAdminContact -string "$CONTACT" "$APP/Contents/Info.plist"; fi
cp Resources/AppIcon.icns Resources/Author.jpg Resources/PrivacyInfo.xcprivacy LICENSE NOTICE "$APP/Contents/Resources/"

if [ -f "$KEYS/signing.keychain-db" ]; then
  security unlock-keychain -p "$(cat "$KEYS/signing.password")" "$KEYS/signing.keychain-db"
  ID=$(security find-identity -p codesigning "$KEYS/signing.keychain-db" | awk '/Scurry Local Signing/ {print $2; exit}')
  codesign --force --options runtime --timestamp=none --keychain "$KEYS/signing.keychain-db" --sign "$ID" "$APP"
else
  echo "No signing certificate found, so using a temporary signature. macOS will ask for Accessibility permission again after every build."
  codesign --force --options runtime --sign - "$APP"
fi
codesign --verify --strict "$APP"
echo "Built $APP"
if [ "${1:-}" = "--zip" ]; then
  ditto -c -k --keepParent "$APP" dist/Scurry.zip
  SHA=$(shasum -a 256 dist/Scurry.zip | cut -d' ' -f1)
  # Homebrew installs exactly this file, so its recipe has to name it.
  sed -i '' -E "s/^  version \".*\"/  version \"$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)\"/; s/^  sha256 \".*\"/  sha256 \"$SHA\"/" Casks/scurry.rb
  echo "Packed dist/Scurry.zip, SHA-256 $SHA"
fi
