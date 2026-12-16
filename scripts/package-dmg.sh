#!/bin/zsh
set -eu
cd "${0:A:h}/.."
target_arch=${1:?usage: package-dmg.sh arm64|x86_64 [output-directory]}
case "$target_arch" in arm64|x86_64) ;; *) exit 2 ;; esac
out=${2:-dist}
mkdir -p "$out"
tmp=$(mktemp -d)
mountpoint="$tmp/mounted"
cleanup() {
    if [[ -d "$mountpoint/Agent Manager.app" ]]; then hdiutil detach "$mountpoint" -quiet || return; fi
    rm -rf "$tmp"
}
trap cleanup EXIT
mkdir -p "$tmp/stage" "$mountpoint"
app="$tmp/stage/Agent Manager.app"
AGENT_BUILD_ARCH="$target_arch" AGENT_APP_DIR="$app" ./build.sh
ln -s /Applications "$tmp/stage/Applications"
image="Agent-Manager-${target_arch}.dmg"
hdiutil create -quiet -format UDZO -fs HFS+ -volname "Agent Manager" -srcfolder "$tmp/stage" "$tmp/$image"
hdiutil verify -quiet "$tmp/$image"
hdiutil attach -quiet -readonly -nobrowse -mountpoint "$mountpoint" "$tmp/$image"
installed="$mountpoint/Agent Manager.app"
[[ "$(lipo -archs "$installed/Contents/MacOS/AgentManager")" == "$target_arch" ]]
codesign --verify --strict "$installed"
[[ "$(readlink "$mountpoint/Applications")" == /Applications ]]
hdiutil detach -quiet "$mountpoint"
mv -f "$tmp/$image" "$out/$image"
echo "$out/$image"
