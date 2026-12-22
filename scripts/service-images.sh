#!/bin/sh
# List the public images pinned in the compose files given as arguments, one per line, sorted.
# `${VAR:-default}` resolves to its default; an image that still holds a variable (a local build
# such as popcorntv, `${VAR:?…}`) is left out. Used by `just gate` (Trivy, ADR 0016).
# Usage: service-images.sh services/*/docker-compose.yml
set -eu
[ $# -gt 0 ] || { echo "usage: service-images.sh <compose file>..." >&2; exit 2; }
sed -n 's/^[[:space:]]*image:[[:space:]]*//p' "$@" \
  | sed -E 's/\$\{[A-Za-z0-9_]+:-([^}]*)\}/\1/g; s/[[:space:]]+#.*$//; s/^["'\'']//; s/["'\'']$//' \
  | grep -v '\$' \
  | sort -u
