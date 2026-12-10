#!/usr/bin/env bash
# Compila o FileDiet e monta build/FileDiet.app (assinado ad-hoc).
set -euo pipefail

cd "$(dirname "$0")"

APP="build/FileDiet.app"
BIN="$APP/Contents/MacOS/FileDiet"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

swiftc -O -parse-as-library -swift-version 6 \
    -target "$(uname -m)-apple-macosx14.0" \
    -framework AppKit -framework SwiftUI \
    $(find Sources -name "*.swift") \
    -o "$BIN"

cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

codesign --force -s - "$APP"

echo "OK: $APP"
