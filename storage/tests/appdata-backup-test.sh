#!/usr/bin/env bash
#
# Test of scripts/appdata-backup.sh (#344) with stubbed `docker` and `curl`:
# a normal run pauses, copies, resumes and sends the heartbeat; a failed pause
# restarts the container (a timed-out freeze can leave it frozen while Docker
# reports it running) and exits non-zero without archive or heartbeat, also
# when the restart itself fails; a failed unpause restarts too, and a signal
# during the pause still resumes the container. Runs as any user
# (`bash storage/tests/appdata-backup-test.sh`).

set -euo pipefail

SCRIPT="$(cd "$(dirname "$0")/.." && pwd)/scripts/appdata-backup.sh"
T="$(mktemp -d)"
trap 'rm -rf "${T}"' EXIT

fail() { printf 'FAIL: %s\n' "$*" >&2; cat "${T}/out" >&2 2>/dev/null || true; exit 1; }
pass() { printf 'ok - %s\n' "$*"; }
count() { find "${T}/backups" -name 'svc-*.tar.gz' | wc -l; }

mkdir -p "${T}/bin" "${T}/backups"
# docker stub: logs its subcommand; `ps` lists the container, `cp` writes a
# file into the destination, `pause` / `unpause` / `restart` fail on
# FAIL_PAUSE / FAIL_UNPAUSE / FAIL_RESTART, `pause` sleeps on SLOW_PAUSE.
cat > "${T}/bin/docker" <<EOF
#!/bin/sh
echo "\$1" >> "${T}/calls"
case "\$1" in
  ps) echo bb-homelab-svc ;;
  pause) [ -z "\${SLOW_PAUSE:-}" ] || { touch "${T}/pausing"; sleep 2; }
    [ -z "\${FAIL_PAUSE:-}" ] || { echo "timeout of 10s reached waiting for the cgroup to freeze" >&2; exit 1; } ;;
  unpause) [ -z "\${FAIL_UNPAUSE:-}" ] || exit 1 ;;
  restart) [ -z "\${FAIL_RESTART:-}" ] || exit 1 ;;
  cp) echo data > "\$4/kuma.db" ;;
esac
exit 0
EOF
printf '#!/bin/sh\ncat > /dev/null\necho ping >> "%s/calls"\n' "${T}" > "${T}/bin/curl"
chmod +x "${T}/bin/"*

run() {
  rm -f "${T}/calls"
  PATH="${T}/bin:${PATH}" BACKUP_DIR="${T}/backups" KUMA_PUSH_URL="https://kuma.example/push" \
    bash "${SCRIPT}" svc bb-homelab-svc /app/data > "${T}/out" 2>&1
}
calls() { tr '\n' ' ' < "${T}/calls"; }

run || fail "normal run exited non-zero"
[ "$(calls)" = "ps pause cp unpause ping " ] || fail "unexpected calls: $(calls)"
[ "$(count)" = "1" ] || fail "normal run made $(count) archives"
pass "normal run pauses, copies, resumes and sends the heartbeat"

if FAIL_PAUSE=1 run; then fail "run succeeded although pause failed"; fi
[ "$(calls)" = "ps pause restart " ] || fail "unexpected calls after a failed pause: $(calls)"
[ "$(count)" = "1" ] || fail "an archive was written after a failed pause"
grep -q 'restarting bb-homelab-svc' "${T}/out" || fail "restart not logged"
pass "failed pause restarts the container, no archive, no heartbeat"

if FAIL_PAUSE=1 FAIL_RESTART=1 run; then fail "run succeeded although pause and restart failed"; fi
[ "$(calls)" = "ps pause restart " ] || fail "unexpected calls after a failed restart: $(calls)"
grep -q 'run: docker restart bb-homelab-svc' "${T}/out" || fail "manual restart hint missing"
pass "failed restart is reported with the manual command"

if FAIL_UNPAUSE=1 run; then fail "run succeeded although unpause failed"; fi
[ "$(calls)" = "ps pause cp unpause unpause restart " ] \
  || fail "unexpected calls after a failed unpause: $(calls)"
pass "failed unpause restarts the container, no heartbeat"

rm -f "${T}/calls"
# Started directly (not through run) so the signal reaches the script itself.
SLOW_PAUSE=1 PATH="${T}/bin:${PATH}" BACKUP_DIR="${T}/backups" \
  bash "${SCRIPT}" svc bb-homelab-svc /app/data > "${T}/out" 2>&1 &
until [ -f "${T}/pausing" ]; do sleep 0.1; done
kill -TERM "$!"
if wait "$!"; then fail "run succeeded although it was killed"; fi
[ "$(calls)" = "ps pause unpause " ] || fail "unexpected calls after a signal during pause: $(calls)"
pass "signal during the pause still resumes the container"
