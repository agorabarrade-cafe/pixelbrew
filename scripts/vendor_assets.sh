#!/bin/sh
set -eu
mkdir -p priv/static/assets/vendor
for NAME in phoenix phoenix_live_view; do
  SOURCE="deps/$NAME/priv/static/$NAME.min.js"
  DEST="priv/static/assets/vendor/$NAME.min.js"
  if [ ! -f "$SOURCE" ]; then
    echo "No se encontró $SOURCE. Ejecuta mix deps.get primero." >&2
    exit 1
  fi
  cp "$SOURCE" "$DEST"
done
printf 'Phoenix y LiveView JS copiados para acceso sin CDN.\n'
