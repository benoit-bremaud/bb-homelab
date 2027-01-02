# Local review — bb-homelab (branch chore/395-upgrade-forgejo)

- Date: 2027-01-02
- Scope: branch diff origin/main...HEAD (Forgejo pin 15.0.14 to 15.0.15, upgrade and rollback procedure)
- Checks run: adversarial (fresh reviewer, 2 rounds); `just gate` still to run before the merge
- Verdict: Must 0 open · Should 0 open · Nice 1 open

## Must Have

_None open._ Fixed:

- `services/forgejo/README.md` `[adversarial]` · the rollback restored the archive before putting the old tag back, so the new version would have started on the restored database: order reversed.

## Should Have

_None open._ Fixed:

- `services/forgejo/README.md` `[adversarial]` · the procedure set the tag in `.env`, which would hide every later pin of the compose file.
- `services/forgejo/README.md` `[adversarial]` · the archive taken before the upgrade was lost after seven nights: separate folder.
- `services/forgejo/README.md` `[adversarial, round 2]` · the linked archive check read the nightly folder, and the rollback tag lacked `-rootless`.

Outside this diff:

- `.trivyignore.yaml` `[adversarial]` · three waivers (Jellyfin, Uptime Kuma) expire on 2027-01-04 and will turn `just gate` red · tracked in #219.

## Nice to Have

- `PROJECT_LOG.md` `[adversarial]` · no entry yet · written after the deployment.

## Not verified

- Release notes of 15.0.13 to 15.0.15 and the arm64 image: to check before the deployment.
