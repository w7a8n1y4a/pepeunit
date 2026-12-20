#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

target=${1:?linux, android or cleanup}
: "${CI_JOB_ID:?}" "${CI_PROJECT_DIR:?}"
workspace="$CI_PROJECT_DIR/build/release-ci-$CI_JOB_ID"
build_workspace="$workspace/ci-$CI_JOB_ID"
if [[ "$target" == cleanup ]]; then
  bash docker/build-release.sh cleanup "$build_workspace"
  rm -rf -- "$workspace"
  exit
fi

if bash docker/publish-release.sh --check "$target"; then
  echo "All $target packages already published for commit $CI_COMMIT_SHA; skipping rebuild."
  exit 0
else
  status=$?
  if ((status != 3)); then exit "$status"; fi
fi

export RELEASE_DIR="$workspace/output"
CLIENT_VERSION="${CI_COMMIT_TAG:?}" BUILD_NUMBER="${CI_PIPELINE_IID:?}" \
  bash docker/build-release.sh "$target" "$build_workspace"
bash docker/publish-release.sh --upload "$target" --directory "$RELEASE_DIR"
