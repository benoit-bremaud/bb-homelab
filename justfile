# Local CI (#171, ADR 0016, skill local-ci): L0 `fast` on commit, L1 `check` and `test-docker` on
# push (`check` alone on Forgejo Actions later, #292), L2 `gate` before every merge, attested;
# `merge` refuses without it.
# Run every recipe as `mise x -- just <recipe>` so the pinned tools of mise.toml are on PATH.
# CI-only, kept on GitHub until #314: codeql, dependency-review, scorecard (they need GitHub).
# ADR 0016 checks not here yet: image digest pinning (#352), actionlint and zizmor (#292),
# ansible-lint (#289), key and large-file guard and commitlint on the branch's commits (#375).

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
    typos
    for f in services/*/docker-compose.yml; do docker compose -f "$f" config -q --no-interpolate; done

# Secrets on the full history, and no tracked env file but the .env.example templates
secrets:
    gitleaks git --redact --no-banner .
    envs=$(git ls-files '.env*' '**/.env*' '*.env' '**/*.env' | grep -v '\.env\.example$' || true); [ -z "$envs" ] || { echo "secrets: tracked env file: $envs" >&2; exit 1; }

# The scan guards future Dockerfiles and lockfiles: the repo has none today, and Trivy has no compose check.
# Secrets are gitleaks' job (Trivy would also read a gitignored .env). Nested agent worktrees are
# other branches, scanned from their own checkout. Needs the network when the cached CVE database is
# missing or expired (about daily).
# Trivy on the repo files: misconfigurations, then known CVEs; HIGH and CRITICAL only
scan:
    trivy config --quiet --exit-code 1 --severity HIGH,CRITICAL --skip-dirs .claude/worktrees --ignorefile .trivyignore.yaml .
    trivy fs --quiet --scanners vuln --exit-code 1 --severity HIGH,CRITICAL --skip-dirs .claude/worktrees --ignorefile .trivyignore.yaml .

# Repo rules: the branch name, a README.md in every tracked service folder, the ADR format
rules:
    sh scripts/check-branch-name.sh
    missing=$(for s in $(git ls-files 'services/*/*' | cut -d/ -f2 | sort -u); do git ls-files --error-unmatch "services/$s/README.md" > /dev/null 2>&1 || echo "services/$s"; done); [ -z "$missing" ] || { echo "rules: service without README.md:" $missing >&2; exit 1; }
    sh scripts/check-adr.sh $(git ls-files 'docs/decisions/*.md' ':!docs/decisions/README.md')

# Every test suite but the Docker one: the local CI wiring, then the backup scripts' suites
test:
    sh scripts/test-local-ci.sh
    for t in $(git ls-files 'storage/tests/*-test.sh' 'services/*/tests/*-test.sh' ':!services/caddy/tests/tailnet-filter-test.sh'); do bash "$t"; done

# Apart from `check`, which will run in a CI job without a Docker socket (#292). Run by the
# pre-push hook and by `gate`.
# The Caddy tailnet filter, against a real Caddy container (needs Docker)
test-docker:
    bash services/caddy/tests/tailnet-filter-test.sh

# L1 — pre-push (< 3 min)
check: lint secrets scan rules test

# Signed note + commit status `gate` on the head SHA captured before the first check (ADR-0003);
# the tree must be clean and the head pushed. Do not touch the tree meanwhile.
# L2 — pre-merge, on the pushed head (5–15 min): L1, the Docker test, SonarQube, Trivy on the images, attestation
gate:
    #!/bin/sh
    set -eu
    [ -z "$(git status --porcelain)" ] || { echo "gate: the working tree has uncommitted changes" >&2; exit 1; }
    head=$(git rev-parse HEAD)
    echo "gate: head $head"
    just check
    just test-docker
    command -v sonar-scanner > /dev/null || { echo "gate: sonar-scanner not on PATH (system tool, skill local-ci rule 2)" >&2; exit 1; }
    sonar-scanner -Dsonar.qualitygate.wait=true
    images=$(sh scripts/service-images.sh services/*/docker-compose.yml)
    [ -n "$images" ] || { echo "gate: no service image to scan" >&2; exit 1; }
    rc=0
    for image in $images; do
      trivy image --quiet --platform linux/arm64 --scanners vuln --severity CRITICAL \
        --ignore-unfixed --exit-code 1 --ignorefile .trivyignore.yaml "$image" || rc=1
    done
    [ "$rc" -eq 0 ] || { echo "gate: Trivy failed (unwaived Critical CVE or scan error, see above; .trivyignore.yaml, #219)" >&2; exit 1; }
    sh scripts/attest.sh write gate "$head"

# GitHub or Forgejo origin, body filtered against co-author trailers: scripts/merge-pr.sh
# Merge a PR only when its exact head SHA carries the gate attestation (ADR-0003)
merge pr:
    sh scripts/merge-pr.sh {{quote(pr)}}

# Read-only health of the Pi: containers and the appdata mount
qa-pi:
    ssh benoit@bb-homelab 'docker ps --format "table {{{{.Names}}\t{{{{.Status}}" && findmnt /mnt/appdata'
