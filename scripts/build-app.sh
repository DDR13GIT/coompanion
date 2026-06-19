#!/bin/bash
set -euo pipefail
CONFIG="${1:-debug}"
swift build -c "$CONFIG"
BIN=".build/$CONFIG"
APP="Coompanion.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN/Coompanion" "$APP/Contents/MacOS/Coompanion"
if [ -d "$BIN/Coompanion_Coompanion.bundle" ]; then
  cp -R "$BIN/Coompanion_Coompanion.bundle" "$APP/Contents/Resources/"
fi
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Coompanion</string>
  <key>CFBundleIdentifier</key><string>com.mini.coompanion</string>
  <key>CFBundleExecutable</key><string>Coompanion</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.1.0</string>
  <key>LSUIElement</key><true/>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>NSCalendarsFullAccessUsageDescription</key>
  <string>Coompanion reads upcoming calendar events so Mini can react to meetings and reminders on your schedule.</string>
  <key>NSCalendarsUsageDescription</key>
  <string>Coompanion reads upcoming calendar events so Mini can react to meetings and reminders on your schedule.</string>
  <key>NSRemindersFullAccessUsageDescription</key>
  <string>Coompanion reads reminders so Mini can react to relevant tasks and due items.</string>
  <key>NSRemindersUsageDescription</key>
  <string>Coompanion reads reminders so Mini can react to relevant tasks and due items.</string>
</dict>
</plist>
PLIST
ENTITLEMENTS="$(dirname "$0")/../Sources/Coompanion/Resources/Coompanion.entitlements"
codesign --force --sign - --entitlements "$ENTITLEMENTS" "$APP"
echo "Built $APP"
