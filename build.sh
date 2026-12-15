#!/bin/zsh
set -eu
cd "${0:A:h}"
bundle="Agent Manager.app/Contents"
mkdir -p "$bundle/MacOS" "$bundle/Resources"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
icons="$work/AppIcon.iconset"
mkdir "$icons"
for points in 16 32 128 256 512; do
    for scale in 1 2; do
        pixels=$((points * scale))
        suffix=""
        if [[ $scale == 2 ]]; then suffix="@2x"; fi
        sips -z "$pixels" "$pixels" Assets/AppIcon.png --out "$icons/icon_${points}x${points}${suffix}.png" >/dev/null
    done
done
iconutil -c icns "$icons" -o "$bundle/Resources/AppIcon.icns"
swiftc -O -target "$(uname -m)-apple-macos13.0" App.swift Library.swift ScanCache.swift Compatibility.swift Software.swift SoftwareView.swift -o "$bundle/MacOS/AgentManager"
cat > "$bundle/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>AgentManager</string>
<key>CFBundleIconFile</key><string>AppIcon.icns</string>
<key>CFBundleName</key><string>Agent Manager</string>
<key>CFBundleIdentifier</key><string>local.xingyue.AgentManager</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
</dict></plist>
PLIST
codesign --force --sign - "Agent Manager.app"
