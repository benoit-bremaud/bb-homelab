#!/bin/sh
# Print a PR body (stdin) without AI-attribution marker lines, for an explicit squash body.
# GitHub's generated squash message appends the branch commits' Co-authored-by trailers, which
# the no-AI-trace rule forbids on main (#433). Drops every Co-authored-by line (human ones too)
# and the "Generated with Claude Code" marker; keeps other prose that says "generated with".
# With --check: exit 0 when stdin holds a Co-authored-by trailer line, 1 otherwise (prose that
# mentions the word does not count).
if [ "${1:-}" = --check ]; then
	grep -qiE '^[[:space:]]*co-authored-by:'
	exit
fi
grep -viE '^[[:space:]]*(co-authored-by:|(🤖[[:space:]]*)?generated with \[?claude code)' || true
