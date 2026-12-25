# n8n — Backup & Restore

Procedure for backing up the n8n Docker volume (SQLite DB, workflows,
encrypted credentials, config) and restoring it on the same or a
different host.

## What is backed up

The archive contains a full snapshot of `/home/node/.n8n` inside the
running container:

- `database.sqlite` — workflows, execution history, **encrypted**
  credentials, settings.
- `workflows/`, `nodes/`, `binaryData/` — on-disk artefacts.
- `config`, `n8nEventLog.log`, `*.json` — runtime state.

The SQLite file is dumped via `sqlite3 ".backup"` so the copy is
consistent even if n8n is writing at the moment of the snapshot.

## What is NOT backed up

**`N8N_ENCRYPTION_KEY`** is intentionally excluded. Without that key,
the encrypted credentials inside `database.sqlite` cannot be
decrypted, so a restored DB without the matching key is effectively
useless for any workflow that uses credentials.

The key lives in two places and only those:

1. `services/n8n/.env` on the Pi (loaded by docker compose at runtime).
2. **Your password manager** — the canonical source of truth.

If you lose both, you lose every credential n8n stores. No recovery.

**`CLOUDFLARE_TUNNEL_TOKEN`** (named tunnel, #143) is not backed up
either: it lives in the Pi `.env` and the password manager, and can be
rotated from the Cloudflare dashboard (see [README.md](README.md)).

**`N8N_USER_MANAGEMENT_JWT_SECRET`** (#143) is not backed up either: it
lives in the Pi `.env` and the password manager. Losing it only logs
users out and invalidates n8n API keys; credentials are not affected.

## Backup — manual run

```bash
cd services/n8n
./scripts/backup.sh
```

Default behaviour:

- Writes to `/var/backups/n8n/n8n-YYYY-MM-DD_HHMMSS.tar.gz` (script default;
  the Pi cron below sets `BACKUP_DIR=/home/benoit/backups/n8n`, which the rest of
  this document uses)
- Keeps the last 7 archives, deletes older ones.
- Archive is `chmod 600` (readable only by the user who ran the script).

Overrides:

```bash
BACKUP_DIR=/mnt/backup/n8n \
KEEP=14 \
./scripts/backup.sh
```

Use the `BACKUP_DIR` override once dedicated backup storage (HDD C,
see issues #7 / #47 / #49) is in place — switch cleanly from the
temporary SD location to the HDD without editing the script.

First run needs a writable `/var/backups/n8n`. If running as a
non-root user, create it once:

```bash
sudo install -d -o "$USER" -g "$USER" -m 700 /var/backups/n8n
```

## Backup — scheduled via cron

Edit the crontab of the user that owns Docker (likely `benoit`):

```bash
crontab -e
```

Add a nightly run at 03:00 local time. The log goes next to the
archives (`/home/benoit/backups/n8n/backup.log`) so it lives in a directory
that the user already owns — no extra setup, no `/var/log` permission
issue, and the log rotates with the backups when you change
`BACKUP_DIR` later:

```cron
0 3 * * *  KUMA_PUSH_URL="$(cat /home/benoit/.config/bb-homelab/kuma-push-n8n)" BACKUP_DIR=/home/benoit/backups/n8n /home/benoit/bb-homelab/services/n8n/scripts/backup.sh >> /home/benoit/backups/n8n/backup.log 2>&1
```

`BACKUP_DIR` must exist before the first run (the `>>` redirect fails
otherwise). It is also the folder `storage/scripts/pull-backups.sh` reads:
changing it here means updating `SOURCES` there too. `KUMA_PUSH_URL` is the
failure alert described below.

Verify with:

```bash
crontab -l | grep backup.sh
# Wait one night, then:
ls -lt /home/benoit/backups/n8n/
tail -n 20 /home/benoit/backups/n8n/backup.log
```

If you prefer to keep logs under `/var/log/`, pre-create the file
once with the right ownership before adding the cron line, otherwise
the shell redirection fails before `backup.sh` runs and the cron job
silently produces nothing:

```bash
sudo install -o "$USER" -g "$USER" -m 644 /dev/null /var/log/n8n-backup.log
```

## Failure alert — Uptime Kuma Push monitor

A failed run sends nothing; a good run pings a Push monitor, which turns
DOWN and alerts on Telegram after 26 h of silence (issue #133, diagrams in
[docs/architecture/diagrams/backup/](../../docs/architecture/diagrams/backup/01-sequence.md)).

1. In Uptime Kuma: **Add New Monitor → Push**, name `backup-n8n`,
   heartbeat interval `93600` s (26 h: one night, plus 1 h for the
   autumn DST change and 1 h of margin), retries `0`, notification
   `BB Infra Alerts`.
2. Store the push URL outside git, readable by `benoit` only:

   ```bash
   install -d -m 700 ~/.config/bb-homelab
   (umask 077; printf '%s' '<push URL>' > ~/.config/bb-homelab/kuma-push-n8n)
   ```

3. Pass it from the crontab line shown in the cron section above.

The archives are then pulled off the Pi every night, see
[storage/OFFPI-COPY.md](../../storage/OFFPI-COPY.md).

## Restore — same host

Restore to the same Pi, same n8n version, same `N8N_ENCRYPTION_KEY`.

> **Precondition**: the HDD must be mounted at `/mnt/appdata`
> (`mountpoint -q /mnt/appdata`). The compose uses
> `create_host_path: false`, so n8n will refuse to start if the
> bind-mount source is missing — restore into the mounted disk.

```bash
# 1. Stop the stack (do NOT delete the data directory).
cd services/n8n
docker compose down

# 2. Pick the archive you want to restore.
ARCHIVE=/home/benoit/backups/n8n/n8n-2026-04-15_030000.tar.gz

# 3. The data lives at a fixed host bind-mount path (issue #93).
VOL_PATH=/mnt/appdata/n8n
echo "${VOL_PATH}"

# 4. Wipe + extract in place (requires sudo because the directory is
#    owned by the container's uid 1000). The find form deletes dotfiles
#    too — n8n's data dir contains hidden state (e.g. .cache, .npmrc)
#    that a plain `rm -rf .../*` would silently leave behind.
sudo find "${VOL_PATH:?}" -mindepth 1 -maxdepth 1 -exec rm -rf -- {} +
sudo tar -xzf "${ARCHIVE}" -C "${VOL_PATH}"

# 5. Bring the stack back up.
docker compose up -d

# 6. Confirm: list workflows in the UI, try an execution that uses
#    credentials. If the UI opens but credentials are empty/broken,
#    the N8N_ENCRYPTION_KEY in .env does not match the one used when
#    the archive was produced. Fix the key first.
```

## Upgrade and rollback

A new n8n version migrates the database at its first start, and the
migration is one-way: 2.47.2 exits with a `ZodError` on a database
migrated by 2.50.19 (tested 2026-12-23, #371). Changing the image tag
back is not a rollback; the archive taken before the upgrade is.

1. Read the release notes, then take an archive in its own folder, so
   that the nightly rotation cannot delete it:

   ```bash
   cd services/n8n
   BACKUP_DIR=/home/benoit/backups/n8n-pre-upgrade ./scripts/backup.sh &&
     tar -tzf "$(ls -1t /home/benoit/backups/n8n-pre-upgrade/n8n-*.tar.gz | head -1)" | grep database.sqlite
   timeout 10 docker exec bb-homelab-n8n wget -qO- http://127.0.0.1:5678/healthz   # expected: {"status":"ok"}
   ```

   The script may pause n8n during the copy. If `/healthz` does not
   answer, n8n may be frozen even when Docker shows it running (#357):
   run `docker restart bb-homelab-n8n`, then this whole block again.

2. Update the checkout to the merged `main` (the version is pinned in
   `docker-compose.yml`) and check that `.env` does not override
   `N8N_IMAGE_TAG`. Then upgrade n8n alone, without recreating
   cloudflared:

   ```bash
   git pull --ff-only
   grep N8N_IMAGE_TAG .env   # expected: no line, or a commented one
   docker compose pull n8n
   docker compose up -d n8n
   ```

   If the pull fails on the Pi (`connection reset by peer`), pull the
   arm64 image on another machine and send it over SSH, then start it
   with `docker compose up -d --pull never n8n`:

   ```bash
   docker pull --platform linux/arm64 n8nio/n8n:<version>
   docker save --platform linux/arm64 n8nio/n8n:<version> | gzip -1 | ssh benoit@bb-homelab 'gunzip | docker load'
   ```

   Compare the output of `docker image inspect n8nio/n8n:<version>
   --format '{{json .RootFS.Layers}}'` on both machines: it must be the
   same.

3. Check that `docker exec bb-homelab-n8n n8n --version` prints the new
   version, then `/healthz`, the login, the active workflows and one
   execution. Delete the archive after a week without trouble.

Before a rollback, check that `docker image inspect
docker.io/n8nio/n8n:<old version>` finds the old image. If it was pulled
from `docker.n8n.io`, Docker does not find it under the new name and
contacts the registry again: tag it first with
`docker tag docker.n8n.io/n8nio/n8n:<old version> n8nio/n8n:<old version>`.

To roll back, set `N8N_IMAGE_TAG` to the **old** version in `.env`
first, then follow "Restore — same host" with the archive of step 1.
Without the override, the restore starts the new image, which migrates
the restored database again. Everything written since the archive is
lost: executions, workflow edits, new credentials. Remove the override
at the next upgrade.

## Restore — different host (or fresh Pi)

Same flow as above, plus three prerequisites before step 1:

1. `services/n8n/.env` must exist with the **same** `N8N_ENCRYPTION_KEY`
   value that was active when the archive was produced. Pull it from
   your password manager. An empty or wrong key means every encrypted
   credential in the archive is unusable.

2. The bind-mount target directory must exist and be owned by uid 1000
   before the restore:

   ```bash
   sudo mkdir -p /mnt/appdata/n8n
   sudo chown 1000:1000 /mnt/appdata/n8n
   ```

   You can then proceed from `services/n8n` with steps 2-4 above, with
   no need to start the stack first: the bind-mount path is created by
   hand, unlike a named volume which Docker only materialises on first
   `up`. Step 5 depends on the old host (prerequisite 3).

3. `.env` also needs `N8N_USER_MANAGEMENT_JWT_SECRET`, `N8N_HOST`,
   `N8N_WEBHOOK_URL` and `CLOUDFLARE_TUNNEL_TOKEN` (password manager), or
   `docker compose` refuses to start. Reuse the same JWT secret: a new
   value logs users out and invalidates the n8n API keys. Step 5:
   - old host still running its tunnel: `docker compose up -d n8n`
     only. A second cloudflared with the same token joins the same
     tunnel, and Cloudflare would split public traffic between two n8n
     databases. Once the old host's cloudflared is stopped, run
     `docker compose up -d`;
   - old host dead or gone: `docker compose up -d`.

   Then check `https://n8n.benoitbremaud.fr/healthz` returns 200.

## Verifying an archive is restorable

Periodically (before a Pi OS upgrade, a volume migration to HDD, etc.)
verify a restore end-to-end on a throwaway location:

```bash
mkdir -p /tmp/n8n-restore-test
tar -xzf /home/benoit/backups/n8n/$(ls -1t /home/benoit/backups/n8n/ | head -n1) \
  -C /tmp/n8n-restore-test
sqlite3 /tmp/n8n-restore-test/database.sqlite 'PRAGMA integrity_check;'
# Expected: "ok"
rm -rf /tmp/n8n-restore-test
```

A failed `integrity_check` means the archive is corrupt — raise an
incident and keep the previous archive as the working copy.

## Rotation & storage

- Current: 7 daily snapshots on SD (`/home/benoit/backups/n8n/`). Size per
  snapshot ≈ size of `/home/node/.n8n/` compressed, typically 5-50 MB
  for a small homelab. 7 × 50 MB = 350 MB max on SD — fine.
- Target (once HDD C is in): move `BACKUP_DIR` to `/mnt/backup/n8n/`,
  extend `KEEP` to 14 or 30.
- Target (once off-site is in, issue #19): add a second job that
  `restic` the local `BACKUP_DIR` to Backblaze B2 / Hetzner Storage
  Box. Do not replace local backups with remote — keep both (3-2-1).

## Related

- Issue #8 — this procedure.
- Issue #7 — migrate live n8n volume from SD to HDD A. Uses the same
  archive format to ship the data across.
- Issue #19 — off-site backups (restic) of `BACKUP_DIR`.
