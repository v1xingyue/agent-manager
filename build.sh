#!/bin/zsh
set -eu
cd "${0:A:h}"
arch=${AGENT_BUILD_ARCH:-$(uname -m)}
case "$arch" in arm64|x86_64) ;; *) echo "Unsupported macOS architecture: $arch" >&2; exit 2 ;; esac
app_bundle=${AGENT_APP_DIR:-"Agent Manager.app"}
bundle="$app_bundle/Contents"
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
swiftc -O -target "${arch}-apple-macos13.0" App.swift CopyManagementView.swift Library.swift SkillCopies.swift ScanCache.swift Compatibility.swift Software.swift SoftwareView.swift -o "$bundle/MacOS/AgentManager"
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
if [[ -n ${AGENT_APP_VERSION:-} ]]; then
    plutil -replace CFBundleShortVersionString -string "$AGENT_APP_VERSION" "$bundle/Info.plist"
fi
if [[ -n ${AGENT_BUILD_NUMBER:-} ]]; then
    plutil -replace CFBundleVersion -string "$AGENT_BUILD_NUMBER" "$bundle/Info.plist"
fi
codesign --force --sign - "$app_bundle"
