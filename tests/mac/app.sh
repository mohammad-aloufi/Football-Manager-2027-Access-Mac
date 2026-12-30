#!/bin/bash
# Tests the finished app from a clean start: tests/mac/app.sh "<FM27 Access.app>" "<the game's fm.app>" ["<an older FM27 Access.app>"]. With
# the older one it tests the update from that instead. Everything is real, except that a pretend launcher takes the game's place, so the
# game does not open. Nothing outside a temporary folder is changed.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd -P)"; app="$(cd "${1:?the app}" && pwd -P)"; game="$(cd "${2:?the game}" && pwd -P)"; out="$(cd "$(mktemp -d)" && pwd -P)"; trap 'rm -rf "$out"' EXIT
sed -n "/^cat > \"\$out\/game.c\" <<'C'/,/^C$/p" "$here/setup.sh" | sed '1d;$d' > "$out/game.c"; clang -arch arm64 "$out/game.c" -o "$out/game"
cp -Rc "$app" "$out/FM27 Access.app"
# As a browser leaves it. An app that Apple has not checked would only make macOS ask about it.
if spctl --assess --type execute "$app" 2> /dev/null; then xattr -r -w com.apple.quarantine "0083;0;Safari;" "$out/FM27 Access.app"; echo "checked by Apple, tested as a download"; else echo "not checked by Apple, tested without the browser's mark"; fi
swiftc -parse-as-library -suppress-warnings -target arm64-apple-macos27.0 "$here/../../mac/Setup.swift" "$here/apptests.swift" -o "$out/test"
"$out/test" "$out" "$game" ${3:+"$(cd "$3" && pwd -P)"}
