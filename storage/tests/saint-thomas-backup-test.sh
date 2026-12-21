#!/usr/bin/env bash
#
# Test of scripts/saint-thomas-backup.sh (#348) with a stubbed `curl` and a
# fake data tree: only data/ is archived, archives are 0640, rotation keeps
# the newest KEEP archives, a suspicious push URL drops only the heartbeat,
# and an unsafe backup dir or a missing source stops the run without a
# heartbeat. Runs as any user (`bash storage/tests/saint-thomas-backup-test.sh`).

set -euo pipefail

SCRIPT="$(cd "$(dirname "$0")/.." && pwd)/scripts/saint-thomas-backup.sh"
T="$(mktemp -d)"
trap 'rm -rf "${T}"' EXIT

fail() { printf 'FAIL: %s\n' "$*" >&2; cat "${T}/out" >&2 2>/dev/null || true; exit 1; }
pass() { printf 'ok - %s\n' "$*"; }
count() { find "${T}/backups" -name 'saint-thomas-*.tar.gz' | wc -l; }

mkdir -p "${T}/bin" "${T}/backups" "${T}/src/data/sub" "${T}/src/secrets" "${T}/src/model"
chmod 755 "${T}/backups"
echo state > "${T}/src/data/sub/state.json"
echo token > "${T}/src/secrets/token"
echo weights > "${T}/src/model/weights"
printf '#!/bin/sh\ncat > /dev/null\necho ping >> "%s/calls"\n' "${T}" > "${T}/bin/curl"
chmod +x "${T}/bin/curl"

run() {
  rm -f "${T}/calls"
  PATH="${T}/bin:${PATH}" SRC_PARENT="${T}/src" BACKUP_DIR="${DIR:-${T}/backups}" \
    ARCHIVE_GROUP="$(id -gn)" KEEP=2 \
    KUMA_PUSH_URL="${URL:-https://status.example:443/api/push/AbC123?status=up&msg=OK&ping=}" \
    bash "${SCRIPT}" > "${T}/out" 2>&1
}

run || fail "normal run exited non-zero"
A="$(find "${T}/backups" -name 'saint-thomas-*.tar.gz')"
[ "$(tar -tzf "${A}" | sort | tr '\n' ' ')" = "data/ data/sub/ data/sub/state.json " ] \
  || fail "archive content: $(tar -tzf "${A}" | tr '\n' ' ')"
[ "$(stat -c %a "${A}")" = "640" ] || fail "archive mode is $(stat -c %a "${A}")"
[ "$(cat "${T}/calls")" = "ping" ] || fail "no heartbeat after a good run"
pass "only data/ archived, mode 0640, heartbeat sent"

sleep 1; run; sleep 1; run
NEWEST="$(find "${T}/backups" -name 'saint-thomas-*.tar.gz' | sort | tail -n 1)"
# An archive aged into the future must not make rotation drop the newest one.
touch -d '2099-01-01' "$(find "${T}/backups" -name 'saint-thomas-*.tar.gz' | sort | head -n 1)"
sleep 1; run
[ "$(count)" = "2" ] || fail "rotation kept $(count) archives, expected 2"
[ -e "${NEWEST}" ] || fail "rotation removed the newest previous archive"
pass "rotation keeps the newest KEEP archives by name"

URL=$'https://status.example/api/push/x"\noutput = "/tmp/pwned' run \
  || fail "a refused URL stopped the backup"
grep -q 'unexpected characters' "${T}/out" || fail "refused URL not reported"
[ ! -e "${T}/calls" ] || fail "heartbeat sent with a refused URL"
pass "suspicious push URL refused, archive still made, no heartbeat"

chmod 775 "${T}/backups"
if run; then fail "run accepted a group-writable backup dir"; fi
grep -q 'not be group/other-writable' "${T}/out" || fail "group-writable dir not reported"
[ ! -e "${T}/calls" ] || fail "heartbeat sent with an unsafe backup dir"
chmod 755 "${T}/backups"
ln -s "${T}/backups" "${T}/link"
if DIR="${T}/link" run; then fail "run accepted a symlinked backup dir"; fi
pass "unsafe backup dir refused without heartbeat"

rm -rf "${T}/src/data"
if run; then fail "run succeeded without a data directory"; fi
[ ! -e "${T}/calls" ] || fail "heartbeat sent although the source is missing"
pass "missing source fails without heartbeat"
