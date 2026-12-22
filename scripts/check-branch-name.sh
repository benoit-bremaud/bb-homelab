#!/bin/sh
# Branch name check (#365, ADR 0016): `<type>/<N>-<slug>` with the types of agent-rules/core.md
# § Naming and a kebab slug of 5 words at most; `release/<version>` and `main` pass. A detached HEAD
# (a CI checkout of a pull request) has no branch to check and passes.
# Usage: check-branch-name.sh [branch]   (default: the current branch)
set -e

[ $# -le 1 ] || { echo "usage: check-branch-name.sh [branch]" >&2; exit 2; }
if [ $# -eq 1 ]; then
  branch=$1
else
  branch=$(git symbolic-ref --quiet --short HEAD) || { echo "branch-name: detached HEAD, nothing to check"; exit 0; }
fi

types='feat|fix|docs|chore|refactor|test|ci|build|perf'
printf '%s\n' "$branch" | grep -qE "^(main|release/v?[0-9]+\.[0-9]+\.[0-9]+(-(alpha|beta|rc)\.[0-9]+)?|($types)/[0-9]+-[a-z0-9]+(-[a-z0-9]+){0,4})$" || {
  echo "branch-name: '$branch' is not '<type>/<N>-<slug>' (types: $types, slug of 5 kebab words at most)" >&2
  exit 1
}
