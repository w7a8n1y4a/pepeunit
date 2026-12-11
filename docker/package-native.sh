#!/usr/bin/env bash
set -euo pipefail

target=${1:?linux, android or aab}
version=${CLIENT_VERSION:?}
options=(--release --dart-define="CLIENT_VERSION=$version")
if [[ -n "${INSTANCE_URL:-}" ]]; then
  options+=(--dart-define="INSTANCE_URL=$INSTANCE_URL")
fi
mkdir -p /app/output

if [[ "$target" == linux ]]; then
  flutter build linux "${options[@]}"
  tar -czf "/app/output/pepeunit-$version-linux-amd64.tar.gz" -C build/linux/x64/release/bundle .
  exit
fi

export ANDROID_KEYSTORE_PATH=/run/signing/keystore
ANDROID_KEYSTORE_PASSWORD=$(cat /run/signing/store-password)
ANDROID_KEY_PASSWORD=$(cat /run/signing/key-password)
ANDROID_KEY_ALIAS=$(cat /run/signing/key-alias)
export ANDROID_KEYSTORE_PASSWORD ANDROID_KEY_PASSWORD ANDROID_KEY_ALIAS
options+=(--target-platform=android-arm64 --build-number="${BUILD_NUMBER:?}")

case "$target" in
  android)
    flutter build apk "${options[@]}" --split-per-abi
    cp build/app/outputs/flutter-apk/app-arm64-v8a-release.apk \
      "/app/output/pepeunit-$version-android-arm64-v8a.apk"
    ;;
  aab)
    flutter build appbundle "${options[@]}"
    cp build/app/outputs/bundle/release/app-release.aab \
      "/app/output/pepeunit-$version-android-arm64-v8a.aab"
    ;;
esac
