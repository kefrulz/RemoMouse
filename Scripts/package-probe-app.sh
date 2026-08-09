#!/bin/bash
set -euo pipefail

configuration="${1:-debug}"
case "$configuration" in
    debug|release) ;;
    *) echo "usage: $0 [debug|release]" >&2; exit 64 ;;
esac

repository_root="$(cd "$(dirname "$0")/.." && pwd -P)"
bundle_path="$repository_root/.build/RemoMouseProbe.app"
binary_path="$repository_root/.build/$configuration/RemoMouseProbe"

cd "$repository_root"
swift build --configuration "$configuration" --product RemoMouseProbe

rm -rf "$bundle_path"
mkdir -p "$bundle_path/Contents/MacOS"
cp "$binary_path" "$bundle_path/Contents/MacOS/RemoMouseProbe"
cp "$repository_root/Resources/ProbeInfo.plist" "$bundle_path/Contents/Info.plist"
codesign --force --deep --sign - "$bundle_path"

echo "$bundle_path"
