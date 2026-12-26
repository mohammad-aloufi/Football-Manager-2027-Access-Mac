#!/bin/bash
# Tests making the files that connect the mod with the game: tests/mac/prepare.sh <run folder> <prepare>. The run folder is one
# that works with the installed game, such as ~/Library/Application Support/FM27 Access/run. prepare lies in an app with
# Prepare.dll. Nothing in either is changed.
set -euo pipefail
run="$(cd "${1:?a run folder}" && pwd -P)"; prepare="${2:?the program}"; out="$(mktemp -d)"; trap 'rm -rf "$out"' EXIT; failed=0
copy() { cp -Rc "$run" "$out/$1"; rm -rf "$out/$1/BepInEx/cache"; }   # shares the disk space with the original
expect() { if [ "$2" = "$3" ]; then echo "ok      $1"; else echo "FAILED  $1: expected $3, got $2"; failed=1; fi; }
work() { local code=0; "$prepare" "$out/$1" "$out/${2:-api.json}" ${3:-} > "$out/$1.txt" 2>&1 || code=$?; echo "$code"; }

copy whole; copy new; rm -rf "$out/new/BepInEx/interop"
copy offline; rm -rf "$out/offline/BepInEx/interop" "$out/offline/BepInEx/unity-libs"; sed -i '' 's|^UnityBaseLibrariesSource = .*|UnityBaseLibrariesSource = https://127.0.0.1:9/{VERSION}.zip|' "$out/offline/BepInEx/config/BepInEx.cfg"
expect "writes down what the mod needs of the game" "$(work whole api.json capture)" 0
python3 - "$out/api.json" "$out/other.json" <<'PY'
import json, sys
needs = json.load(open(sys.argv[1])); print(len(needs), "types,", sum(len(t["Members"]) for t in needs), "members"); needs[0]["Members"].append("A" * 64); json.dump(needs, open(sys.argv[2], "w"))
PY
work new > "$out/new.code" & work offline > "$out/offline.code" & work whole other.json > "$out/whole.code" & wait
expect "makes the files" "$(cat "$out/new.code")" 0
expect "as many as inside the game" "$(ls "$out/new/BepInEx/interop" | wc -l)" "$(ls "$run/BepInEx/interop" | wc -l)"
expect "with the same content for the mod" "$(work new new.json capture; cmp "$out/api.json" "$out/new.json" && echo same)" "$(printf '0\nsame')"
expect "says when the mod does not fit" "$(cat "$out/whole.code")" 2
expect "says when the internet is missing" "$(cat "$out/offline.code")" 3
[ $failed = 0 ] || tail -n 5 "$out"/*.txt; exit $failed
