#!/bin/zsh
# Builds "Aparta Voice.app" into ./build (release, ad-hoc signed).
set -euo pipefail
cd "$(dirname "$0")/.."
# Same value as AppIdentity.bundleID in Sources/ApartaVoiceCore.
BUNDLE_ID="github.oliver-aparta.aparta-voice"
# UNIVERSAL=1 builds one binary for Apple silicon and Intel (arm64 + x86_64), used for the DMG.
ARCH_FLAGS=()
[[ -n "${UNIVERSAL:-}" ]] && ARCH_FLAGS=(--arch arm64 --arch x86_64)
swift build -c release "${ARCH_FLAGS[@]}"
BIN_DIR="$(swift build -c release "${ARCH_FLAGS[@]}" --show-bin-path)"
# APP_VERSION/BUILD_NUMBER are set by the release workflow; locally the defaults apply.
APP_VERSION="${APP_VERSION:-0.1.0}"
BUILD_NUMBER="${BUILD_NUMBER:-1}"
# One single app: build straight into /Applications (updated in place, no second copy).
# NO_INSTALL=1 builds into ./build instead.
if [[ -z "${NO_INSTALL:-}" && -d "/Applications/Aparta Voice.app" ]]; then
  APP="/Applications/Aparta Voice.app"
elif [[ -z "${NO_INSTALL:-}" && -w /Applications ]]; then
  APP="/Applications/Aparta Voice.app"
else
  APP="build/Aparta Voice.app"
fi
# Quit a running copy; the other two are old bundle IDs and can go once nobody runs them.
for id in "$BUNDLE_ID" github.oliver-aparta.apa-voice de.apa.voice; do
  osascript -e "tell application id \"$id\" to quit" >/dev/null 2>&1 || true
done
mkdir -p "$APP"
find "$APP" -mindepth 1 -delete
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/ApartaVoice" "$APP/Contents/MacOS/Aparta Voice"
# transcribe.cpp ships as a dynamic framework; the executable finds it in Contents/Frameworks.
mkdir -p "$APP/Contents/Frameworks"
ditto "$BIN_DIR/CTranscribe.framework" "$APP/Contents/Frameworks/CTranscribe.framework"
install_name_tool -add_rpath @executable_path/../Frameworks "$APP/Contents/MacOS/Aparta Voice"
cp resources/icon.icns resources/aparta-logo.png resources/trayTemplate.png resources/trayTemplate@2x.png resources/fonts/*.ttf "$APP/Contents/Resources/"
# MIT and OFL require the full license text with every copy (shown under Settings → Legal).
ditto resources/licenses "$APP/Contents/Resources/licenses"
cp THIRD_PARTY_NOTICES.md LICENSE NOTICE "$APP/Contents/Resources/licenses/"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>Aparta Voice</string>
  <key>CFBundleDisplayName</key><string>Aparta Voice</string>
  <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
  <key>CFBundleExecutable</key><string>Aparta Voice</string>
  <key>CFBundleIconFile</key><string>icon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$APP_VERSION</string>
  <key>CFBundleVersion</key><string>$BUILD_NUMBER</string>
  <key>LSMinimumSystemVersion</key><string>26.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.productivity</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSMicrophoneUsageDescription</key><string>Aparta Voice hört nur zu, solange du diktierst, und wandelt deine Stimme auf diesem Mac in Text um.</string>
  <key>NSSpeechRecognitionUsageDescription</key><string>Aparta Voice nutzt die Spracherkennung auf diesem Mac, um dein Diktat in Text umzuwandeln.</string>
</dict></plist>
PLIST
xattr -cr "$APP" 2>/dev/null || true
# A stable local identity keeps macOS permissions (Accessibility, Microphone) across rebuilds.
# CODESIGN_IDENTITY (e.g. "Developer ID Application: ...") signs for distribution with a secure
# timestamp, which notarization requires.
TIMESTAMP="--timestamp=none"
IDENTITY="Aparta Voice Dev"
# "APA Voice Dev" is the certificate from before the rename; it keeps working until a new one exists.
if [[ -z "${CODESIGN_IDENTITY:-}" ]] && ! security find-certificate -c "$IDENTITY" >/dev/null 2>&1 \
  && security find-certificate -c "APA Voice Dev" >/dev/null 2>&1; then
  IDENTITY="APA Voice Dev"
fi
if [[ -n "${CODESIGN_IDENTITY:-}" ]]; then
  IDENTITY="$CODESIGN_IDENTITY"
  TIMESTAMP="--timestamp"
elif ! security find-certificate -c "$IDENTITY" >/dev/null 2>&1; then
  echo "Hinweis: Zertifikat \"$IDENTITY\" fehlt, signiere ad hoc (Freigaben gehen bei jedem Neubau verloren)."
  IDENTITY="-"
fi
# Hardened Runtime: the app holds Accessibility and Microphone access, so no injected libraries
# (DYLD_INSERT_LIBRARIES), no debugger attach and only libraries signed like the app itself.
codesign --force --sign "$IDENTITY" --options runtime $TIMESTAMP "$APP/Contents/Frameworks/CTranscribe.framework"
codesign --force --sign "$IDENTITY" --options runtime --entitlements resources/ApartaVoice.entitlements \
  --identifier "$BUNDLE_ID" $TIMESTAMP "$APP"
echo "Built $APP"

# Remove stray copies so only one Aparta Voice shows up in Dock/Spotlight.
# Copies under the old name must go too: started again, they would save dictations in the old data folder.
for OTHER in "$HOME/Applications/Aparta Voice.app" "build/Aparta Voice.app" \
  {/Applications,"$HOME/Applications",build}/"APA Voice.app"; do
  [[ "$OTHER" -ef "$APP" ]] || rm -rf "$OTHER"
done
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$APP" >/dev/null 2>&1 || true
echo "Installiert: $APP"
