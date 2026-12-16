#!/bin/zsh
set -eu
cd "${0:A:h}"
out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT
swiftc Library.swift SkillCopies.swift ScanCache.swift Compatibility.swift Software.swift Tests/main.swift -o "$out/check"
"$out/check"
