#!/bin/bash
# Build dist/crewers.app and dist/crewers.dmg (unsigned unless CREWERS_SIGN_ID is set).
# The app has a Dock icon and its own chat window (WKWebView on 127.0.0.1), plus the menu bar item.
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$PWD"; OUT="$ROOT/dist"; APP="$OUT/Crewers.app"   # shown name; the dmg file stays crewers.dmg (download/update URLs)
VER="$(git describe --tags --always 2>/dev/null || echo dev)"
BUILD="$(git rev-list --count HEAD 2>/dev/null || echo 0)"   # a number that only goes up — the app compares it for updates
UPD="${CREWERS_UPDATE_URL:-}"                                  # optional https address with latest.json + crewers.dmg; empty = no update check
case "$UPD" in ""|https://*) ;; *) echo "CREWERS_UPDATE_URL must start with https://" >&2; exit 1;; esac
rm -rf "$APP" "$OUT/crewers.dmg" "$OUT/dmg"; mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/crewers"

swiftc -O -parse-as-library -module-name crewers -target arm64-apple-macos14 mac/CrewersApp.swift -o "$OUT/crewers-arm64"
swiftc -O -parse-as-library -module-name crewers -target x86_64-apple-macos14 mac/CrewersApp.swift -o "$OUT/crewers-x86_64"
lipo -create "$OUT/crewers-arm64" "$OUT/crewers-x86_64" -output "$APP/Contents/MacOS/crewers"; rm "$OUT"/crewers-arm64 "$OUT"/crewers-x86_64

# the app carries this repo (what install.sh needs), nothing else
for f in install.sh LICENSE SECURITY.md bin server ui team claude tests; do cp -R "$f" "$APP/Contents/Resources/crewers/"; done
find "$APP/Contents/Resources/crewers" -name '.DS_Store' -delete

# app icon from mac/AppIcon-1024.png (macOS icon grid); menu bar template images next to it
IS="$OUT/icon.iconset"; mkdir -p "$IS"
for s in 16 32 128 256 512; do
  sips -z $s $s mac/AppIcon-1024.png --out "$IS/icon_${s}x${s}.png" >/dev/null
  sips -z $((s*2)) $((s*2)) mac/AppIcon-1024.png --out "$IS/icon_${s}x${s}@2x.png" >/dev/null
done
cp mac/MenuBarIcon.png mac/MenuBarIcon@2x.png "$APP/Contents/Resources/"
iconutil -c icns "$IS" -o "$APP/Contents/Resources/crewers.icns"; rm -rf "$IS"

cat > "$APP/Contents/Info.plist" <<PL
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>Crewers</string>
  <key>CFBundleDisplayName</key><string>Crewers</string>
  <key>CFBundleIdentifier</key><string>io.crewers.app</string>
  <key>CFBundleExecutable</key><string>crewers</string>
  <key>CFBundleIconFile</key><string>crewers</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>${VER#v}</string>
  <key>CFBundleVersion</key><string>${BUILD}</string>${UPD:+
  <key>CrewersUpdateURL</key><string>${UPD%/}</string>}
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSFileQuarantineEnabled</key><true/>
  <key>NSAppTransportSecurity</key><dict><key>NSAllowsLocalNetworking</key><true/></dict>
  <key>NSHighResolutionCapable</key><true/>
</dict></plist>
PL

if [ -n "${CREWERS_SIGN_ID:-}" ]; then
  codesign --force --deep --options runtime --timestamp --sign "$CREWERS_SIGN_ID" "$APP"
else
  codesign --force --deep --sign - "$APP"   # ad-hoc: runs locally; Gatekeeper still warns on other Macs until notarized
fi

# dmg: the app + an Applications shortcut to drag onto. With dmgbuild (pip install dmgbuild) the window has a fixed
# layout and a "drag it over" background; without it, a plain window.
DMGB="${DMGBUILD:-$(command -v dmgbuild || true)}"
if [ -n "$DMGB" ]; then
  "$DMGB" -s mac/dmg-settings.py -D app="$APP" Crewers "$OUT/crewers.dmg" >/dev/null
else
  mkdir -p "$OUT/dmg"; cp -R "$APP" "$OUT/dmg/"; ln -s /Applications "$OUT/dmg/Applications"
  hdiutil create -quiet -volname Crewers -srcfolder "$OUT/dmg" -ov -format UDZO "$OUT/crewers.dmg"; rm -rf "$OUT/dmg"
fi

# notarize (Apple check) when a notarytool keychain profile is given: app inside dmg is already signed;
# sign the dmg too, submit, staple, then ask Gatekeeper.
if [ -n "${CREWERS_SIGN_ID:-}" ] && [ -n "${CREWERS_NOTARY_PROFILE:-}" ]; then
  codesign --force --timestamp --sign "$CREWERS_SIGN_ID" "$OUT/crewers.dmg"
  xcrun notarytool submit "$OUT/crewers.dmg" --keychain-profile "$CREWERS_NOTARY_PROFILE" --wait
  xcrun stapler staple "$OUT/crewers.dmg"
  spctl -a -t open --context context:primary-signature -vv "$OUT/crewers.dmg"
fi
# what the update address serves next to the dmg
python3 -c 'import hashlib,json,os,sys;d=open(sys.argv[1],"rb").read();json.dump({"build":int(sys.argv[2]),"version":sys.argv[3],"sha256":hashlib.sha256(d).hexdigest(),"size":len(d)},open(sys.argv[4],"w"))' "$OUT/crewers.dmg" "$BUILD" "${VER#v}" "$OUT/latest.json"
echo "built: $APP"; echo "built: $OUT/crewers.dmg ($(du -h "$OUT/crewers.dmg" | cut -f1))"
