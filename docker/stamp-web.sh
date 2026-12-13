#!/usr/bin/env bash
set -euo pipefail

web=${1:?Specify the Flutter web build directory}
bootstrap=$web/flutter_bootstrap.js
index=$web/index.html
if ! grep -Fq '"mainJsPath":"main.dart.js"' "$bootstrap" ||
   ! grep -Fxq '_flutter.loader.load({' "$bootstrap"; then
  echo 'Expected an unstamped Flutter JavaScript bootstrap' >&2
  exit 1
fi

hash() {
  sha256sum | cut -d ' ' -f 1
}

tree_hash() (
  cd -- "$1" || exit
  find -L . -type f -print0 |
    LC_ALL=C sort -z |
    xargs -0 -r sha256sum --zero -- |
    hash
)

stamp_path() {
  local name=$1 base=$2
  mkdir -p -- "$web/$base"
  mv -- "$web/$name" "$web/$base$name"
  ln -s -- "$base$name" "$web/$name"
}

code_hash=$(hash < "$web/main.dart.js")
asset_hash=$(tree_hash "$web/assets")
engine_hash=$(tree_hash "$web/canvaskit")
code_base=_flutter/$code_hash/
asset_base=_flutter/$asset_hash/
engine_base=_flutter/$engine_hash/

stamp_path main.dart.js "$code_base"
stamp_path assets "$asset_base"
stamp_path canvaskit "$engine_base"

sed -i \
  -e "s|\"mainJsPath\":\"main\.dart\.js\"|\"mainJsPath\":\"${code_base}main.dart.js\"|" \
  -e "/^_flutter\.loader\.load({$/a\\  config: {\"assetBase\": \"$asset_base\", \"canvasKitBaseUrl\": \"${engine_base}canvaskit/\"}," \
  "$bootstrap"

sed -i \
  -e "s|\"assets/assets/fonts/|\"${asset_base}assets/assets/fonts/|g" \
  -e 's|`assets/docs/|`'"${asset_base}"'assets/docs/|g' \
  "$index"
