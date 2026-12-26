#!/bin/bash
# Builds "FM27 Access.app": mac/build.sh <folder> <loader> <game>. The loader is what mac/loader/build.sh made. The game is the
# installed fm.app: the mod is compiled against files that are made from it. They stay in the folder and never go into the app.
# Needs Xcode and the .NET SDK 10.
set -euo pipefail
mac="$(cd "$(dirname "$0")" && pwd -P)"; repo="$(dirname "$mac")"; mkdir -p "${1:?a folder}"; out="$(cd "$1" && pwd -P)"; loader="$(cd "${2:?the loader}" && pwd -P)"; game="$(cd "${3:?the game}" && pwd -P)/Contents"
app="$out/FM27 Access.app/Contents"; parts="$app/Resources/Loader"; mod="BepInEx/plugins/FM27Access"; made="$out/made from the game"
quiet() { "$@" > "$out/log.txt" 2>&1 || { tail -n 30 "$out/log.txt" >&2; exit 1; }; }
build() { quiet dotnet build "$repo/$1.csproj" -c Release --configfile "$mac/loader/nuget.config" -p:FM27GameDir="$made" -p:BepInExDir="$made/BepInEx" -p:PathMap="$repo=/mod" -v q -nologo; }

rm -rf "$out/FM27 Access.app"; mkdir -p "$app/MacOS" "$app/Frameworks" "$app/Resources/Licenses" "$parts/$mod" "$parts/BepInEx/config"
# The version is the newest one in our changelog. It begins with the mod's: our first change after 0.9.0 would be 0.9.0.1.
cp "$mac/Info.plist" "$app/"; of="$(sed -n 's|.*<Version>\(.*\)</Version>.*|\1|p' "$repo/Directory.Build.props")"; version="$(sed -n '/^## /{s/^## \([0-9.]*\).*/\1/p;q;}' "$mac/CHANGELOG.md")"
case "$version." in "$of."*) ;; *) echo "The mod is at $of. mac/CHANGELOG.md needs an entry for it." >&2; exit 1;; esac
plutil -replace CFBundleShortVersionString -string "$version" "$app/Info.plist"
plutil -replace CFBundleVersion -string "$(git -C "$repo" rev-list --count HEAD 2> /dev/null || echo 1)" "$app/Info.plist"   # tells two apps with the same version apart
cp "$mac/launcher.plist" "$mac/Credits.html" "$app/Resources/"; cp "$mac/BepInEx.cfg" "$parts/BepInEx/config/"; cp -R "$loader/BepInEx/core" "$parts/BepInEx/"; cp -R "$loader/dotnet" "$parts/"; cp "$loader/native/"* "$app/Frameworks/"
cp "$loader/licenses/"* "$repo/packaging/licenses/Idiomorph-LICENSE.txt" "$app/Resources/Licenses/"; cp "$repo/LICENSE" "$app/Resources/Licenses/FM27 Access.txt"; cp "$repo/CREDITS.md" "$app/Resources/Licenses/Credits.txt"
swiftc -O -target arm64-apple-macos27.0 "$mac/main.swift" "$mac/Setup.swift" "$mac/Update.swift" "$mac/Window.swift" -o "$app/MacOS/FM27Access"
swiftc -O -target arm64-apple-macos27.0 "$mac/prepare/prepare.swift" -o "$app/MacOS/prepare"

# Making the files from the game takes about 20 seconds, the first time and after an update of the game.
mkdir -p "$made"; cp -R "$parts/" "$made/"; cp "$app/Frameworks/"* "$made/dotnet/"; ln -sfn "$game/Resources/Data" "$made/Data"; ln -sfn "$game/Frameworks/GameAssembly.dylib" "$made/GameAssembly.dylib"
build mac/prepare/Prepare; cp "$mac/prepare/bin/Release/net6.0/Prepare.dll" "$app/Resources/"; cp "$mac/prepare/bin/Release/net6.0/FM27Access.Speech.dll" "$made/$mod/"; quiet "$app/MacOS/prepare" "$made"
build FM27Access.Host/FM27Access.Host; build FM27Access.Plugin/FM27Access.Plugin
for d in Host Plugin Navigation Speech; do cp "$repo/FM27Access.Plugin/bin/Release/net6.0/FM27Access.$d.dll" "$parts/$mod/"; done; cp "$parts/$mod/"*.dll "$made/$mod/"
quiet "$app/MacOS/prepare" "$made" "$app/Resources/required-api.json" capture
(cd "$app"; find Resources/Loader Frameworks Resources/launcher.plist Resources/Prepare.dll Resources/required-api.json MacOS/prepare -type f | sort | while read -r f; do shasum -a 256 "$f"; done) | shasum -a 256 | cut -d' ' -f1 > "$out/made.txt"; mv "$out/made.txt" "$parts/"   # Setup.swift sees a new version by this

codesign -f -s - -o runtime "$app/Frameworks/"*.dylib 2> "$out/log.txt"
codesign -f -s - -o runtime -i fm27access.mac.prepare --entitlements "$mac/prepare/prepare.plist" "$app/MacOS/prepare" 2>> "$out/log.txt"
codesign -f -s - -o runtime --entitlements "$mac/app.plist" "$out/FM27 Access.app" 2>> "$out/log.txt"; codesign --verify --deep --strict "$out/FM27 Access.app"
