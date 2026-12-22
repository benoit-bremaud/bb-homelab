#!/bin/sh
# List the public images pinned in the compose files given as arguments, one per line, sorted and
# deduplicated. `${VAR:-default}` resolves to its default; an image that still holds a variable (a
# local build such as popcorntv, `${VAR:?…}`) is left out and named on stderr. Used by `just gate`
# (Trivy, ADR 0016). Exit 2 on a missing argument or an unreadable file.
# Usage: service-images.sh services/*/docker-compose.yml
set -eu
[ $# -gt 0 ] || { echo "usage: service-images.sh <compose file>..." >&2; exit 2; }
for f in "$@"; do
  [ -r "$f" ] || { echo "service-images.sh: cannot read $f" >&2; exit 2; }
done
all=$(sed -n 's/^[[:space:]]*image:[[:space:]]*//p' "$@" \
  | sed -E 's/\$\{[A-Za-z0-9_]+:-([^}]*)\}/\1/g; s/[[:space:]]+#.*$//; s/^["'\'']//; s/["'\'']$//')
printf '%s\n' "$all" | grep '\$' | sed 's/^/service-images.sh: skipped (unresolved variable): /' >&2 || true
printf '%s\n' "$all" | grep -v '\$' | sort -u
