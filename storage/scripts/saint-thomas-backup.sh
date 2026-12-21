#!/bin/bash
#
# Saint-Thomas backup — nightly archive of the Saint-Thomas private data
# directory (issue #348).
#
# Runs from root's crontab, installed as a root-owned copy
# (/usr/local/sbin/saint-thomas-backup), because `benoit` cannot read the data
# (owner 10001, modes 0700/0600) and a root job must never run a script or
# write into a directory that `benoit` can modify. See
# storage/APPDATA-BACKUP.md § Saint-Thomas.
#
# No container pause and no `docker cp`: the data is a host bind mount and
# every write of the app is atomic (temp file, then rename), so a plain `tar`
# of the host directory holds whole files. Only `data/` is archived: the
# sibling `secrets/` (credentials are reissued) and `model/` (fetched again)
# stay out.
#
# Env:
#   SRC_PARENT     default /mnt/appdata/saint-thomas (archives its data/)
#   BACKUP_DIR     default /var/backups/saint-thomas, must exist, belong to
#                  the running user and not be group/other-writable
#                  (created by the install commands)
#   ARCHIVE_GROUP  default benoit: group of each archive (root-owned, 0640),
#                  so the PC pull (storage/scripts/pull-backups.sh) can read
#                  it but `benoit` can neither change nor age it
#   KEEP           archives kept, default 7
#   KUMA_PUSH_URL  optional Uptime Kuma Push URL, pinged on success only;
#                  keep it out of git, it carries a token

set -euo pipefail

log() { printf '[saint-thomas-backup] %s\n' "$*"; }
die() { printf '[saint-thomas-backup] ERROR: %s\n' "$*" >&2; exit 1; }

SRC_PARENT="${SRC_PARENT:-/mnt/appdata/saint-thomas}"
BACKUP_DIR="${BACKUP_DIR:-/var/backups/saint-thomas}"
ARCHIVE_GROUP="${ARCHIVE_GROUP:-benoit}"
KEEP="${KEEP:-7}"
[[ "${KEEP}" =~ ^[1-9][0-9]*$ ]] || die "KEEP must be a positive integer (got: '${KEEP}')"
# The URL is read as root from a file `benoit` owns and goes into a curl
# config: refuse quotes, spaces or newlines that could add curl options.
# A refused URL only drops the ping (Kuma then alerts); the archive is made.
if [ -n "${KUMA_PUSH_URL:-}" ] \
   && ! [[ "${KUMA_PUSH_URL}" =~ ^https?://[A-Za-z0-9.:/_-]+(\?[A-Za-z0-9=\&%._-]*)?$ ]]; then
  log "warning: KUMA_PUSH_URL has unexpected characters, no heartbeat will be sent"
  KUMA_PUSH_URL=""
fi

# An unmounted disk leaves no data/ directory: fail, so the monitor alerts.
if ! test -d "${SRC_PARENT}/data" || test -L "${SRC_PARENT}/data"; then
  die "${SRC_PARENT}/data not found or a symlink (disk not mounted?)"
fi
if ! test -d "${BACKUP_DIR}" || test -L "${BACKUP_DIR}"; then
  die "${BACKUP_DIR} missing or a symlink (see the install commands)"
fi
# Nobody else may write here: a planted symlink would turn the chgrp below
# into a chgrp of any file.
if [ "$(stat -c %u "${BACKUP_DIR}")" != "$(id -u)" ] \
   || [ $(( 8#$(stat -c %a "${BACKUP_DIR}") & 8#022 )) -ne 0 ]; then
  die "${BACKUP_DIR} must belong to $(id -u) and not be group/other-writable"
fi
ARCHIVE="${BACKUP_DIR}/saint-thomas-$(date +%Y-%m-%d_%H%M%S).tar.gz"

trap 'rm -f "${ARCHIVE}.part"' EXIT
trap 'exit 130' INT TERM HUP

log "archiving ${SRC_PARENT}/data"
(umask 077; tar --numeric-owner -czf "${ARCHIVE}.part" -C "${SRC_PARENT}" data)
chgrp "${ARCHIVE_GROUP}" "${ARCHIVE}.part"
chmod 640 "${ARCHIVE}.part"
mv "${ARCHIVE}.part" "${ARCHIVE}"

log "rotation: keep last ${KEEP} archives"
# By name, not mtime: the timestamp is in the filename.
# shellcheck disable=SC2012  # filenames are controlled by this script
ls -1r "${BACKUP_DIR}"/saint-thomas-*.tar.gz | tail -n +"$((KEEP + 1))" | while read -r old; do
  log "removing ${old}"
  rm -f -- "${old}"
done

log "done: ${ARCHIVE} ($(du -h "${ARCHIVE}" | cut -f1))"

# Same success-only heartbeat as appdata-backup.sh: the URL goes to curl on
# stdin so the token never shows in `ps`; a failed ping is only a warning.
if [ -n "${KUMA_PUSH_URL:-}" ]; then
  if printf 'url = "%s"\n' "${KUMA_PUSH_URL}" | curl -fsS -m 10 --retry 2 -o /dev/null -K - ; then
    log "heartbeat sent to Uptime Kuma"
  else
    log "warning: heartbeat to Uptime Kuma failed (backup itself is fine)"
  fi
fi
