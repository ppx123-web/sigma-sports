#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
root=$PWD
export SIGMA_PREVIEW=1
unset RALLY_MODELS HF_ENDPOINT RALLY_SIGNING_DIR
python3 apps/badminton_server/models.py
cd apps/rally_android
flutter pub get --enforce-lockfile
flutter build apk --release --no-pub --target-platform android-arm64 --split-per-abi
apk=build/app/outputs/flutter-apk/app-arm64-v8a-release.apk
python3 "$root/scripts/check_public.py" "$apk"
mkdir -p "$root/dist"
cp "$apk" "$root/dist/Sigma-Sports-Android-arm64-preview.apk"
cp "$root/LICENSE" "$root/dist/LICENSE"
cd "$root/dist"
shasum -a 256 Sigma-Sports-Android-arm64-preview.apk > Android-SHA256SUMS
