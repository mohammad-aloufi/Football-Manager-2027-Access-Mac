#!/bin/bash
# Signs the app that mac/build.sh made, has Apple check it, and packs it for the releases page: mac/release.sh <folder> <team>. The
# team is the ID of an Apple Developer account that Xcode is signed in to. Xcode signs with a certificate whose key stays with Apple.
# The app gets the address where it looks for new versions of itself.
set -euo pipefail
out="$(cd "${1:?the folder}" && pwd -P)"; team="${2:?the team}"; app="$out/FM27 Access.app"; archive="$out/release/app.xcarchive"; log="$out/release/log.txt"
version="$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")"; build="$(plutil -extract CFBundleVersion raw "$app/Contents/Info.plist")"; id="$(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist")"
rm -rf "$out/release"; mkdir -p "$archive/Products/Applications"; cp -R "$app" "$archive/Products/Applications/"
plutil -insert Updates -string "${3:-https://api.github.com/repos/mohammad-aloufi/Football-Manager-2027-Access-Mac/releases/latest}" "$archive/Products/Applications/FM27 Access.app/Contents/Info.plist"
cat > "$archive/Info.plist" <<PLIST
<plist version="1.0"><dict><key>ArchiveVersion</key><integer>2</integer><key>CreationDate</key><date>$(date -u +%Y-%m-%dT%H:%M:%SZ)</date><key>Name</key><string>FM27 Access</string><key>SchemeName</key><string>FM27 Access</string>
<key>ApplicationProperties</key><dict><key>ApplicationPath</key><string>Applications/FM27 Access.app</string><key>Architectures</key><array><string>arm64</string></array><key>CFBundleIdentifier</key><string>$id</string>
<key>CFBundleShortVersionString</key><string>$version</string><key>CFBundleVersion</key><string>$build</string><key>SigningIdentity</key><string></string><key>Team</key><string>$team</string></dict></dict></plist>
PLIST
cat > "$out/release/options.plist" <<PLIST
<plist version="1.0"><dict><key>method</key><string>developer-id</string><key>destination</key><string>upload</string><key>signingStyle</key><string>automatic</string><key>teamID</key><string>$team</string></dict></plist>
PLIST
xcodebuild -exportArchive -archivePath "$archive" -exportPath "$out/release/sent" -exportOptionsPlist "$out/release/options.plist" -allowProvisioningUpdates > "$log" 2>&1 || { tail -n 20 "$log" >&2; exit 1; }
echo "sent to Apple"
until xcodebuild -exportNotarizedApp -archivePath "$archive" -exportPath "$out/release/checked" > "$log" 2>&1; do
  if [ $SECONDS -gt 1800 ]; then tail -n 20 "$log" >&2; exit 1; fi; sleep 10
done
app="$out/release/checked/FM27 Access.app"; codesign --verify --deep --strict "$app"; xcrun stapler validate -q "$app"; spctl --assess --type execute -vv "$app" 2>&1 | sed -n '1,2p' | sed "s|$out/||"
ditto -c -k --keepParent "$app" "$out/FM27-Access-Mac-$version.zip"; echo "ready: FM27-Access-Mac-$version.zip, for a release with the tag mac-v$version"
