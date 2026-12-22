#!/usr/bin/env bash
#
# Test of the tailnet filter (#329): runs the real Caddyfile in the pinned
# Caddy image, in a throwaway container without network, and checks that every
# site refuses a client outside the tailnet except on its open paths, that a
# tailnet client keeps its access, that the admin pages answer only the admin
# PC, and that a second refusal added to `tailnet_only` (the CI runner,
# docs/security/threat-model-forgejo-runner.md) reaches every site.
# Needs bash and Docker (`bash services/caddy/tests/tailnet-filter-test.sh`).
#
# The client address is chosen by the address it connects to: each one sits on
# the container's loopback, so the source equals the destination. Upstreams are
# absent, except a PopCornTV API stub: a 502 means the filter let the request in.

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
CADDYFILE="${ROOT}/services/caddy/Caddyfile"
IMAGE="$(sh "${ROOT}/scripts/service-images.sh" "${ROOT}/services/caddy/docker-compose.yml")"
NAME="caddy-tailnet-filter-test-$$"
OUTSIDE=127.0.0.1 TAILNET=100.64.0.10 TAILNET6=fd7a:115c:a1e0::10 RUNNER=100.64.0.99
ADMIN=100.67.85.126 # the admin PC of the Caddyfile
# Outside too: LAN, Docker, both edges of 100.64.0.0/10, private and global IPv6.
FOREIGN="192.168.1.10 172.18.0.5 100.63.255.254 100.128.0.1 fd00::10 2001:db8::10"
T="$(mktemp -d)"
trap 'docker rm -f "${NAME}" > /dev/null 2>&1 || true; rm -rf "${T}"' EXIT

fail() { printf 'FAIL: %s\n' "$*" >&2; docker logs --tail 20 "${NAME}" >&2 2>/dev/null || true; exit 1; }
pass() { printf 'ok - %s\n' "$*"; }

mkdir -p "${T}/web/assets"
echo index > "${T}/web/index.html"
echo not-found > "${T}/web/404.html"
echo asset > "${T}/web/assets/app-1.js"
# shellcheck disable=SC2016  # {uri} is a Caddy placeholder
printf '{\n\tadmin off\n}\nhttp://:3000 {\n\trespond "api {uri}"\n}\n' > "${T}/api.Caddyfile"
# The same Caddyfile plus the refusal of the runner, right after the tailnet one.
awk -v ip="${RUNNER}" '{ print } $1 == "respond" && $2 == "@outside_tailnet" {
  print "\t@ci_runner {\n\t\tremote_ip " ip "\n\t\tnot host git.bb-homelab.local\n\t}\n\trespond @ci_runner 403" }' \
  "${CADDYFILE}" > "${T}/runner.Caddyfile"
grep -q '@ci_runner 403' "${T}/runner.Caddyfile" || fail "tailnet_only not found in the Caddyfile"

# NET_ADMIN only adds the test addresses to the container's own loopback.
docker run -d --name "${NAME}" --network none --cap-add NET_ADMIN \
  --sysctl net.ipv6.conf.all.disable_ipv6=0 \
  -v "${CADDYFILE}:/etc/caddy/Caddyfile:ro" -v "${T}:/test:ro" -v "${T}/web:/srv/popcorntv-web:ro" \
  "${IMAGE}" sh -ec "
    for a in ${TAILNET} ${TAILNET6} ${RUNNER} ${ADMIN} ${FOREIGN} 10.203.60.3; do ip addr add \$a dev lo; done
    caddy run --config /test/api.Caddyfile &
    exec caddy run --config /etc/caddy/Caddyfile" > /dev/null

# request <client address> <host> <path>: prints the status, keeps the headers and body
request() {
  docker exec "${NAME}" curl -sk -m 5 --path-as-is --compressed --resolve "$2:443:[$1]" \
    -D /tmp/headers -o /tmp/body -w '%{http_code}' "https://$2$3" || true
}
# expect <status> <client address> <host> <path> [text the headers or body must hold]
expect() {
  local got
  got="$(request "$2" "$3" "$4")"
  [ "${got}" = "$1" ] || fail "$3$4 from $2: ${got}, expected $1"
  [ -z "${5:-}" ] || docker exec "${NAME}" grep -qiF -- "$5" /tmp/headers /tmp/body \
    || fail "$3$4 from $2: '$5' missing"
}

SITES="$(docker exec "${NAME}" caddy adapt --config /etc/caddy/Caddyfile 2> /dev/null \
  | grep -o '"host":\[[^]]*\]' | grep -o '"[^":]*\.[^":]*"' | tr -d '"' | sort -u)" \
  || fail "no site found in the Caddyfile"
POP=popcorntv.bb-homelab.local
grep -qx "${POP}" <<< "${SITES}" || fail "${POP} not found in the Caddyfile"

# Ready once the API stub answers and every site has its certificate.
ready() {
  [ "$(request "${TAILNET}" "${POP}" /api/health)" = 200 ] || return 1
  for site in ${SITES}; do [ "$(request "${OUTSIDE}" "${site}" /)" != 000 ] || return 1; done
}
for try in $(seq 60); do
  ready && break
  [ "${try}" -lt 60 ] || fail "Caddy not ready"
  sleep 0.25
done

for site in ${SITES}; do
  expect 403 "${OUTSIDE}" "${site}" /
  expect 403 "${OUTSIDE}" "${site}" /some/path
done
expect 403 "${OUTSIDE}" penpot.bb-homelab.local /mailpit # a redir
pass "every site refuses a client outside the tailnet ($(wc -l <<< "${SITES}") sites)"

for client in ${FOREIGN}; do expect 403 "${client}" "${POP}" /; done
pass "LAN, Docker and other non-tailnet addresses are outside"

OPEN_PATHS="n8n/healthz jellyfin/health immich/api/server/ping status/api/entry-page
  status/api/push/token vaultwarden/alive home/api/healthcheck git/api/healthz penpot/readyz"
for site in ${SITES}; do
  # PopCornTV has an upstream stub: its open path is checked below.
  [ "${site}" = "${POP}" ] || grep -qE "(^| )${site%%.*}/" <<< "${OPEN_PATHS}" \
    || fail "${site}: no health path in OPEN_PATHS"
done
for open in ${OPEN_PATHS}; do
  expect 502 "${OUTSIDE}" "${open%%/*}.bb-homelab.local" "/${open#*/}"
done
pass "the open paths stay open outside the tailnet"

for site in ${SITES}; do
  [ "${site}" = "${POP}" ] || expect 502 "${TAILNET}" "${site}" /
done
pass "a tailnet client reaches every site"

for path in vaultwarden/admin vaultwarden/admin/users penpot/mailpit penpot/mailpit/; do
  expect 404 "${TAILNET}" "${path%%/*}.bb-homelab.local" "/${path#*/}"
done
expect 502 "${ADMIN}" vaultwarden.bb-homelab.local /admin
expect 302 "${ADMIN}" penpot.bb-homelab.local /mailpit
expect 502 "${ADMIN}" penpot.bb-homelab.local /mailpit/
pass "the admin pages answer only the admin PC"

for path in /index.html /nope /assets/app-1.js /assets/none.js /api /api/movies \
  '/api/x/..%2f..%2fetc' '/api/..%2fassets/app-1.js'; do
  expect 403 "${OUTSIDE}" "${POP}" "${path}"
done
expect 200 "${OUTSIDE}" "${POP}" /api/health "api /health"
pass "PopCornTV refuses every path but /api/health outside the tailnet"

for client in "${TAILNET}" "${TAILNET6}"; do
  expect 200 "${client}" "${POP}" / index
  expect 200 "${client}" "${POP}" / "content-security-policy: default-src 'self'"
  expect 200 "${client}" "${POP}" '/api/movies?x=1' "api /movies?x=1"
  expect 200 "${client}" "${POP}" /assets/app-1.js "max-age=31536000, immutable"
  expect 404 "${client}" "${POP}" /assets/none.js not-found
  expect 404 "${client}" "${POP}" /nope not-found
  expect 404 "${client}" "${POP}" /nope "content-security-policy: default-src 'self'"
  expect 404 "${client}" "${POP}" '/api/..%2fassets/app-1.js' '{"error":"not_found"}'
  expect 404 "${client}" "${POP}" '/api/x/..%2f..%2fetc' '{"error":"not_found"}'
done
pass "PopCornTV is unchanged for a tailnet client, IPv4 and IPv6"

docker exec "${NAME}" caddy reload --config /test/runner.Caddyfile --adapter caddyfile 2> /dev/null \
  || fail "reload with the runner refusal failed"
for site in ${SITES}; do
  [ "${site}" = git.bb-homelab.local ] || expect 403 "${RUNNER}" "${site}" /
done
expect 403 "${RUNNER}" "${POP}" /api/health
expect 502 "${RUNNER}" git.bb-homelab.local /
expect 200 "${TAILNET}" "${POP}" /
pass "a second refusal in tailnet_only reaches every site but the forge"
