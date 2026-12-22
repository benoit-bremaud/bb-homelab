# Local CI (#171, ADR 0016, skill local-ci): L0 `fast` on commit, L1 `check` on push (and on
# Forgejo Actions later, #292), L2 `gate` before every merge, attested; `merge` refuses without it.
# Run every recipe as `mise x -- just <recipe>` so the pinned tools of mise.toml are on PATH.
# CI-only, kept on GitHub until #314: codeql, dependency-review, scorecard (they need GitHub).

set shell := ["sh", "-eu", "-c"]

default: check

# Once per clone: the pinned toolchain and the git hooks
setup:
    mise install
    mise x -- lefthook install

# L0 — pre-commit checks on the staged files (< 10 s)
fast:
    lefthook run pre-commit

lint:
    shellcheck $(git ls-files '*.sh')
    yamllint -c .yamllint.yaml .
    markdownlint-cli2 "**/*.md"
    lychee --offline --no-progress .
    for f in services/*/docker-compose.yml; do docker compose -f "$f" config -q --no-interpolate; done

secrets:
    gitleaks git --redact --no-banner .

test:
    sh scripts/test-local-ci.sh

# L1 — pre-push (< 3 min)
check: lint secrets test

# L2 — pre-merge, on the pushed head (5–15 min). Ends with the attestation (ADR-0003): signed note
# + commit status `gate` on the head SHA captured before the first check. Do not touch the tree meanwhile.
gate:
    #!/bin/sh
    set -eu
    [ -z "$(git status --porcelain)" ] || { echo "gate: the working tree has uncommitted changes" >&2; exit 1; }
    head=$(git rev-parse HEAD)
    echo "gate: head $head"
    just check
    command -v sonar-scanner > /dev/null || { echo "gate: sonar-scanner not on PATH (system tool, skill local-ci rule 2)" >&2; exit 1; }
    sonar-scanner -Dsonar.qualitygate.wait=true
    rc=0
    for image in $(sh scripts/service-images.sh services/*/docker-compose.yml); do
      trivy image --quiet --platform linux/arm64 --scanners vuln --severity CRITICAL \
        --ignore-unfixed --exit-code 1 --ignorefile .trivyignore.yaml "$image" || rc=1
    done
    [ "$rc" -eq 0 ] || { echo "gate: Trivy found unwaived Critical CVEs (.trivyignore.yaml, #219)" >&2; exit 1; }
    sh scripts/attest.sh write gate "$head"

# Merge a PR only when its exact head SHA carries the gate attestation (ADR-0003); GitHub or
# Forgejo origin, body filtered against co-author trailers: scripts/merge-pr.sh
merge pr:
    sh scripts/merge-pr.sh {{quote(pr)}}

# Read-only health of the Pi: containers and the appdata mount
qa-pi:
    ssh benoit@bb-homelab 'docker ps --format "table {{{{.Names}}\t{{{{.Status}}" && findmnt /mnt/appdata'
