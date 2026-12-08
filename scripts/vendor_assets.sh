#!/bin/sh
set -eu

PHOENIX=deps/phoenix/priv/static/phoenix.min.js
LIVE_VIEW=deps/phoenix_live_view/priv/static/phoenix_live_view.min.js

for SOURCE in "$PHOENIX" "$LIVE_VIEW"; do
  if [ ! -f "$SOURCE" ]; then
    echo "No se encontró $SOURCE. Ejecuta mix deps.get primero." >&2
    exit 1
  fi
done

BUNDLE=priv/static/assets/app.js
TEMP=$(mktemp "$BUNDLE.XXXXXX")
trap 'rm -f "$TEMP"' EXIT

{
  cat "$PHOENIX"
  printf '\n'
  cat "$LIVE_VIEW"
  printf '\n'
  cat assets/js/app.js
} > "$TEMP"
chmod 644 "$TEMP"
mv "$TEMP" "$BUNDLE"
printf 'Bundle de Phoenix y LiveView listo para acceso sin CDN.\n'
