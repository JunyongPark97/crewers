#!/bin/bash
# NOT PUBLISHED YET — only after the dmg is Developer ID signed + notarized (뚜까 11-28). Until then the README keeps git clone / install.sh.
# One line (pinned):  curl -fsSL https://raw.githubusercontent.com/JunyongPark97/crewers/<TAG>/mac/get.sh | bash
# Downloads crewers.dmg from that exact release, checks its sha256, copies crewers.app to /Applications and opens it.
set -euo pipefail
TAG=""      # filled at release time, e.g. v1.1.0
SHA256=""   # sha256 of that release's crewers.dmg, filled at release time
[ -n "$TAG" ] && [ -n "$SHA256" ] || { echo "crewers: this installer has no pinned release yet — use git clone + ./install.sh"; exit 1; }
URL="https://github.com/JunyongPark97/crewers/releases/download/$TAG/crewers.dmg"
T="$(mktemp -d)"; trap 'hdiutil detach -quiet "$T/mnt" 2>/dev/null || true; rm -rf "$T"' EXIT
echo "crewers: downloading $URL"
curl -fL --progress-bar "$URL" -o "$T/crewers.dmg"
GOT="$(shasum -a 256 "$T/crewers.dmg" | cut -d' ' -f1)"
[ "$GOT" = "$SHA256" ] || { echo "crewers: checksum mismatch ($GOT) — not installing"; exit 1; }
hdiutil attach -quiet -nobrowse -readonly -mountpoint "$T/mnt" "$T/crewers.dmg"
DEST="/Applications"; [ -w "$DEST" ] || DEST="$HOME/Applications"; mkdir -p "$DEST"
if [ -d "$DEST/crewers.app" ]; then osascript -e 'quit app "crewers"' 2>/dev/null || true; rm -rf "$DEST/crewers.app"; fi
cp -R "$T/mnt/crewers.app" "$DEST/"
echo "crewers: installed $DEST/crewers.app — opening it"
open "$DEST/crewers.app"
