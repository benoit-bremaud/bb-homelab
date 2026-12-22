#!/usr/bin/env bash
#
# Test of scripts/appdata-backup.sh (#344) with stubbed `docker` and `curl`:
# a normal run pauses, copies, resumes and sends the heartbeat; a failed pause
# restarts the container (a timed-out freeze can leave it frozen while Docker
# reports it running) and exits non-zero without archive or heartbeat, also
# when the restart itself fails. Runs as any user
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
# file into the destination, `pause` / `restart` fail on FAIL_PAUSE /
# FAIL_RESTART.
cat > "${T}/bin/docker" <<EOF
#!/bin/sh
echo "\$1" >> "${T}/calls"
case "\$1" in
  ps) echo bb-homelab-svc ;;
  pause) [ -z "\${FAIL_PAUSE:-}" ] || { echo "timeout of 10s reached waiting for the cgroup to freeze" >&2; exit 1; } ;;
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
