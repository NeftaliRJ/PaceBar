#!/bin/bash
set -e

cd "$(dirname "$0")"
killall -9 PaceBar 2>/dev/null || true
pkill -9 -f "PaceBar.app" 2>/dev/null || true

swift build -c release

APP_DIR="PaceBar.app"
CONTENTS="$APP_DIR/Contents"
MACOS="$CONTENTS/MacOS"
RESOURCES="$CONTENTS/Resources"

rm -rf "$APP_DIR"
mkdir -p "$MACOS" "$RESOURCES"

cp ".build/release/PaceBar" "$MACOS/PaceBar"
if [ -f "assets/AppIcon.icns" ]; then
    cp "assets/AppIcon.icns" "$RESOURCES/AppIcon.icns"
fi

cat > "$CONTENTS/Info.plist" << 'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>PaceBar</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.pacebar.app</string>
    <key>CFBundleName</key>
    <string>PaceBar</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0.0</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
</dict>
</plist>
PLIST

sleep 0.3
open -n "$APP_DIR"
echo "PaceBar rebuilt and relaunched!"
