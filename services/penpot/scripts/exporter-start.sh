#!/bin/sh
#
# Penpot exporter start — lengthen the render wait, then start the exporter (#332).
#
# The bitmap and SVG renderers open render.html, sleep a fixed 1 s, wait for
# the fonts already declared, then capture. On the Pi the page needs ~3 s to
# run its scripts, so the font wait runs before Google Fonts are even
# requested: every export falls back to a serif font. 6 s leaves room for
# the page to declare its fonts; the exporter's own font wait then does the
# rest. Upstream code: exporter/src/app/renderer/{bitmap,svg}.cljs (still
# 1 s in 2.20.0).
#
# Runs inside the exporter container as its command (compose). Idempotent:
# a restart keeps the patched app.js. Refuses to start when the target is
# not found, so a Penpot upgrade that changes the code cannot silently
# bring the serif exports back.

set -eu

cd /opt/penpot/exporter

sed -i 's/app\.browser\.sleep(\([^,]*\), 1000)/app.browser.sleep(\1, 6000)/' app.js

patched=$(grep -c 'app\.browser\.sleep([^,]*, 6000)' app.js || true)
if [ "$patched" -ne 2 ]; then
  echo "exporter-start: expected 2 render waits at 6000 ms, found $patched (#332)" >&2
  exit 1
fi

exec node app.js
