#!/bin/zsh
set -euo pipefail

configuration="${1:-release}"
swift build -c "$configuration" --product RemoMouse

app_path=".build/RemoMouse.app"
binary_path=".build/$configuration/RemoMouse"
mkdir -p "$app_path/Contents/MacOS" "$app_path/Contents/Resources"
cp "$binary_path" "$app_path/Contents/MacOS/RemoMouse"
cp Resources/RemoMouseInfo.plist "$app_path/Contents/Info.plist"
codesign --force --deep --sign - "$app_path"
echo "$PWD/$app_path"
