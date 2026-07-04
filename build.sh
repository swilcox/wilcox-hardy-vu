#!/bin/zsh
# Builds VUMeter.app into ./build. Usage: ./build.sh [--run]
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release

APP=build/VUMeter.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/VUMeter "$APP/Contents/MacOS/VUMeter"
cp Support/Info.plist "$APP/Contents/Info.plist"
cp Support/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

# Ad-hoc signature so TCC remembers the microphone permission grant.
codesign --force --sign - "$APP"

echo "Built $APP"
if [[ "${1:-}" == "--run" ]]; then
    open "$APP"
fi
