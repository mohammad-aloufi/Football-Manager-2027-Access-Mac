#!/bin/bash
# Builds and runs the tests of how the app gets its new version: tests/mac/update.sh [words of a test name]
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd -P)"; mac="$here/../../mac"; out="$(mktemp -d)"; trap 'rm -rf "$out"' EXIT
swiftc -parse-as-library -suppress-warnings -target arm64-apple-macos15 "$mac/Setup.swift" "$mac/Update.swift" "$here/updatetests.swift" -o "$out/update"
"$out/update" "$@"
