#!/bin/sh
#
# notify — send a push notification through the self-hosted ntfy server
# (issue #338). Installed as `notify` by a symlink (README, step 5).
#
# Usage:
#   notify [-t title] [-p priority] [-T tags] <topic> <message>
#   e.g. notify -t "Backup" -p high -T warning homelab-alerts "n8n backup failed"
#
# Options:
#   -t  title shown in bold above the message
#   -p  priority: 1-5 or min, low, default, high, max (urgent)
#   -T  comma-separated tags or emoji short codes (warning, white_check_mark)
#
# Env:
#   NTFY_URL         server, default http://127.0.0.1:2586 (on the Pi);
#                    from another tailnet device: http://bb-homelab:2586
#   NTFY_TOKEN_FILE  access token file, default
#                    ~/.config/bb-homelab/ntfy-token (mode 600)
#
# The token goes to curl on stdin, so it never shows in `ps`. A message
# over 4000 bytes is cut: ntfy refuses bodies over 4096 bytes when
# attachments are off.
#
# Exit: 0 sent, 1 publish failed, 2 bad input or token file.

set -eu

die() { printf 'notify: %s\n' "$*" >&2; exit 2; }
usage() { die "usage: notify [-t title] [-p priority] [-T tags] <topic> <message>"; }

# A header value must stay on one line: drop CR and LF.
oneline() { printf '%s' "$1" | tr -d '\r\n'; }

title=""
priority=""
tags=""
while getopts "t:p:T:" opt; do
  case "${opt}" in
    t) title="$(oneline "${OPTARG}")" ;;
    p) priority="${OPTARG}" ;;
    T) tags="$(oneline "${OPTARG}")" ;;
    *) usage ;;
  esac
done
shift $((OPTIND - 1))
[ "$#" -eq 2 ] || usage
topic="$1"
message="$2"

# ntfy topic names: letters, digits, - and _, at most 64 characters.
case "${topic}" in
  "" | *[!A-Za-z0-9_-]*) die "invalid topic: '${topic}'" ;;
esac
[ "${#topic}" -le 64 ] || die "topic longer than 64 characters"
[ -n "${message}" ] || die "empty message"
case "${priority}" in
  "" | [1-5] | min | low | default | high | max | urgent) ;;
  *) die "invalid priority: '${priority}'" ;;
esac

# Keep the first 4000 bytes; iconv -c drops a UTF-8 character cut in
# half, which ntfy would otherwise refuse (400). Without iconv, keep the
# raw cut rather than send an empty body.
if [ "$(printf '%s' "${message}" | wc -c)" -gt 4000 ]; then
  cut="$(printf '%s' "${message}" | head -c 4000)"
  message="$(printf '%s' "${cut}" | iconv -c -f UTF-8 -t UTF-8 2>/dev/null)" || true
  [ -n "${message}" ] || message="${cut}"
fi

url="${NTFY_URL:-http://127.0.0.1:2586}"
token_file="${NTFY_TOKEN_FILE:-${HOME}/.config/bb-homelab/ntfy-token}"
[ -r "${token_file}" ] || die "token file not readable: ${token_file}"
token="$(tr -d ' \r\n' < "${token_file}")"
# Letters, digits and _ only: a quote or backslash would change the curl
# config line below.
case "${token}" in
  *[!A-Za-z0-9_]*) die "token file does not hold an ntfy access token (tk_...)" ;;
  tk_?*) ;;
  *) die "token file does not hold an ntfy access token (tk_...)" ;;
esac

set -- -fsS -m 10 --retry 2 -o /dev/null -K - --data-raw "${message}"
[ -z "${title}" ] || set -- "$@" -H "Title: ${title}"
[ -z "${priority}" ] || set -- "$@" -H "Priority: ${priority}"
[ -z "${tags}" ] || set -- "$@" -H "Tags: ${tags}"

printf 'header = "Authorization: Bearer %s"\n' "${token}" \
  | curl "$@" "${url%/}/${topic}" \
  || { printf 'notify: publish to %s failed\n' "${topic}" >&2; exit 1; }
