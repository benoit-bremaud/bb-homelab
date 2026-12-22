# Local checks for bb-homelab. Tools are pinned in mise.toml / mise.lock:
#   mise install --locked && mise x -- just gate
#
# Levels follow ADR 0016 (docs/decisions/0016-hardened-ci-baseline.md).
# `check` holds only part of the controls the ADR lists for that level.

set shell := ["bash", "-euo", "pipefail", "-c"]

# Evaluated once, before any recipe runs.
head := `git rev-parse HEAD`
pi_host := env("PI_HOST", "benoit@bb-homelab")

# List the recipes
default:
    @just --list

# Secrets and linters; needs no server and no token
check: secrets shell yaml markdown

# Pre-merge gate: check, then the SonarQube quality gate, on a clean HEAD
gate: _clean check sonar
    #!/usr/bin/env bash
    set -euo pipefail
    now="$(git rev-parse HEAD)"
    if [[ "$now" != "{{ head }}" || -n "$(git status --porcelain)" ]]; then
        echo "gate: HEAD or the working tree changed during the run, run it again" >&2
        exit 1
    fi
    echo "gate: PASSED on {{ head }}"

# gitleaks on the full history of every ref
secrets:
    #!/usr/bin/env bash
    set -euo pipefail
    if [[ "$(git rev-parse --is-shallow-repository)" == "true" ]]; then
        echo "secrets: shallow clone, run 'git fetch --unshallow' first" >&2
        exit 1
    fi
    gitleaks git . --log-opts=--all --redact --verbose --no-banner

# shellcheck, same options as .github/workflows/shellcheck.yml
shell:
    git ls-files -z '*.sh' | xargs -0 -r shellcheck -e SC1091

# yamllint with .yamllint.yaml (warnings do not fail)
yaml:
    git ls-files -z '*.yml' '*.yaml' | xargs -0 -r yamllint -c .yamllint.yaml

# markdownlint-cli2 with .markdownlint-cli2.jsonc
markdown:
    git ls-files -z '*.md' | xargs -0 -r markdownlint-cli2

# SonarQube scan, waits for the quality gate (server on the dev machine only)
sonar:
    #!/usr/bin/env bash
    set -euo pipefail
    command -v sonar-scanner >/dev/null || { echo "sonar: sonar-scanner not found" >&2; exit 1; }
    token_file="${XDG_CONFIG_HOME:-$HOME/.config}/sonarqube/analysis-token"
    if [[ -z "${SONAR_TOKEN:-}" ]]; then
        [[ -r "$token_file" ]] || { echo "sonar: set SONAR_TOKEN or create $token_file" >&2; exit 1; }
        SONAR_TOKEN="$(<"$token_file")"
    fi
    export SONAR_TOKEN
    sonar-scanner -Dsonar.qualitygate.wait=true

# Read-only health check of the Pi: containers and the appdata mount
qa-pi:
    #!/usr/bin/env bash
    set -euo pipefail
    ssh -o BatchMode=yes -o ConnectTimeout=10 "{{ pi_host }}" bash -s <<'REMOTE'
    set -euo pipefail
    status="$(docker ps --format '{{{{.Names}}: {{{{.Status}}' | sort)"
    echo "$status"
    findmnt /mnt/appdata
    if grep -E 'unhealthy|Restarting' <<<"$status" >/dev/null; then
        echo "qa-pi: unhealthy or restarting container" >&2
        exit 1
    fi
    REMOTE

# The gate reports on a SHA, so everything it scans must be committed
_clean:
    #!/usr/bin/env bash
    set -euo pipefail
    if [[ -n "$(git status --porcelain)" ]]; then
        echo "gate: uncommitted changes, commit or stash them first" >&2
        git status --short >&2
        exit 1
    fi
    echo "gate: running on {{ head }}"
