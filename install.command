#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
if [[ "$(uname -s)" != Darwin ]]; then echo 'Stillworld is a macOS app.'; exit 1; fi
if ! xcode-select -p >/dev/null 2>&1; then
  echo 'Apple Command Line Tools are required for the native build.'
  echo 'Run xcode-select --install, complete Apple’s installer, then rerun this script.'
  exit 1
fi
build=$(mktemp -d "${TMPDIR:-/tmp}/stillworld.XXXXXX")
trap 'rm -rf "$build"' EXIT
bundle="$build/Stillworld.app"
mkdir -p "$bundle/Contents/MacOS"
echo 'Building Stillworld using the macOS SDK…'
xcrun swiftc -O -swift-version 5 -framework AppKit -framework CoreText -framework CoreGraphics -framework Security -framework Network World.swift Scenes.swift Music.swift Focus.swift Spotify.swift App.swift -o "$bundle/Contents/MacOS/Stillworld"
cat > "$bundle/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>Stillworld</string>
<key>CFBundleIdentifier</key><string>local.stillworld.wallpaper</string>
<key>CFBundleName</key><string>Stillworld</string>
<key>CFBundleDisplayName</key><string>Stillworld</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>16</string>
<key>CFBundleShortVersionString</key><string>1.8.3</string>
<key>LSUIElement</key><true/>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
codesign --force --sign - "$bundle"
if [[ "${1:-}" == "--build-only" ]]; then
  echo "Native build and ad-hoc signing succeeded."
  exit 0
fi
mkdir -p "$HOME/Applications"
dest="$HOME/Applications/Stillworld.app"
# Stop only a previous installed instance; leave the user's other apps alone.
pkill -TERM -f "^$HOME/Applications/Stillworld.app/Contents/MacOS/Stillworld$" 2>/dev/null || true
if [[ -e "$dest" ]]; then rm -rf "$dest"; fi
ditto "$bundle" "$dest"
open "$dest"
echo 'Installed in ~/Applications/Stillworld.app. Use the ≋ menu bar icon to control or quit it.'
