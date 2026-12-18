#!/bin/sh
#
# Tests for scripts/notify (issue #338). No network: a stub `curl` first
# in PATH records its arguments and stdin, then exits with $STUB_EXIT.
#
# Usage: sh services/ntfy/scripts/test-notify.sh

set -eu

HERE="$(cd "$(dirname "$0")" && pwd)"
NOTIFY="${HERE}/notify"
WORK="$(mktemp -d)"
trap 'rm -rf "${WORK}"' EXIT

mkdir -p "${WORK}/bin"
cat > "${WORK}/bin/curl" <<'EOF'
#!/bin/sh
printf '%s\n' "$@" > "${WORK}/args"
cat > "${WORK}/stdin"
exit "${STUB_EXIT:-0}"
EOF
chmod +x "${WORK}/bin/curl"
printf 'tk_testtoken123\n' > "${WORK}/token"

export WORK PATH="${WORK}/bin:${PATH}" NTFY_TOKEN_FILE="${WORK}/token"
unset NTFY_URL STUB_EXIT || true

pass=0
fail=0
ok() { pass=$((pass + 1)); }
ko() { fail=$((fail + 1)); printf 'FAIL: %s\n' "$1" >&2; }
# check <name> <command...>: the command must succeed.
check() { name="$1"; shift; if "$@"; then ok; else ko "${name}"; fi; }
# refute <name> <command...>: the command must fail.
refute() { name="$1"; shift; if "$@"; then ko "${name}"; else ok; fi; }

# expect <name> <exit-code> <notify args...>
expect() {
  name="$1"; want="$2"; shift 2
  rm -f "${WORK}/args" "${WORK}/stdin"
  got=0
  sh "${NOTIFY}" "$@" >/dev/null 2>"${WORK}/err" || got=$?
  if [ "${got}" -eq "${want}" ]; then ok; else ko "${name}: exit ${got}, want ${want}"; fi
}

has_arg() { grep -qxF -- "$1" "${WORK}/args"; }

# Happy path: URL, body, headers, token on stdin only.
expect "publish" 0 -t "Backup" -p high -T warning homelab-alerts "n8n backup failed"
check "default URL" has_arg "http://127.0.0.1:2586/homelab-alerts"
check "message body" has_arg "n8n backup failed"
check "title header" has_arg "Title: Backup"
check "priority header" has_arg "Priority: high"
check "tags header" has_arg "Tags: warning"
check "token on stdin" grep -qF 'header = "Authorization: Bearer tk_testtoken123"' "${WORK}/stdin"
refute "token leaked into argv" grep -qF tk_testtoken123 "${WORK}/args"

# Minimal call: no optional header, custom URL with trailing slash.
NTFY_URL="http://bb-homelab:2586/" expect "minimal" 0 homelab-test "hello"
check "custom URL" has_arg "http://bb-homelab:2586/homelab-test"
refute "unexpected title header" grep -q '^Title:' "${WORK}/args"

# A newline in the title cannot inject a header.
expect "title newline" 0 -t "$(printf 'a\nPriority: 5')" homelab-test "x"
check "title flattened" has_arg "Title: aPriority: 5"
refute "header injected" has_arg "Priority: 5"

# Sad paths: rejected before curl runs.
expect "no args" 2
expect "one arg" 2 homelab-test
expect "bad topic" 2 "../etc" "x"
expect "topic with space" 2 "a b" "x"
expect "long topic" 2 "$(printf '%065d' 0)" "x"
expect "empty message" 2 homelab-test ""
expect "bad priority" 2 -p 9 homelab-test "x"
refute "curl ran on invalid input" test -e "${WORK}/args"

NTFY_TOKEN_FILE="${WORK}/missing" expect "missing token file" 2 homelab-test "x"
printf 'secret\n' > "${WORK}/bad-token"
NTFY_TOKEN_FILE="${WORK}/bad-token" expect "not a tk_ token" 2 homelab-test "x"

# Server error: curl fails, notify exits 1.
STUB_EXIT=22 expect "server error" 1 homelab-test "x"

printf '%s passed, %s failed\n' "${pass}" "${fail}"
[ "${fail}" -eq 0 ]
