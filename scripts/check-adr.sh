#!/bin/sh
# ADR format check (#365, ADR 0016): `NNNN-<slug>.md` whose title is `# ADR NNNN — <title>`, line 3
# `- **Status**: …`, line 4 `- **Date**: YYYY-MM-DD`, then the sections Context, Decision,
# Consequences, Alternatives considered and Refs in this order (other sections may sit between or
# after them), and a link to the file in the README.md index of its folder.
# Usage: check-adr.sh <adr-file>...   (just rules passes docs/decisions/*.md but README.md)
set -e

[ $# -ge 1 ] || { echo "usage: check-adr.sh <adr-file>..." >&2; exit 2; }
rc=0
bad() { echo "adr: $f: $1" >&2; rc=1; }

for f in "$@"; do
  [ -r "$f" ] || { echo "adr: $f: unreadable" >&2; exit 2; }
  name=$(basename "$f")
  num=${name%%-*}
  printf '%s\n' "$name" | grep -qE '^[0-9]{4}-[a-z0-9]+(-[a-z0-9]+)*\.md$' || { bad "file name is not NNNN-<kebab-slug>.md"; continue; }
  sed -n 1p "$f" | grep -qE "^# ADR $num — [^ ]" || bad "line 1 is not '# ADR $num — <title>'"
  sed -n 3p "$f" | grep -qE '^- \*\*Status\*\*: [^ ]' || bad "line 3 is not '- **Status**: <status>'"
  sed -n 4p "$f" | grep -qE '^- \*\*Date\*\*: [0-9]{4}-[0-9]{2}-[0-9]{2}$' || bad "line 4 is not '- **Date**: YYYY-MM-DD'"
  # The required sections must appear in order; headings inside code fences do not count.
  missing=$(awk '
    BEGIN { n = split("Context|Decision|Consequences|Alternatives considered|Refs", want, "|"); i = 1 }
    /^```/ { fence = !fence; next }
    !fence && i <= n && $0 == "## " want[i] { i++ }
    END { if (i <= n) print want[i] }
  ' "$f")
  [ -z "$missing" ] || bad "section '## $missing' missing or out of order (Context, Decision, Consequences, Alternatives considered, Refs)"
  grep -qF "]($name)" "$(dirname "$f")/README.md" 2> /dev/null || bad "no link to $name in $(dirname "$f")/README.md"
done
exit "$rc"
