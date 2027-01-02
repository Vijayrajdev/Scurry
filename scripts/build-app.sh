#!/bin/bash
# Builds dist/Scurry.app. Add --zip to also pack it for a release.
set -euo pipefail
cd "$(dirname "$0")/.."
KEYS="$HOME/.scurry-keys"
swift build -c release --product Scurry
APP=dist/Scurry.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APP/Contents/Frameworks"
cp "$(swift build -c release --show-bin-path)/Scurry" "$APP/Contents/MacOS/"
cp -R "$(swift build -c release --show-bin-path)/Sparkle.framework" "$APP/Contents/Frameworks/"
# These two are only for apps that run in Apple's sandbox.
rm -rf "$APP/Contents/Frameworks/Sparkle.framework/XPCServices" "$APP/Contents/Frameworks/Sparkle.framework/Versions/B/XPCServices"
# Debug records name the folders on the computer that built it.
strip -S "$APP/Contents/MacOS/Scurry"
cp Resources/Info.plist "$APP/Contents/"
CONTACT="${SCURRY_CONTACT:-$(cat "$KEYS/contact.txt" 2>/dev/null || true)}"
# Contact address for the app's feedback button. Kept out of the source, in ~/.scurry-keys/contact.txt.
if [ -n "$CONTACT" ]; then plutil -insert ScurryAdminContact -string "$CONTACT" "$APP/Contents/Info.plist"; fi
cp Resources/AppIcon.icns Resources/Author.jpg Resources/PrivacyInfo.xcprivacy LICENSE NOTICE "$APP/Contents/Resources/"
cp -R Resources/Packs "$APP/Contents/Resources/"
for l in Resources/*.lproj; do if [ -d "$l" ]; then cp -R "$l" "$APP/Contents/Resources/"; fi; done

SIGN=(codesign --force --options runtime)
if [ -f "$KEYS/signing.keychain-db" ]; then
  security unlock-keychain -p "$(cat "$KEYS/signing.password")" "$KEYS/signing.keychain-db"
  ID=$(security find-identity -p codesigning "$KEYS/signing.keychain-db" | awk '/Scurry Local Signing/ {print $2; exit}')
  SIGN+=(--timestamp=none --keychain "$KEYS/signing.keychain-db" --sign "$ID")
else
  echo "No signing certificate found, so using a temporary signature. macOS will ask for Accessibility permission again after every build."
  SIGN+=(--sign -)
fi
# From the inside out, as Apple asks.
FRAMEWORK="$APP/Contents/Frameworks/Sparkle.framework"
"${SIGN[@]}" "$FRAMEWORK/Versions/B/Autoupdate"
"${SIGN[@]}" "$FRAMEWORK/Versions/B/Updater.app"
"${SIGN[@]}" "$FRAMEWORK"
"${SIGN[@]}" --entitlements Resources/Scurry.entitlements "$APP"
codesign --verify --deep --strict "$APP"
echo "Built $APP"
if [ "${1:-}" = "--zip" ]; then
  ditto -c -k --keepParent "$APP" dist/Scurry.zip
  SHA=$(shasum -a 256 dist/Scurry.zip | cut -d' ' -f1)
  # Homebrew installs exactly this file, so its recipe has to name it.
  sed -i '' -E "s/^  version \".*\"/  version \"$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)\"/; s/^  sha256 \".*\"/  sha256 \"$SHA\"/" Casks/scurry.rb
  if [ -f "$KEYS/updates.key" ]; then
    SIGNATURE=$(.build/artifacts/sparkle/Sparkle/bin/sign_update -p -f "$KEYS/updates.key" dist/Scurry.zip)
    VERSION=$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)
    # What the Update button reads. It goes live when it's copied to the gh-pages branch.
    cat > site/appcast.xml <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>Scurry</title>
    <item>
      <title>Scurry $VERSION</title>
      <pubDate>$(LC_ALL=C date -u "+%a, %d %b %Y %H:%M:%S +0000")</pubDate>
      <sparkle:version>$(plutil -extract CFBundleVersion raw Resources/Info.plist)</sparkle:version>
      <sparkle:shortVersionString>$VERSION</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>14.0</sparkle:minimumSystemVersion>
      <sparkle:hardwareRequirements>arm64</sparkle:hardwareRequirements>
      <sparkle:fullReleaseNotesLink>https://github.com/Vijayrajdev/Scurry/releases/tag/v$VERSION</sparkle:fullReleaseNotesLink>
      <enclosure url="https://github.com/Vijayrajdev/Scurry/releases/download/v$VERSION/Scurry.zip" length="$(stat -f %z dist/Scurry.zip)" type="application/octet-stream" sparkle:edSignature="$SIGNATURE"/>
    </item>
  </channel>
</rss>
XML
    .build/artifacts/sparkle/Sparkle/bin/sign_update -f "$KEYS/updates.key" site/appcast.xml
  fi
  echo "Packed dist/Scurry.zip, SHA-256 $SHA"
fi
