#!/bin/zsh
set -eu
cd "${0:A:h}"
bundle="Agent Manager.app/Contents"
mkdir -p "$bundle/MacOS"
swiftc -O -target "$(uname -m)-apple-macos13.0" App.swift Library.swift -o "$bundle/MacOS/AgentManager"
cat > "$bundle/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>AgentManager</string>
<key>CFBundleName</key><string>Agent Manager</string>
<key>CFBundleIdentifier</key><string>local.xingyue.AgentManager</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
</dict></plist>
PLIST
codesign --force --sign - "Agent Manager.app"
