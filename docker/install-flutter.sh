#!/usr/bin/env bash
set -euo pipefail

version=${1:?Flutter version required}
destination=${2:?Flutter installation directory required}
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT

for attempt in 1 2 3; do
  if git -c http.version=HTTP/1.1 -c http.lowSpeedLimit=1 -c http.lowSpeedTime=60 \
      clone --depth 1 --branch "$version" https://github.com/flutter/flutter.git "$work/$attempt"; then
    mv -T -- "$work/$attempt" "$destination"
    exit 0
  else
    status=$?
  fi
  if ((attempt == 3)); then exit "$status"; fi
  echo "Flutter clone failed (attempt $attempt/3), retrying in $((attempt * 3))s" >&2
  sleep "$((attempt * 3))"
done
