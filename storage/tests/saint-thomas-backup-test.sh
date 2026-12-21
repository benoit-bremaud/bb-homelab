#!/usr/bin/env bash
#
# Test of scripts/saint-thomas-backup.sh (#348) with a stubbed `curl` and a
# fake data tree: only data/ is archived, archives are 0600, rotation keeps
# KEEP archives, a suspicious push URL and a missing source stop the run
# without a heartbeat. Runs as any user (`bash storage/tests/saint-thomas-backup-test.sh`).

set -euo pipefail

SCRIPT="$(cd "$(dirname "$0")/.." && pwd)/scripts/saint-thomas-backup.sh"
T="$(mktemp -d)"
trap 'rm -rf "${T}"' EXIT

fail() { printf 'FAIL: %s\n' "$*" >&2; cat "${T}/out" >&2 2>/dev/null || true; exit 1; }
pass() { printf 'ok - %s\n' "$*"; }

mkdir -p "${T}/bin" "${T}/backups" "${T}/src/data/sub" "${T}/src/secrets" "${T}/src/model"
echo state > "${T}/src/data/sub/state.json"
echo token > "${T}/src/secrets/token"
echo weights > "${T}/src/model/weights"
printf '#!/bin/sh\ncat > /dev/null\necho ping >> "%s/calls"\n' "${T}" > "${T}/bin/curl"
chmod +x "${T}/bin/curl"

run() {
  rm -f "${T}/calls"
  PATH="${T}/bin:${PATH}" SRC_PARENT="${T}/src" BACKUP_DIR="${T}/backups" \
    ARCHIVE_OWNER="$(id -un)" KEEP=2 \
    KUMA_PUSH_URL="${URL:-https://status.example:443/api/push/AbC123?status=up&msg=OK&ping=}" \
    bash "${SCRIPT}" > "${T}/out" 2>&1
}

run || fail "normal run exited non-zero"
A="$(find "${T}/backups" -name 'saint-thomas-*.tar.gz')"
[ "$(tar -tzf "${A}" | sort | tr '\n' ' ')" = "data/ data/sub/ data/sub/state.json " ] \
  || fail "archive content: $(tar -tzf "${A}" | tr '\n' ' ')"
[ "$(stat -c %a "${A}")" = "600" ] || fail "archive mode is $(stat -c %a "${A}")"
[ "$(cat "${T}/calls")" = "ping" ] || fail "no heartbeat after a good run"
pass "only data/ archived, mode 0600, heartbeat sent"

sleep 1; run; sleep 1; run
[ "$(find "${T}/backups" -name 'saint-thomas-*.tar.gz' | wc -l)" = "2" ] \
  || fail "rotation kept $(find "${T}/backups" -name 'saint-thomas-*.tar.gz' | wc -l) archives, expected 2"
pass "rotation keeps KEEP archives"

if URL=$'https://status.example/api/push/x"\noutput = "/tmp/pwned' run; then
  fail "run accepted a push URL with a newline"
fi
[ ! -e "${T}/calls" ] || fail "heartbeat sent with a refused URL"
pass "suspicious push URL refused, no heartbeat"

rm -rf "${T}/src/data"
if run; then fail "run succeeded without a data directory"; fi
[ ! -e "${T}/calls" ] || fail "heartbeat sent although the source is missing"
pass "missing source fails without heartbeat"
