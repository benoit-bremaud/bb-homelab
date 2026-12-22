#!/usr/bin/env bash
#
# Penpot backup — nightly snapshot of the database and the assets (#255).
#
# The generic storage/scripts/appdata-backup.sh pauses one container, which
# does not give a consistent PostgreSQL copy. Here the database is dumped
# live with pg_dump (a consistent MVCC snapshot, no downtime), then the
# assets directory is copied. Assets are stored by id and never rewritten
# in place, so a copy taken just after the dump holds every file the dump
# references; files newer than the dump are harmless extras.
#
# The assets are staged in a temp dir on the SD card before compression,
# like every archive in ~/backups (capacity: storage/APPDATA-BACKUP.md, #325).
#
# Archive layout:
#   penpot.dump   pg_dump custom format (restore with pg_restore)
#   assets/       /opt/data/assets of the backend
#
# PENPOT_SECRET_KEY and PENPOT_DB_PASSWORD are NOT in the archive: they
# live in services/penpot/.env and in the password manager.
#
# Usage:
#   backup.sh
# Env:
#   BACKUP_DIR     default ~/backups/penpot
#   KEEP           archives kept, default 7
#   KUMA_PUSH_URL  optional Uptime Kuma Push URL, pinged on success only;
#                  keep it out of git, it carries a token

set -euo pipefail

DB_CONTAINER="bb-homelab-penpot-postgres"
APP_CONTAINER="bb-homelab-penpot-backend"
BACKUP_DIR="${BACKUP_DIR:-${HOME}/backups/penpot}"
KEEP="${KEEP:-7}"
ARCHIVE="${BACKUP_DIR}/penpot-$(date +%Y-%m-%d_%H%M%S).tar.gz"

log() { printf '[penpot-backup] %s\n' "$*"; }
die() { printf '[penpot-backup] ERROR: %s\n' "$*" >&2; exit 1; }

[[ "${KEEP}" =~ ^[1-9][0-9]*$ ]] || die "KEEP must be a positive integer (got: '${KEEP}')"
command -v docker >/dev/null || die "docker not found in PATH"
command -v tar >/dev/null || die "tar not found in PATH"
for c in "${DB_CONTAINER}" "${APP_CONTAINER}"; do
  docker ps --format '{{.Names}}' | grep -x "${c}" > /dev/null || die "container '${c}' is not running"
done

(umask 077; mkdir -p "${BACKUP_DIR}")
STAGE="$(mktemp -d)"
cleanup() { rm -rf "${STAGE}"; rm -f "${ARCHIVE}.part"; }
trap cleanup EXIT

log "dumping database"
timeout 600 docker exec "${DB_CONTAINER}" pg_dump -U penpot -d penpot -Fc > "${STAGE}/penpot.dump"
[ -s "${STAGE}/penpot.dump" ] || die "empty database dump"

log "copying assets"
# Run without root, docker cp writes the files as the calling user: the
# restore procedure gives them back to uid 1001 (README, Restauration).
timeout 600 docker cp "${APP_CONTAINER}:/opt/data/assets" "${STAGE}/assets"

(umask 077; tar -czf "${ARCHIVE}.part" -C "${STAGE}" penpot.dump assets)
mv "${ARCHIVE}.part" "${ARCHIVE}"
chmod 600 "${ARCHIVE}"

log "rotation: keep last ${KEEP} archives"
# shellcheck disable=SC2012  # ls is fine here; filenames are controlled.
ls -1t "${BACKUP_DIR}"/penpot-*.tar.gz 2>/dev/null | tail -n +"$((KEEP + 1))" | while read -r old; do
  log "removing ${old}"
  rm -f -- "${old}"
done

log "done: ${ARCHIVE} ($(du -h "${ARCHIVE}" | cut -f1))"

# Success-only heartbeat, as in appdata-backup.sh: the URL goes to curl on
# stdin so the token never shows up in `ps`.
if [ -n "${KUMA_PUSH_URL:-}" ]; then
  if printf 'url = "%s"\n' "${KUMA_PUSH_URL}" | curl -fsS -m 10 --retry 2 -o /dev/null -K - ; then
    log "heartbeat sent to Uptime Kuma"
  else
    log "warning: heartbeat to Uptime Kuma failed (backup itself is fine)"
  fi
fi
