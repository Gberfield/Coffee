#!/bin/bash
# Build Coffee.app (ad-hoc signed) into build/.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
app="$here/build/Coffee.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS"
cp "$here/Info.plist" "$app/Contents/Info.plist"
cache="${TMPDIR:-/tmp}/coffee-module-cache"
export CLANG_MODULE_CACHE_PATH="$cache"
swiftc -O -swift-version 5 -module-cache-path "$cache" \
  -o "$app/Contents/MacOS/Coffee" "$here/main.swift"
codesign --force --sign - "$app"
echo "$app"
