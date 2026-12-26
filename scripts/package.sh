#!/bin/bash
# Builds the game and wraps it as an application: build/Ace's Air Combat.app
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/build.sh release

app="build/Ace's Air Combat.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources/Maps"
cp .build/release/ThreeWars "$app/Contents/MacOS/ThreeWars"
cp Resources/AppIcon.icns "$app/Contents/Resources/"
# The country, and whose measurements it is made of
cp Resources/Maps/*.map Resources/Maps/SOURCES.md "$app/Contents/Resources/Maps/"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key><string>ko</string>
    <!-- The languages of the game's text, so that System Settings offers them for this app. -->
    <key>CFBundleLocalizations</key><array><string>ko</string><string>en</string></array>
    <key>CFBundleDisplayName</key><string>Ace's Air Combat</string>
    <key>CFBundleExecutable</key><string>ThreeWars</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundleIdentifier</key><string>game.threewars.skies</string>
    <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
    <key>CFBundleName</key><string>Ace's Air Combat</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>1.0</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>LSApplicationCategoryType</key><string>public.app-category.simulation-games</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSSupportsAutomaticTermination</key><false/>
</dict>
</plist>
PLIST
# An ad-hoc signature lets it run on this Mac. Other Macs would need a developer's signature.
codesign --force --sign - "$app"
echo "$app"
