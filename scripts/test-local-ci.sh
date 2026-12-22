#!/bin/sh
# Tests for the local CI wiring (#171): the recipes exist and compose; the gate body, run against
# stubbed tools, refuses a dirty tree, a Trivy failure and an empty image list, and attests the head
# it captured; the hooks run the right checks and refuse a bad commit subject, a staged secret and
# broken shell, YAML, Markdown, spelling and ADRs; the scan recipe refuses a misconfiguration and a
# vulnerable dependency (Trivy needs an up-to-date cached database, or the network); the rules recipe,
# service-images.sh and the check-*.sh scripts hold their contracts.
# attest.sh and merge-pr.sh are copies of ~/.claude/scripts, tested there.
# Needs mise's pinned tools on PATH: `mise x -- sh scripts/test-local-ci.sh`.
# shellcheck disable=SC2016 # stubs, fixtures and recipe text hold literal $ on purpose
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

for t in just lefthook gitleaks shellcheck yamllint markdownlint-cli2 typos trivy git; do
  command -v "$t" > /dev/null || fail "$t not on PATH (run through mise x --)"
done
cd "$root"

# --- Recipes and their composition ----------------------------------------------------------
for r in setup fast check test-docker gate merge qa-pi; do
  just --show "$r" > /dev/null 2>&1 || fail "recipe $r missing"; ok
done
deps=$(just --show check | sed -n 's/^check: *//p')
for d in lint secrets scan rules test; do
  printf '%s\n' "$deps" | grep -qw "$d" || fail "check lacks $d"; ok
done
just --show fast | grep -qF 'lefthook run pre-commit' || fail "fast does not run the pre-commit hook"; ok
just --show merge | grep -qE "sh scripts/merge-pr.sh \{\{ ?quote\(pr\) ?\}\}" || fail "merge does not call merge-pr.sh"; ok
just --show secrets | grep -qF 'gitleaks git --redact' || fail "secrets lacks gitleaks"; ok
just --show lint | grep -qx ' *typos' || fail "lint lacks typos"; ok
# Every test suite of the repo is reached by `just test`, or by `just test-docker` when it needs
# Docker: `check` must run without a Docker socket.
tests=$(just --show test)
printf '%s\n' "$tests" | grep -qF 'sh scripts/test-local-ci.sh' || fail "test lacks the wiring tests"; ok
docker_test=services/caddy/tests/tailnet-filter-test.sh
just --show test-docker | grep -qF "bash $docker_test" || fail "test-docker lacks $docker_test"; ok
printf '%s\n' "$tests" | grep -qF "':!$docker_test'" || fail "just test runs the Docker test"; ok
printf '%s\n' "$deps" | grep -qw test-docker && fail "check runs the Docker test"; ok
grep -qx ' *run: mise x -- just test-docker' lefthook.yml || fail "pre-push lacks just test-docker"; ok
for t in $(git ls-files '*-test.sh'); do
  case "$t" in storage/tests/*-test.sh|services/*/tests/*-test.sh) ;; *) fail "test suite $t not reached by just test" ;; esac
done; ok

# --- Gate body against stubbed tools ---------------------------------------------------------
# The recipe body (after its shebang, dedented) runs in a throwaway repo where just, sonar-scanner,
# trivy and attest.sh are stubs that log their calls.
just --show gate | sed -n '/^ *#!/,$p' | sed '1d; s/^    //' > "$work/gate.sh"
grep -q 'attest.sh write gate "$head"' "$work/gate.sh" || fail "gate body not extracted"; ok
stub="$work/bin"
mkdir "$stub"
for t in just sonar-scanner trivy; do
  printf '#!/bin/sh\necho "%s $*" >> "$CALLS"\n[ "%s" != trivy ] || [ -z "${TRIVY_FAIL:-}" ] || exit 1\n' "$t" "$t" > "$stub/$t"
  chmod +x "$stub/$t"
done
gate_repo() { # gate_repo <compose image line> -> a fresh committed repo in $work/g
  rm -rf "$work/g"
  git init -q "$work/g"
  mkdir -p "$work/g/scripts" "$work/g/services/x"
  cp scripts/service-images.sh "$work/g/scripts/"
  printf '#!/bin/sh\necho "attest $*" >> "$CALLS"\n' > "$work/g/scripts/attest.sh"
  printf 'services:\n  x:\n    %s\n' "$1" > "$work/g/services/x/docker-compose.yml"
  touch "$work/g/.trivyignore.yaml"
  git -C "$work/g" add -A
  git -C "$work/g" -c user.name=t -c user.email=t@t commit -q -m "chore: init"
}
run_gate() { # run_gate -> exit status of the gate body in $work/g, calls in $CALLS
  CALLS="$work/calls"; export CALLS
  : > "$CALLS"
  (cd "$work/g" && PATH="$stub:$PATH" sh "$work/gate.sh" > /dev/null 2>&1)
}
gate_repo 'image: caddy:${TAG:-2.11.8}'
head=$(git -C "$work/g" rev-parse HEAD)
run_gate || fail "gate fails with every tool green"; ok
[ "$(tail -1 "$work/calls")" = "attest write gate $head" ] || fail "gate does not attest the captured head last"; ok
[ "$(head -1 "$work/calls")" = "just check" ] || fail "gate does not run just check first"; ok
grep -qx 'just test-docker' "$work/calls" || fail "gate does not run the Docker test"; ok
grep -q '^trivy image .*--exit-code 1 .*caddy:2.11.8$' "$work/calls" || fail "gate does not scan the resolved image"; ok
grep -q '^sonar-scanner -Dsonar.qualitygate.wait=true$' "$work/calls" || fail "gate does not wait for the quality gate"; ok
TRIVY_FAIL=1 run_gate && fail "gate passes a Trivy failure"; ok
grep -q '^attest' "$work/calls" && fail "gate attests after a Trivy failure"; ok
echo dirty > "$work/g/dirty.txt"
run_gate && fail "gate runs on a dirty tree"; ok
[ ! -s "$work/calls" ] || fail "gate ran a check on a dirty tree"; ok
gate_repo 'image: popcorntv:${V:?set V}'
run_gate && fail "gate passes with no image to scan"; ok
grep -q '^attest' "$work/calls" && fail "gate attests without an image scan"; ok

# --- Trivy scan of the repo files ----------------------------------------------------------
# The real recipe runs in a throwaway folder: clean, then one HIGH misconfiguration (refused, then
# waived), a MEDIUM one, and one vulnerable dependency; bad files under .claude/worktrees (another
# branch's checkout) and a local .env are skipped.
scan_dir="$work/scan"
mkdir -p "$scan_dir/.claude/worktrees/other"
touch "$scan_dir/.trivyignore.yaml"
scan() { just --justfile "$root/justfile" --working-directory "$scan_dir" scan > "$work/scan.log" 2>&1; }
root_dockerfile='FROM alpine:3.20
RUN apk add --no-cache curl' # no USER: runs as root, HIGH
old_lodash='{"name":"a","lockfileVersion":3,"packages":{"":{"name":"a"},"node_modules/lodash":{"version":"4.17.4"}}}'
printf '%s\n' "$root_dockerfile" > "$scan_dir/.claude/worktrees/other/Dockerfile"
printf '%s\n' "$old_lodash" > "$scan_dir/.claude/worktrees/other/package-lock.json"
# The key is split so the repo's own gitleaks scan does not flag this file.
printf 'KEY=%s\n' "$(printf 'AKIA%s' 'Z3MX7LQPHT4VWKYB')" > "$scan_dir/.env"
scan || { cat "$work/scan.log" >&2; fail "scan refuses a clean folder, or reads .claude/worktrees or .env"; }; ok
printf '%s\n' "$root_dockerfile" > "$scan_dir/Dockerfile"
scan && fail "scan accepts a Dockerfile running as root"; ok
grep -qE 'DS-?0*2([^0-9]|$)' "$work/scan.log" || fail "scan refused the Dockerfile, but not for the root user"; ok
printf 'misconfigurations:\n  - id: AVD-DS-0002\n    paths: ["Dockerfile"]\n' > "$scan_dir/.trivyignore.yaml"
scan || fail "scan ignores .trivyignore.yaml"; ok
: > "$scan_dir/.trivyignore.yaml"
printf 'FROM alpine:latest\nUSER 1000\n' > "$scan_dir/Dockerfile" # floating tag: MEDIUM
scan || fail "scan refuses a finding below HIGH"; ok
rm "$scan_dir/Dockerfile"
printf '%s\n' "$old_lodash" > "$scan_dir/package-lock.json"
scan && fail "scan accepts a vulnerable dependency"; ok
grep -q 'CVE-2019-10744' "$work/scan.log" || fail "scan refused the lockfile, but not for lodash"; ok

# --- service-images.sh -----------------------------------------------------------------------
cat > "$work/compose.yml" <<'EOF'
services:
  a:
    image: zzz:1
  b:
    image: caddy:${CADDY_IMAGE_TAG:-2.11.8}
  c:
    image: 'caddy:${CADDY_IMAGE_TAG:-2.11.8}'
  d:
    image: "postgres:15.20@sha256:abc"  # pinned
  e:
    image: popcorntv:${POPCORNTV_VERSION:?set POPCORNTV_VERSION}
EOF
got=$(sh scripts/service-images.sh "$work/compose.yml" 2> "$work/err" | paste -sd' ' -)
[ "$got" = "caddy:2.11.8 postgres:15.20@sha256:abc zzz:1" ] || fail "service-images.sh gave: $got"; ok
grep -q 'skipped (unresolved variable): popcorntv' "$work/err" || fail "service-images.sh hides a skipped image"; ok
rc=0; sh scripts/service-images.sh > /dev/null 2>&1 || rc=$?
[ "$rc" -eq 2 ] || fail "service-images.sh without argument exits $rc, not 2"; ok
rc=0; sh scripts/service-images.sh "$work/missing.yml" > /dev/null 2>&1 || rc=$?
[ "$rc" -eq 2 ] || fail "service-images.sh on an unreadable file exits $rc, not 2"; ok
real=$(sh scripts/service-images.sh services/*/docker-compose.yml 2> /dev/null)
[ -n "$real" ] || fail "no image found in the real compose files"; ok
printf '%s\n' "$real" | grep -q '\$' && fail "unresolved variable in the real images"; ok

# --- check-commit-msg.sh ---------------------------------------------------------------------
msg="$work/msg"
long="feat: $(printf '%094d' 0)" # 100 characters
while IFS='|' read -r want subject; do
  printf '# comment\n\n%s\n' "$subject" > "$msg"
  if sh scripts/check-commit-msg.sh "$msg" 2> /dev/null; then got=pass; else got=refuse; fi
  [ "$got" = "$want" ] || fail "commit-msg: '$subject' gave $got, expected $want"; ok
done <<EOF
pass|ci(local): add a just gate recipe
pass|feat(scope)!: drop the old path
pass|Merge branch x
pass|Revert "feat: x"
pass|fixup! feat: x
pass|$long
refuse|${long}x
refuse|Add a gate
refuse|feature: x
refuse|docs: ends with a period.
refuse|feat(Scope): uppercase scope
refuse|feat:
EOF
rc=0; sh scripts/check-commit-msg.sh "$work/none" 2> /dev/null || rc=$?
[ "$rc" -eq 2 ] || fail "commit-msg on a missing file exits $rc, not 2"; ok

# --- check-branch-name.sh --------------------------------------------------------------------
while IFS='|' read -r want branch; do
  if sh scripts/check-branch-name.sh "$branch" 2> /dev/null; then got=pass; else got=refuse; fi
  [ "$got" = "$want" ] || fail "branch-name: '$branch' gave $got, expected $want"; ok
done <<EOF
pass|ci/365-l1-checks
pass|feat/110-agent-trace-guard-for-all
pass|main
pass|release/1.2.0
pass|release/v2.0.0-rc.1
pass|release/1.0.0-alpha.1
pass|release/1.0.0-beta.2
pass|fix/1-x
pass|docs/1-x
pass|chore/1-x
pass|refactor/1-x
pass|test/1-x
pass|build/1-x
pass|perf/1-x
refuse|security/1-x
refuse|x/feat/1-x
refuse|release/1.2
refuse|feat/110-one-two-three-four-five-six
refuse|claude/ci-365-l1-checks-35155c
refuse|feature/365-x
refuse|ci/l1-checks
refuse|ci/365-L1-checks
refuse|ci/365-
refuse|release/next
refuse|master
EOF
rc=0; sh scripts/check-branch-name.sh a b > /dev/null 2>&1 || rc=$?
[ "$rc" -eq 2 ] || fail "branch-name with two arguments exits $rc, not 2"; ok

# --- check-adr.sh ----------------------------------------------------------------------------
adr_dir="$work/adr"
mkdir "$adr_dir"
adr() { # adr <sed expression> -> exit status of check-adr.sh on a valid ADR edited by that expression
  printf '%s\n' '# ADR 0042 — Good title' '' '- **Status**: Accepted' '- **Date**: 2026-12-22' '' \
    '## Context' '' '```text' '## Refs' '```' '' '## Decision' '' '## Consequences' '' \
    '## Alternatives considered' '' '## Refs' '' '## Rollback' > "$adr_dir/0042-good-title.md"
  printf -- '- [0042 — Good title](0042-good-title.md)\n' > "$adr_dir/README.md"
  sed -i "$1" "$adr_dir/0042-good-title.md" "$adr_dir/README.md"
  sh scripts/check-adr.sh "$adr_dir/0042-good-title.md" 2> "$work/adr.err"
}
adr '' || fail "adr refuses a valid ADR"; ok
while IFS='|' read -r edit reason; do
  adr "$edit" && fail "adr accepts an ADR edited by: $edit"
  grep -qF -- "$reason" "$work/adr.err" || fail "adr refused '$edit', but not for '$reason'"; ok
done <<EOF
s/^# ADR 0042/# ADR 0043/|line 1 is not
s/^# ADR 0042 —/# ADR 0042 -/|line 1 is not
s/Good title$//|line 1 is not
s/Accepted$//|line 3 is not
s/2026-12-22$/2026-12-22 (draft)/|line 4 is not
s/Status/State/|line 3 is not
s/2026-12-22/22\/12\/2026/|line 4 is not
/^## Decision$/d|'## Decision' missing
/^## Refs$/d|'## Refs' missing
s/^## Context$/## Contexte/|'## Context' missing
s/^## Consequences$/## Alternatives considered/|'## Consequences' missing
14s/.*/## Alternatives considered/;16s/.*/## Consequences/|'## Alternatives considered' missing
s/(0042-good-title.md)/(0042-other.md)/|no link to 0042-good-title.md
EOF
# Line 9 is inside the code fence: a heading there does not count.
adr '9s/.*/## Decision/;12s/.*/## Choice/' && fail "adr counts a heading inside a code fence"; ok
# Every file is checked, whatever its place in the list.
adr '' || fail "adr refuses a valid ADR"
cp "$adr_dir/0042-good-title.md" "$adr_dir/0043-bad.md" # its title says 0042
for order in '0042-good-title.md 0043-bad.md' '0043-bad.md 0042-good-title.md'; do
  # shellcheck disable=SC2086 # two file names per word list
  if (cd "$adr_dir" && sh "$root/scripts/check-adr.sh" $order) 2> "$work/adr.err"; then fail "adr misses the bad file in: $order"; fi
  grep -qF '0043-bad.md: line 1' "$work/adr.err" || fail "adr does not name the bad file in: $order"; ok
done
cp "$adr_dir/0042-good-title.md" "$adr_dir/0042-Bad_Name.md"
sh scripts/check-adr.sh "$adr_dir/0042-Bad_Name.md" 2> "$work/adr.err" && fail "adr accepts a bad file name"
grep -qF 'file name is not' "$work/adr.err" || fail "adr refused a bad file name, but not for its name"; ok
rc=0; sh scripts/check-adr.sh > /dev/null 2>&1 || rc=$?
[ "$rc" -eq 2 ] || fail "adr without argument exits $rc, not 2"; ok
rc=0; sh scripts/check-adr.sh "$adr_dir/0001-missing.md" > /dev/null 2>&1 || rc=$?
[ "$rc" -eq 2 ] || fail "adr on an unreadable file exits $rc, not 2"; ok

# --- rules recipe in a throwaway repo --------------------------------------------------------
rules_repo="$work/rules"
git init -q -b ci/365-l1-checks "$rules_repo"
mkdir -p "$rules_repo/scripts" "$rules_repo/services/a" "$rules_repo/services/b" "$rules_repo/docs/decisions"
cp scripts/check-branch-name.sh scripts/check-adr.sh "$rules_repo/scripts/"
adr '' && cp "$adr_dir/0042-good-title.md" "$adr_dir/README.md" "$rules_repo/docs/decisions/"
touch "$rules_repo/services/README.md" "$rules_repo/services/a/README.md" "$rules_repo/services/b/docker-compose.yml"
git -C "$rules_repo" add -A
rules() { just --justfile "$root/justfile" --working-directory "$rules_repo" rules > "$work/rules.log" 2>&1; }
rules && fail "rules accepts a service without README.md"; ok
grep -q 'without README.md: services/b$' "$work/rules.log" || fail "rules does not name the service without README.md"; ok
touch "$rules_repo/services/b/README.md"
rules && fail "rules accepts an untracked README.md"
grep -q 'without README.md: services/b$' "$work/rules.log" || fail "rules refused the untracked README.md for another reason"; ok
git -C "$rules_repo" add services/b/README.md
rules || fail "rules refuses a repo with a README.md per service"; ok
sed -i 's/^## Refs$/## Links/' "$rules_repo/docs/decisions/0042-good-title.md"
rules && fail "rules accepts a malformed ADR"
grep -q "^adr: .*'## Refs' missing" "$work/rules.log" || fail "rules refused the malformed ADR for another reason"; ok
adr '' && cp "$adr_dir/0042-good-title.md" "$rules_repo/docs/decisions/"
touch "$rules_repo/docs/decisions/17-x.md"
git -C "$rules_repo" add docs/decisions
rules && fail "rules accepts an ADR without a four-digit number"
grep -q '^adr: .*17-x.md: file name is not' "$work/rules.log" || fail "rules refused 17-x.md for another reason"; ok
git -C "$rules_repo" rm -qf docs/decisions/17-x.md
git -C "$rules_repo" checkout -q -b claude/x-1a2b
rules && fail "rules accepts a bad branch name"
grep -q '^branch-name: ' "$work/rules.log" || fail "rules refused the bad branch name for another reason"; ok
git -C "$rules_repo" -c user.name=t -c user.email=t@t commit -q -m "chore: init"
git -C "$rules_repo" checkout -q --detach
rules || fail "rules refuses a detached HEAD"; ok

# --- Hooks in a throwaway repo ---------------------------------------------------------------
lefthook validate > /dev/null || fail "lefthook.yml is invalid"; ok
repo="$work/repo"
git init -q "$repo"
cp lefthook.yml .yamllint.yaml .markdownlint-cli2.jsonc typos.toml mise.toml mise.lock "$repo/"
mkdir "$repo/scripts" && cp scripts/check-commit-msg.sh scripts/check-adr.sh "$repo/scripts/"
cd "$repo"
# The hooks run `mise x --`, which reads this repo's pins; trust it for this run only.
MISE_TRUSTED_CONFIG_PATHS="$repo"; export MISE_TRUSTED_CONFIG_PATHS
lefthook dump | grep -qF 'mise x -- just check' || fail "pre-push does not run just check"; ok
printf 'ci: add a gate\n' > "$work/m"
lefthook run commit-msg "$work/m" > /dev/null 2>&1 || fail "commit-msg hook refuses a good subject"; ok
printf 'Add a gate\n' > "$work/m"
lefthook run commit-msg "$work/m" > /dev/null 2>&1 && fail "commit-msg hook accepts a bad subject"; ok
printf '# Title\n\nClean text.\n' > clean.md
git add clean.md
lefthook run pre-commit > /dev/null 2>&1 || fail "L0 refuses a clean staged file"; ok
refused() { # refused <file> <content> <expected output fragment>: L0 refuses that staged file, for that reason
  printf '%s\n' "$2" > "$1"
  git add "$1"
  if out=$(lefthook run pre-commit 2>&1); then fail "L0 accepts $1"; fi
  printf '%s\n' "$out" | grep -qi -- "$3" || fail "L0 refused $1, but not for '$3'"
  git rm -q --cached "$1"
  rm "$1"
}
# The key is split so the repo's own gitleaks scan does not flag this file.
refused leak.txt "$(printf 'AKIA%s' 'Z3MX7LQPHT4VWKYB')" 'leaks found'; ok
refused bad.sh "$(printf '#!/bin/sh\necho $1')" 'SC2086'; ok
refused bad.yml 'a: [1,' 'syntax error'; ok
refused bad.md "$(printf '# T\n## Skipped blank line')" 'MD022'; ok
refused typo.md "$(printf '# Title\n\nTeh text.')" 'should be'; ok
# L1 runs typos without a path: it must read the hidden folders the hook reads.
mkdir -p .claude/rules
printf '%s rule.\n' "T""eh" > .claude/rules/x.md
mise x -- typos > /dev/null 2>&1 && fail "typos without a path skips .claude/"; ok
rm .claude/rules/x.md
# typos skips the French docs that typos.toml excludes, even when passed by name; the same text
# is refused elsewhere. The word is split so the repo's own typos scan does not flag this file.
french=$(printf '# Titre\n\nTexte %s la page.' "s""ur")
refused notes-fr.md "$french" 'should be'; ok
mkdir -p docs/architecture/diagrams docs/decisions
printf '%s\n' "$french" > docs/architecture/diagrams/notes-fr.md
git add docs/architecture/diagrams/notes-fr.md
lefthook run pre-commit > /dev/null 2>&1 || fail "L0 checks a French doc that typos.toml excludes"; ok
git rm -q --cached docs/architecture/diagrams/notes-fr.md
printf -- '- [0099](0099-x.md)\n' > docs/decisions/README.md
refused docs/decisions/0099-x.md "$(printf '# ADR 0099 — X\n\n- **Status**: Accepted\n- **Date**: 2026-12-22\n\n## Context')" "'## Decision' missing"; ok
refused docs/decisions/17-x.md '# X' 'file name is not'; ok
git add docs/decisions/README.md
lefthook run pre-commit > /dev/null 2>&1 || fail "L0 checks the ADR index as an ADR"; ok

echo "test-local-ci: $n checks passed"
