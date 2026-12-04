#!/bin/zsh
# Checks a built "Aparta Voice.app": plist, signature, architecture, resources, and that
# LSMinimumSystemVersion matches the platform in Package.swift.
set -euo pipefail
cd "$(dirname "$0")/.."
APP="${1:-build/Aparta Voice.app}"
PLIST="$APP/Contents/Info.plist"
BIN="$APP/Contents/MacOS/Aparta Voice"

plutil -lint "$PLIST"
[[ "$(plutil -extract CFBundleIdentifier raw "$PLIST")" == "github.oliver-aparta.aparta-voice" ]] || { echo "Falsche Bundle-ID"; exit 1; }

MIN_APP="$(plutil -extract LSMinimumSystemVersion raw "$PLIST")"
MIN_PKG="$(sed -nE 's/.*\.macOS\("([0-9.]+)"\).*/\1/p' Package.swift)"
[[ "$MIN_APP" == "$MIN_PKG" ]] || { echo "LSMinimumSystemVersion $MIN_APP passt nicht zu Package.swift ($MIN_PKG)"; exit 1; }

[[ -x "$BIN" ]] || { echo "Programmdatei fehlt: $BIN"; exit 1; }
lipo -archs "$BIN" | grep -q arm64 || { echo "Kein arm64 in $BIN"; exit 1; }
# UNIVERSAL=1 (DMG build): Programm und Framework müssen auch x86_64 enthalten.
if [[ -n "${UNIVERSAL:-}" ]]; then
  for F in "$BIN" "$APP/Contents/Frameworks/CTranscribe.framework/CTranscribe"; do
    lipo -archs "$F" | grep -q x86_64 || { echo "Kein x86_64 in $F"; exit 1; }
  done
fi

for f in icon.icns aparta-logo.png trayTemplate.png trayTemplate@2x.png dm-sans-regular.ttf dm-sans-medium.ttf; do
  [[ -f "$APP/Contents/Resources/$f" ]] || { echo "Ressource fehlt: $f"; exit 1; }
done
# Every bundled third-party component ships its license text (see ThirdPartyNotices in Legal.swift).
for f in transcribe.cpp.txt ggml.txt miniz.txt silero-vad.txt dm-sans-ofl.txt THIRD_PARTY_NOTICES.md LICENSE NOTICE; do
  [[ -s "$APP/Contents/Resources/licenses/$f" ]] || { echo "Lizenztext fehlt: $f"; exit 1; }
done

codesign --verify --deep --strict --verbose=2 "$APP"
# Hardened Runtime on app and framework, and no entitlement that reopens injection (see resources/ApartaVoice.entitlements).
# (Output captured first: grep -q would end the pipe early and trip pipefail.)
for CODE in "$APP" "$APP/Contents/Frameworks/CTranscribe.framework"; do
  INFO="$(codesign -dv "$CODE" 2>&1)"
  [[ "$INFO" == *"flags="*"runtime"* ]] || { echo "Hardened Runtime fehlt: $CODE"; exit 1; }
done
ENTITLEMENTS="$(codesign -d --entitlements - --xml "$APP" 2>/dev/null)"
[[ "$ENTITLEMENTS" == *"com.apple.security.device.audio-input"* ]] || { echo "Mikrofon-Entitlement fehlt"; exit 1; }
for BAD in cs.allow-dyld-environment-variables cs.allow-unsigned-executable-memory cs.allow-jit cs.debugger get-task-allow; do
  [[ "$ENTITLEMENTS" != *"$BAD"* ]] || { echo "Unerwünschtes Entitlement: $BAD"; exit 1; }
done
echo "OK: $APP ($(plutil -extract CFBundleShortVersionString raw "$PLIST") / $(plutil -extract CFBundleVersion raw "$PLIST"), $(lipo -archs "$BIN"), min. macOS $MIN_APP)"
