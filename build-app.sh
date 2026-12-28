#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
swift build -c release
bin=$(swift build -c release --show-bin-path)
app="$PWD/.build/MacMonitor.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
mkdir -p .build/AppIcon.iconset
swift Design/AppIcon.swift .build/AppIcon.iconset
iconutil -c icns .build/AppIcon.iconset -o "$app/Contents/Resources/AppIcon.icns"
cp Info.plist "$app/Contents/"
cp "$bin/MacMonitor" "$app/Contents/MacOS/MacMonitor"
cp ThirdParty/*-LICENSE "$app/Contents/Resources/"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
echo "$app"
