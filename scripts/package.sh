#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build dist
base="$(mktemp -d "$PWD/.build/package.XXXXXX")"
trap 'rm -rf "$base"' EXIT
app="$base/Today.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Resources/Info.plist "$app/Contents/"
cp LICENSE "$app/Contents/Resources/"
export CLANG_MODULE_CACHE_PATH="$PWD/.build/ModuleCache"
swift scripts/Icon.swift "$base/Today.iconset" "$app/Contents/Resources/Today.icns"
plutil -lint "$app/Contents/Info.plist"
for cpu in arm64 x86_64; do
    arch="$base/$cpu"
    mkdir -p "$arch"
    flags=(-target "$cpu-apple-macosx13.0" -swift-version 5 -O -whole-module-optimization -module-cache-path "$CLANG_MODULE_CACHE_PATH")
    swiftc "${flags[@]}" -parse-as-library -emit-object -emit-module -module-name TodayCore \
        -emit-module-path "$arch/TodayCore.swiftmodule" Sources/TodayCore/*.swift -o "$arch/Core.o"
    swiftc "${flags[@]}" -module-name Today -I "$arch" Sources/Today/*.swift "$arch/Core.o" -o "$arch/Today"
done
lipo -create "$base/arm64/Today" "$base/x86_64/Today" -output "$app/Contents/MacOS/Today"
codesign --force --sign - --timestamp=none "$app"
codesign --verify --strict "$app"
version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist")"
zip="Today-$version-macOS.zip"
ditto -c -k --keepParent --norsrc --noextattr "$app" "$base/$zip"
if [[ -e dist/Today.app ]]; then mv dist/Today.app "$base/previous.app"; fi
mv "$app" dist/Today.app
mv "$base/$zip" "dist/$zip"
shasum -a 256 "dist/$zip" > "dist/$zip.sha256"
echo "Built dist/Today.app and dist/$zip"
