#!/bin/sh
# merge-pr.sh <pr>: squash-merge a pull request of the origin repository only when its exact head
# commit carries the gate attestation (ADR-0003). Called by `just merge <pr>`, the one merge path
# hooks/gh-merge-gate.sh accepts on an attested repository.
#
# The forge and the repository come from `attest.sh origin` (the origin URL, never another remote):
#   github   gh pr merge --squash --match-head-commit <sha>
#   forgejo  POST /repos/<owner>/<repo>/pulls/<n>/merge with Do=squash and head_commit_id=<sha>
#            (#565; token read from ${FORGEJO_TOKEN_FILE:-~/.config/forgejo/token}, never printed)
# Both refuse a head that moved after the attestation was verified. The squash body is the PR body
# filtered by merge-body.sh: a generated squash message would carry the branch commits' co-author
# trailers, which the no-AI-trace rule forbids on main (#433); the squash commit is read back and
# the merge reported failed when it still holds one. Needs attest.sh and merge-body.sh beside it.
set -eu

die() { echo "merge: $*" >&2; exit 1; }
[ $# -eq 1 ] || die "usage: merge-pr.sh <pr number>"
pr=$1
case "$pr" in '' | *[!0-9]*) die "the pull request is given by its number, not '$pr'" ;; esac
here=$(dirname "$0")
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

forgejo_host=git.bb-homelab.local # same closed list as attest.sh
fj() { # fj <api path> [curl options…], as in attest.sh
  tok=${FORGEJO_TOKEN_FILE:-$HOME/.config/forgejo/token}
  [ -r "$tok" ] || die "no readable Forgejo token file ($tok)"
  (umask 077 && printf 'Authorization: token %s\n' "$(cat "$tok")" > "$tmp/auth")
  p=$1; shift
  curl -q -fsS -m 60 -H @"$tmp/auth" "$@" "https://$forgejo_host/api/v1/$p"
}
attested() { # attested <sha>: the commit is here and carries the gate attestation
  printf '%s\n' "$1" | grep -Eqx '[0-9a-f]{40}([0-9a-f]{24})?' || die "pull request $pr has no head commit ('$1')"
  git fetch --quiet origin "$1" || die "could not fetch the head commit $1 of pull request $pr from origin"
  sh "$here/attest.sh" verify gate "$1"
}
clean() { # clean <squash commit>: its message, in $tmp/msg, brought no co-author trailer to main
  grep -q '[^[:space:]]' "$tmp/msg" || die "squash commit $1 has no readable message"
  if sh "$here/merge-body.sh" --check < "$tmp/msg"; then
    die "squash commit $1 still carries a Co-authored-by trailer (#433)"
  fi
}

origin=$(sh "$here/attest.sh" origin)
forge=${origin%% *} r=${origin#* }
case "$forge" in
  github)
    sha=$(gh pr view "$pr" --repo "$r" --json headRefOid -q .headRefOid)
    attested "$sha"
    raw=$(gh pr view "$pr" --repo "$r" --json body -q .body)
    body=$(printf '%s\n' "$raw" | sh "$here/merge-body.sh")
    gh pr merge "$pr" --repo "$r" --squash --match-head-commit "$sha" --body "$body"
    oid=$(gh pr view "$pr" --repo "$r" --json mergeCommit -q .mergeCommit.oid)
    [ -n "$oid" ] || die "pull request $pr has no merge commit"
    gh api "repos/$r/commits/$oid" -q .commit.message > "$tmp/msg"
    clean "$oid"
    ;;
  forgejo)
    fj "repos/$r/pulls/$pr" > "$tmp/pr" || die "could not read pull request $pr of $r"
    [ "$(jq -r '"\(.state) \(.merged)"' "$tmp/pr")" = "open false" ] || die "pull request $pr of $r is not open"
    sha=$(jq -r '.head.sha // ""' "$tmp/pr")
    attested "$sha"
    jq -r '.body // ""' "$tmp/pr" | sh "$here/merge-body.sh" > "$tmp/body"
    jq -n --arg sha "$sha" --arg pr "$pr" --rawfile body "$tmp/body" --slurpfile p "$tmp/pr" \
      '{Do: "squash", head_commit_id: $sha, MergeTitleField: "\($p[0].title) (#\($pr))", MergeMessageField: $body}' > "$tmp/req"
    # head_commit_id: Forgejo refuses the merge (409) when the head is no longer the verified commit
    fj "repos/$r/pulls/$pr/merge" -m 180 -o /dev/null -H 'Content-Type: application/json' -d @"$tmp/req" \
      || die "the merge call of pull request $pr at $sha failed (head moved, conflict, branch protection or timeout): its state is unknown, read the pull request before retrying"
    fj "repos/$r/pulls/$pr" > "$tmp/pr" || die "could not read pull request $pr of $r after the merge"
    oid=$(jq -r 'select(.merged == true) | .merge_commit_sha // ""' "$tmp/pr")
    [ -n "$oid" ] || die "pull request $pr of $r is not merged"
    fj "repos/$r/git/commits/$oid" > "$tmp/commit" || die "could not read the squash commit $oid"
    jq -r '.commit.message // ""' "$tmp/commit" > "$tmp/msg"
    clean "$oid"
    echo "merge: pull request $pr of $r squash-merged as $oid"
    ;;
  *) die "unknown forge '$forge'" ;;
esac
