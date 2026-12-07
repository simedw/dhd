#!/bin/sh
# Builds build/DHD.app. Pass --install to copy it to ~/Applications and (re)launch it.
set -e
cd "$(dirname "$0")"

swift build -c release
APP=build/DHD.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/DHD "$APP/Contents/MacOS/DHD"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>DHD</string>
  <key>CFBundleDisplayName</key><string>DHD</string>
  <key>CFBundleIdentifier</key><string>com.simedw.dhd</string>
  <key>CFBundleExecutable</key><string>DHD</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.1</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
</dict>
</plist>
PLIST

codesign --force --sign - "$APP"
echo "Built $APP"

if [ "$1" = "--install" ]; then
  pkill -x DHD || true
  mkdir -p ~/Applications
  rm -rf ~/Applications/DHD.app
  cp -R "$APP" ~/Applications/
  open ~/Applications/DHD.app
  echo "Installed and launched ~/Applications/DHD.app"
fi
