#!/bin/bash
# Builds and runs the tests of the mod's window for the Mac: tests/mac/window.sh [words of a test name]
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd -P)"; mac="$here/../../mac"; out="$(mktemp -d)"; trap 'rm -rf "$out"' EXIT
# with the app's own settings, but its own place for what it remembers
sed 's/fm27access.mac/fm27access.mac.test/' "$mac/Info.plist" > "$out/Info.plist"
swiftc -parse-as-library -suppress-warnings -target arm64-apple-macos14 "$mac/Setup.swift" "$mac/Window.swift" "$here/windowtests.swift" -Xlinker -sectcreate -Xlinker __TEXT -Xlinker __info_plist -Xlinker "$out/Info.plist" -o "$out/window"
"$out/window" "$@"
