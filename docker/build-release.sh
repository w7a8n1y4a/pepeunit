#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

target=${1:?web, linux, android, aab or cleanup}
case "$target" in
  web|linux|android|aab|cleanup) ;;
  *) echo "Unknown release target: $target" >&2; exit 2 ;;
esac
DOCKER=${DOCKER:-docker}
workspace=${2:-}
if [[ "$target" == cleanup && ! -d "$workspace" ]]; then exit 0; fi
if [[ -z "$workspace" ]]; then
  workspace=$(mktemp -d "${TMPDIR:-/tmp}/pepeunit-client-XXXXXXXX")
else
  mkdir -p -m 700 -- "$workspace"
fi
workspace=$(cd "$workspace" && pwd -P)
build_id=${workspace##*/}
image="pepeunit-client-build:$build_id"
container="pepeunit-client-build-$build_id"

cleanup() {
  local containers images
  containers=$("$DOCKER" ps --all --quiet --filter "name=^/$container$") || return
  if [[ -n "$containers" ]]; then "$DOCKER" rm -fv "$container" || return; fi
  images=$("$DOCKER" image ls --quiet --filter "reference=$image") || return
  if [[ -n "$images" ]]; then "$DOCKER" image rm "$image" || return; fi
  rm -rf -- "$workspace"
}
if [[ "$target" == cleanup ]]; then cleanup; exit; fi

finish() {
  local status=$?
  if ! cleanup; then
    echo "Release build cleanup failed." >&2
    if ((status == 0)); then status=1; fi
  fi
  exit "$status"
}
trap finish EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

version=${CLIENT_VERSION:-1.6.0}
build_args=(--platform linux/amd64 --force-rm -t "$image")
if [[ "$target" == web ]]; then
  DOCKER_BUILDKIT=0 "$DOCKER" build "${build_args[@]}" --target builder \
    --build-arg "CLIENT_VERSION=$version" .
  "$DOCKER" create --name "$container" "$image"
  source=/app/build/web
  output=${RELEASE_DIR:-build/web}
else
  platform=linux
  run_args=(--env "CLIENT_VERSION=$version" --env "INSTANCE_URL=${INSTANCE_URL:-}"
    --env "BUILD_NUMBER=${BUILD_NUMBER:-1}")
  if [[ "$target" != linux ]]; then
    platform=android
    signing="$workspace/signing"
    mkdir -m 755 "$signing"
    if [[ -n "${ANDROID_KEYSTORE_FILE:-}" ]]; then
      cp -- "$ANDROID_KEYSTORE_FILE" "$signing/keystore"
    else
      printf '%s' "${ANDROID_KEYSTORE_BASE64:?Set ANDROID_KEYSTORE_BASE64 or ANDROID_KEYSTORE_FILE}" \
        | base64 --decode > "$signing/keystore"
    fi
    if [[ ! -s "$signing/keystore" ]]; then
      echo "Android release keystore is empty." >&2
      exit 1
    fi
    printf '%s' "${ANDROID_KEYSTORE_PASSWORD:?}" > "$signing/store-password"
    printf '%s' "${ANDROID_KEY_PASSWORD:?}" > "$signing/key-password"
    printf '%s' "${ANDROID_KEY_ALIAS:?}" > "$signing/key-alias"
    chmod 0444 "$signing/"*
    run_args+=(--mount "type=bind,source=$signing,target=/run/signing,readonly")
  fi
  DOCKER_BUILDKIT=0 "$DOCKER" build "${build_args[@]}" -f docker/release.Dockerfile \
    --build-arg "NATIVE_PLATFORM=$platform" .
  "$DOCKER" create --name "$container" "${run_args[@]}" "$image" "$target"
  "$DOCKER" start --attach "$container"
  source=/app/output
  output=${RELEASE_DIR:-build/release}
fi

mkdir -p -- "$output"
"$DOCKER" cp "$container:$source/." "$output/"
