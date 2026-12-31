#!/bin/bash
# Builds dist/Scurry.app. Add --zip to also make a file you can send to approved users.
# Use --test for "Scurry Test", a separate copy that starts out unapproved, like on a new person's Mac.
set -euo pipefail
cd "$(dirname "$0")/.."
KEYS="$HOME/.scurry-keys"
swift build -c release --product Scurry
APP=dist/Scurry.app
[ "${1:-}" = "--test" ] && APP="dist/Scurry Test.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$(swift build -c release --show-bin-path)/Scurry" "$APP/Contents/MacOS/"
cp Resources/Info.plist "$APP/Contents/"
CONTACT="${SCURRY_ADMIN_EMAIL:-$(cat "$KEYS/contact.txt" 2>/dev/null || true)}"
if [ "${1:-}" = "--test" ]; then
  plutil -replace CFBundleIdentifier -string com.vijayrajdev.scurry.test "$APP/Contents/Info.plist"
  plutil -replace CFBundleName -string "Scurry Test" "$APP/Contents/Info.plist"
  plutil -remove UTExportedTypeDeclarations "$APP/Contents/Info.plist"
  # Approval links belong to the real app. In the test copy, use Paste approval.
  plutil -remove CFBundleURLTypes "$APP/Contents/Info.plist"
fi
# Contact address for the app's email buttons. Kept out of the source: set it on the Admin page.
if [ -n "$CONTACT" ]; then plutil -insert ScurryAdminContact -string "$CONTACT" "$APP/Contents/Info.plist"; fi
cp Resources/AppIcon.icns Resources/Author.jpg Resources/PrivacyInfo.xcprivacy LICENSE "$APP/Contents/Resources/"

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
  echo "Packed dist/Scurry.zip"
fi
