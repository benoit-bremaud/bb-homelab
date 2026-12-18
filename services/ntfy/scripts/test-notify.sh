#!/bin/sh
#
# Tests for scripts/notify.sh (issue #338). No network: a stub `curl` first
# in PATH records its arguments and stdin, then exits with $STUB_EXIT.
#
# Usage: sh services/ntfy/scripts/test-notify.sh

set -eu

HERE="$(cd "$(dirname "$0")" && pwd)"
NOTIFY="${HERE}/notify.sh"
WORK="$(mktemp -d)"
trap 'rm -rf "${WORK}"' EXIT

mkdir -p "${WORK}/bin" "${WORK}/home"
cat > "${WORK}/bin/curl" <<'EOF'
#!/bin/sh
printf '%s\n' "$@" > "${WORK}/args"
cat > "${WORK}/stdin"
exit "${STUB_EXIT:-0}"
EOF
chmod +x "${WORK}/bin/curl"
printf 'tk_testtoken123\n' > "${WORK}/token"

export WORK PATH="${WORK}/bin:${PATH}" HOME="${WORK}/home"
unset NTFY_URL NTFY_TOKEN_FILE STUB_EXIT || true

pass=0
fail=0
ok() { pass=$((pass + 1)); }
ko() { fail=$((fail + 1)); printf 'FAIL: %s\n' "$1" >&2; }
# check <name> <command...>: the command must succeed.
check() { name="$1"; shift; if "$@"; then ok; else ko "${name}"; fi; }
# refute <name> <command...>: the command must fail.
refute() { name="$1"; shift; if "$@"; then ko "${name}"; else ok; fi; }

# Per-case environment, reset after each expect: E_URL (NTFY_URL),
# E_TOKEN (NTFY_TOKEN_FILE, default the test token; "unset" leaves it
# unset), E_STUB (curl stub exit code).
E_URL=""
E_TOKEN=""
E_STUB=""

# expect <name> <exit-code> <stderr-substring|""> <notify args...>
# Runs notify in a subshell, so no variable leaks into the next case.
# Exit 2 (bad input) must also mean curl never ran.
expect() {
  name="$1"; want="$2"; errsub="$3"; shift 3
  rm -f "${WORK}/args" "${WORK}/stdin"
  got=0
  (
    if [ -n "${E_URL}" ]; then NTFY_URL="${E_URL}"; export NTFY_URL; fi
    if [ "${E_TOKEN}" != "unset" ]; then
      NTFY_TOKEN_FILE="${E_TOKEN:-${WORK}/token}"; export NTFY_TOKEN_FILE
    fi
    STUB_EXIT="${E_STUB:-0}"; export STUB_EXIT
    exec sh "${NOTIFY}" "$@"
  ) >/dev/null 2>"${WORK}/err" || got=$?
  E_URL=""; E_TOKEN=""; E_STUB=""
  if [ "${got}" -ne "${want}" ]; then
    ko "${name}: exit ${got}, want ${want}"; return 0
  fi
  if [ -n "${errsub}" ] && ! grep -qF -- "${errsub}" "${WORK}/err"; then
    ko "${name}: stderr lacks '${errsub}'"; return 0
  fi
  if [ "${want}" -eq 2 ] && [ -e "${WORK}/args" ]; then
    ko "${name}: curl ran on invalid input"; return 0
  fi
  ok
}

has_arg() { grep -qxF -- "$1" "${WORK}/args"; }
repeat() { printf "%${2}s" "" | tr ' ' "$1"; }

# Happy path: URL, body, headers, curl flags, token on stdin only.
expect "publish" 0 "" -t "Backup" -p high -T warning homelab-alerts "n8n backup failed"
check "default URL" has_arg "http://127.0.0.1:2586/homelab-alerts"
check "message body" has_arg "n8n backup failed"
check "title header" has_arg "Title: Backup"
check "priority header" has_arg "Priority: high"
check "tags header" has_arg "Tags: warning"
check "fail on HTTP error" has_arg "-fsS"
check "config from stdin" has_arg "-K"
check "config file is stdin" test "$(grep -A1 -xF -- -K "${WORK}/args" | tail -n 1)" = "-"
check "token on stdin" grep -qxF 'header = "Authorization: Bearer tk_testtoken123"' "${WORK}/stdin"
refute "token leaked into argv" grep -qF tk_testtoken123 "${WORK}/args"

# Minimal call: no optional header, custom URL with trailing slash.
E_URL="http://bb-homelab:2586/"
expect "minimal" 0 "" homelab-test "hello"
check "custom URL" has_arg "http://bb-homelab:2586/homelab-test"
refute "unexpected title header" grep -q '^Title:' "${WORK}/args"

# A newline in the title or tags cannot inject a header.
expect "title newline" 0 "" -t "$(printf 'a\nPriority: 5')" homelab-test "x"
check "title flattened" has_arg "Title: aPriority: 5"
refute "header injected by title" has_arg "Priority: 5"
expect "tags newline" 0 "" -T "$(printf 'warning\r\nTitle: x')" homelab-test "x"
check "tags flattened" has_arg "Tags: warningTitle: x"
refute "header injected by tags" has_arg "Title: x"

# Accepted priorities and topic length boundary.
for p in 1 5 min low default high max urgent; do
  expect "priority ${p}" 0 "" -p "${p}" homelab-test "x"
done
expect "64-char topic" 0 "" "$(repeat a 64)" "x"

# A token surrounded by blanks is trimmed.
printf '  tk_spaced \n' > "${WORK}/spaced-token"
E_TOKEN="${WORK}/spaced-token"
expect "token trimmed" 0 "" homelab-test "x"
check "trimmed token on stdin" grep -qxF 'header = "Authorization: Bearer tk_spaced"' "${WORK}/stdin"

# Default token file under $HOME.
mkdir -p "${HOME}/.config/bb-homelab"
printf 'tk_fromhome\n' > "${HOME}/.config/bb-homelab/ntfy-token"
E_TOKEN="unset"
expect "default token file" 0 "" homelab-test "x"
check "home token on stdin" grep -qF 'Bearer tk_fromhome"' "${WORK}/stdin"

# A long message is cut to 4000 bytes, never across a UTF-8 character.
expect "long message" 0 "" homelab-test "$(repeat a 5000)"
check "cut to 4000 bytes" has_arg "$(repeat a 4000)"
expect "long UTF-8 message" 0 "" homelab-test "$(repeat a 3999)ééé"
check "cut before a split character" has_arg "$(repeat a 3999)"
# Without a working iconv, the raw cut is sent, never an empty body.
printf '#!/bin/sh\nexit 127\n' > "${WORK}/bin/iconv"
chmod +x "${WORK}/bin/iconv"
expect "long message without iconv" 0 "" homelab-test "$(repeat a 5000)"
check "raw cut kept without iconv" has_arg "$(repeat a 4000)"
rm -f "${WORK}/bin/iconv"

# Sad paths: rejected before curl runs (exit 2, checked by expect).
expect "no args" 2 "usage:"
expect "one arg" 2 "usage:" homelab-test
expect "three args" 2 "usage:" homelab-test "x" "y"
expect "unknown option" 2 "usage:" -x homelab-test "x"
expect "option without value" 2 "usage:" -t
expect "empty topic" 2 "invalid topic" "" "x"
expect "bad topic" 2 "invalid topic" "../etc" "x"
expect "topic with space" 2 "invalid topic" "a b" "x"
expect "long topic" 2 "longer than 64" "$(repeat a 65)" "x"
expect "empty message" 2 "empty message" homelab-test ""
expect "priority 0" 2 "invalid priority" -p 0 homelab-test "x"
expect "priority 6" 2 "invalid priority" -p 6 homelab-test "x"

E_TOKEN="${WORK}/missing"
expect "missing token file" 2 "token file not readable" homelab-test "x"
printf 'secret\n' > "${WORK}/bad-token"
E_TOKEN="${WORK}/bad-token"
expect "not a tk_ token" 2 "does not hold" homelab-test "x"
printf 'tk_a"b\n' > "${WORK}/quote-token"
E_TOKEN="${WORK}/quote-token"
expect "quote in token" 2 "does not hold" homelab-test "x"
printf 'tk_\n' > "${WORK}/empty-token"
E_TOKEN="${WORK}/empty-token"
expect "bare tk_ prefix" 2 "does not hold" homelab-test "x"

# Server error: curl fails, notify exits 1.
E_STUB=22
expect "server error" 1 "publish to homelab-test failed" homelab-test "x"

printf '%s passed, %s failed\n' "${pass}" "${fail}"
[ "${fail}" -eq 0 ]
