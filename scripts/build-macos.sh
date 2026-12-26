#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
root=$PWD
cd apps/flutter_app
flutter pub get --enforce-lockfile
flutter build macos --release --no-pub --dart-define=SIGMA_MACOS_PRODUCTION=true
app="build/macos/Build/Products/Release/Sigma Sports.app"
test -x "$app/Contents/MacOS/Sigma Sports"
codesign --verify --deep --strict --verbose=2 "$app"
codesign -d --entitlements - --xml "$app" | python3 -c 'import plistlib, sys; assert plistlib.loads(sys.stdin.buffer.read())["com.apple.security.network.client"]'
mkdir -p "$root/dist"
out="$root/dist/Sigma-Sports-macOS.zip"
ditto -c -k --keepParent --norsrc "$app" "$out"
python3 "$root/scripts/check_public.py" "$out"
cp "$root/LICENSE" "$root/dist/LICENSE"
cd "$root/dist"
shasum -a 256 Sigma-Sports-macOS.zip > macOS-SHA256SUMS
