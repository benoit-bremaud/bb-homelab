#!/bin/sh
# Tests for the local CI wiring (#171): the tiers exist and compose (L2 runs L1, SonarQube, Trivy,
# then the attestation on the captured head), lefthook.yml is valid, service-images.sh resolves
# compose defaults, the commit-msg check accepts and refuses, and L0 refuses a staged secret.
# Needs mise's pinned tools on PATH: `mise x -- sh scripts/test-local-ci.sh`.
set -eu
# A hook (pre-push runs `just check`) exports these; they would aim git at the outer repo.
# shellcheck disable=SC2046 # one variable name per word
unset $(git rev-parse --local-env-vars)
GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_CONFIG_GLOBAL GIT_CONFIG_NOSYSTEM

root=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
n=0
fail() { echo "FAIL $1" >&2; exit 1; }
ok() { n=$((n + 1)); }

cd "$root"

# Tiers and their composition
for r in setup fast check gate merge qa-pi; do
  just --show "$r" > /dev/null 2>&1 || fail "recipe $r missing"; ok
done
deps=$(just --show check | sed -n 's/^check: *//p')
for d in lint secrets test; do
  printf '%s\n' "$deps" | grep -qw "$d" || fail "check lacks $d"; ok
done
gate=$(just --show gate)
for step in 'just check' 'sonar-scanner -Dsonar.qualitygate.wait=true' 'trivy image' 'git status --porcelain'; do
  printf '%s\n' "$gate" | grep -qF -- "$step" || fail "gate lacks: $step"; ok
done
# shellcheck disable=SC2016 # the recipe's literal text, not an expansion
[ "$(printf '%s\n' "$gate" | grep -v '^ *$' | tail -1 | sed 's/^ *//')" = 'sh scripts/attest.sh write gate "$head"' ] \
  || fail "gate does not end with the attestation of the captured head"; ok
lefthook validate > /dev/null || fail "lefthook.yml is invalid"; ok

# service-images.sh: defaults resolved, digests and comments kept clean, variable images dropped
cat > "$work/compose.yml" <<'EOF'
services:
  a:
    image: caddy:${CADDY_IMAGE_TAG:-2.11.8}
  b:
    image: "postgres:15.20@sha256:abc"  # pinned
  c:
    image: popcorntv:${POPCORNTV_VERSION:?set POPCORNTV_VERSION}
EOF
got=$(sh scripts/service-images.sh "$work/compose.yml" | paste -sd' ' -)
[ "$got" = "caddy:2.11.8 postgres:15.20@sha256:abc" ] || fail "service-images.sh gave: $got"; ok
sh scripts/service-images.sh > /dev/null 2>&1 && fail "service-images.sh accepts no argument"; ok

# commit-msg check
msg="$work/msg"
for good in 'ci(local): add a just gate recipe' 'fix!: drop the old path' 'Merge branch x'; do
  printf '%s\n' "$good" > "$msg"
  sh scripts/check-commit-msg.sh "$msg" 2> /dev/null || fail "commit-msg refuses: $good"; ok
done
for bad in 'Add a gate' 'feature: x' 'docs: ends with a period.'; do
  printf '%s\n' "$bad" > "$msg"
  sh scripts/check-commit-msg.sh "$msg" 2> /dev/null && fail "commit-msg accepts: $bad"; ok
done

# L0 in a throwaway repo: a clean staged file passes, a staged secret is refused
repo="$work/repo"
git init -q "$repo"
cp lefthook.yml .yamllint.yaml .markdownlint-cli2.jsonc mise.toml mise.lock "$repo/"
mkdir "$repo/scripts" && cp scripts/check-commit-msg.sh "$repo/scripts/"
cd "$repo"
mise trust -q . # the hooks run `mise x --`, which reads this repo's pins
printf '# Title\n\nClean text.\n' > clean.md
git add clean.md
lefthook run pre-commit > /dev/null 2>&1 || fail "L0 refuses a clean staged file"; ok
printf 'aws_secret_access_key = "%s"\n' "wJalrXUtnFEMI/K7MDENG/bPxRfiCYzEXAMPLEKEY9" > leak.txt
printf 'AKIA%s\n' "Z3MX7LQPHT4VWKYB" >> leak.txt
git add leak.txt
lefthook run pre-commit > /dev/null 2>&1 && fail "L0 accepts a staged secret"; ok

echo "test-local-ci: $n checks passed"
