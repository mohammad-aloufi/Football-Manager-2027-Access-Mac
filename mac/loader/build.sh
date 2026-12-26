#!/bin/bash
# Builds the loader of the Mac app into a new folder: mac/loader/build.sh <folder>. It is BepInEx, changed so that it runs on Apple
# silicon without Rosetta. The changes are the patches here. Everything else comes from its makers in the versions named below.
# Needs Xcode, the .NET SDK 10 and CMake. LOADER_DOWNLOADS can name a folder that keeps the downloads for the next time.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd -P)"; out="${1:?a folder}"; [ ! -e "$out" ] || { echo "$out is there already" >&2; exit 1; }
work="$(cd "$(mktemp -d)" && pwd -P)"; trap 'rm -rf "$work"' EXIT; saved="${LOADER_DOWNLOADS:-$work}"

get() {   # <name> <sha256> <address>
  local file; file="$saved/$(basename "$3")"; [ -f "$file" ] || curl -fsSL --proto '=https' -o "$file" "$3"
  echo "$2  $file" | shasum -a 256 -c --quiet; mkdir "$work/$1"; tar -xf "$file" -C "$work/$1"
}
patched() {   # <repository> <commit> <patch>
  git init -q "$work/$1"; git -C "$work/$1" fetch -q --depth 1 "https://github.com/BepInEx/$1.git" "$2"
  git -C "$work/$1" checkout -q FETCH_HEAD; git -C "$work/$1" apply --whitespace=nowarn "$here/$3"
}
get package bda1cfbbc9a9664844fb0e523a415443c27a114540a552d7997ac594c26dd418 "https://builds.bepinex.dev/projects/bepinex_be/794/BepInEx-Unity.IL2CPP-macos-x64-6.0.0-be.794%2B54792c7.zip" & a=$!
get net c4ea0b90326de8d90ee7d821f722add96a2f7c35f02c67f3ae0b697764290a4e "https://builds.dotnet.microsoft.com/dotnet/Runtime/6.0.36/dotnet-runtime-6.0.36-osx-arm64.tar.gz" & b=$!
get doorstop 8282e8ec37abc81bbf736d12c315fdb78b0418654fb57be9e40858649953ccb7 "https://github.com/NeighTools/UnityDoorstop/releases/download/v4.6.0/doorstop_macos_release_4.6.0.zip" & c=$!
patched BepInEx 54792c7c5050542a8ae33ff1b4039c49a1fcf99f bepinex.patch & d=$!
patched Il2CppInterop 0d422e3339dc68af78ed8c34361f551bf91717b7 il2cppinterop.patch & e=$!
patched Dobby 0bdfe29ea0ac25b354bb7151649c682285028262 dobby.patch & f=$!
for p in $a $b $c $d $e $f; do wait $p; done

quiet() { "$@" > "$work/log.txt" 2>&1 || { tail -n 30 "$work/log.txt" >&2; exit 1; }; }
build() { quiet dotnet build "$1" -c Release --configfile "$here/nuget.config" -p:GeneratePackageOnBuild=false -p:GenerateDocumentationFile=false -p:PathMap="$work=/loader" -v q -nologo "${@:2}"; }
(cd "$work/Il2CppInterop"; build Il2CppInterop.HarmonySupport/Il2CppInterop.HarmonySupport.csproj)
(cd "$work/BepInEx"; build Runtimes/Unity/BepInEx.Unity.IL2CPP/BepInEx.Unity.IL2CPP.csproj -p:SolutionDir="$work/BepInEx/" -p:PackageCore="$work/package/BepInEx/core")
quiet cmake -S "$work/Dobby" -B "$work/hooks" -DCMAKE_SYSTEM_NAME=Darwin -DCMAKE_SYSTEM_PROCESSOR=arm64 -DCMAKE_OSX_ARCHITECTURES=arm64 -DCMAKE_BUILD_TYPE=Release -DCMAKE_C_FLAGS="-ffile-prefix-map=$work=/loader" -DCMAKE_CXX_FLAGS="-ffile-prefix-map=$work=/loader" -DDynamicBinaryInstrument=OFF -DPlugin.SymbolResolver=OFF -DCMAKE_POLICY_VERSION_MINIMUM=3.5
quiet cmake --build "$work/hooks" --target dobby -j 4

new="$work/new"; mkdir -p "$new/BepInEx/core" "$new/dotnet" "$new/native" "$new/licenses"; net="$work/net/shared/Microsoft.NETCore.App/6.0.36"
cp "$work/package/BepInEx/core/"*.dll "$new/BepInEx/core/"
cp "$work/BepInEx/bin/Unity.IL2CPP/"BepInEx.{Preloader.Core,Unity.IL2CPP}.dll "$work/Il2CppInterop/bin/Il2CppInterop.HarmonySupport/net6.0/"Il2CppInterop.{Common,HarmonySupport,Runtime}.dll "$new/BepInEx/core/"
cp "$net/"*.dll "$work/package/dotnet/"Microsoft.{Bcl,Extensions}.*.dll "$new/dotnet/"
cp "$net/"*.dylib "$work/doorstop/universal/libdoorstop.dylib" "$work/hooks/libdobby.dylib" "$new/native/"
cp "$here/NOTICES.txt" "$new/licenses/"; cp "$work/BepInEx/LICENSE" "$new/licenses/BepInEx.txt"; cp "$work/Il2CppInterop/LICENSE" "$new/licenses/Il2CppInterop.txt"; cp "$work/Dobby/LICENSE" "$new/licenses/Dobby.txt"
cp "$work/doorstop/LICENSE" "$new/licenses/Doorstop.txt"; cp "$work/net/LICENSE.txt" "$new/licenses/dotnet.txt"; cp "$work/net/ThirdPartyNotices.txt" "$new/licenses/dotnet-third-party.txt"
mv "$new" "$out"
