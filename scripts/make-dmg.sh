#!/bin/zsh
# Packs "build/Aparta Voice.app" into build/Aparta-Voice.dmg (app + shortcut to /Applications) and
# writes build/Aparta-Voice.dmg.sha256. The file name stays the same for every release, so
# https://github.com/Oliver-Aparta/aparta-voice/releases/latest/download/Aparta-Voice.dmg always works.
# CODESIGN_IDENTITY (optional) signs the DMG itself; notarizing is done by the release workflow.
set -euo pipefail
cd "$(dirname "$0")/.."
APP="${1:-build/Aparta Voice.app}"
DMG="build/Aparta-Voice.dmg"
[[ -d "$APP" ]] || { echo "App fehlt: $APP (zuerst scripts/build-app.sh)"; exit 1; }

STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
ditto "$APP" "$STAGE/Aparta Voice.app"
ln -s /Applications "$STAGE/Programme"
rm -f "$DMG"
hdiutil create -volname "Aparta Voice" -srcfolder "$STAGE" -fs HFS+ -format UDZO -imagekey zlib-level=9 -ov "$DMG"
[[ -z "${CODESIGN_IDENTITY:-}" ]] || codesign --force --sign "$CODESIGN_IDENTITY" --timestamp "$DMG"
hdiutil verify "$DMG"
# Checksum file lists only the file name, so "shasum -c Aparta-Voice.dmg.sha256" works in the download folder.
(cd build && shasum -a 256 Aparta-Voice.dmg > Aparta-Voice.dmg.sha256 && cat Aparta-Voice.dmg.sha256)
echo "Fertig: $DMG"
