#!/bin/sh
set -eu
# The dotfiles dev shell points xcrun at an SDK without Swift.
unset DEVELOPER_DIR SDKROOT
export PATH=/usr/bin:/bin
cd "$(dirname "$0")"
app="$HOME/Applications/Review Queue.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
swiftc -enable-bare-slash-regex ReviewQueue.swift -o "$app/Contents/MacOS/ReviewQueue"
for name in "T3 Code" "T3 Code (Beta)"; do
  icon="$HOME/Applications/Home Manager Apps/$name.app/Contents/Resources/icon.icns"
  if [ -f "$icon" ]; then
    install -m 644 "$icon" "$app/Contents/Resources/ReviewQueue.icns"
    break
  fi
done
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.chris.review-queue</string>
<key>CFBundleName</key><string>Review Queue</string>
<key>CFBundleExecutable</key><string>ReviewQueue</string>
<key>CFBundleIconFile</key><string>ReviewQueue</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSUIElement</key><true/>
</dict></plist>
PLIST
codesign --force --sign - --identifier local.chris.review-queue "$app"
codesign --verify --strict "$app"
