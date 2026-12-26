# Local review — bb-homelab (branch chore/371-upgrade-n8n)

- Date: 2026-12-23
- Commit: b0ac56a, then a last commit with doc fixes and this report
- Scope: branch diff origin/main...HEAD (n8n image pin, Trivy waivers, upgrade and rollback docs)
- Checks run: adversarial (fresh reviewer) · containers · security and correctness (adversarial rounds and a manual read of the diff, no separate flow) · design, docs and tests audits not run (no code or test in the diff; docs covered by the adversarial rounds)
- Verdict: ship as-is · Must 0 open · Should 0 open (the last one fixed in the PR body) · Nice 0 open

## Adversarial review (#236)

- Round 1 on `992ce5f`: Must 0 · Should 3 · Nice 2 · unverified 1 · Push gate: open
- Round 2 on `b0ac56a`: 4 fixed · 1 not fixed (waits for the PR body) · 0 regressed · new Must 0 · new Should 1 · new Nice 2 · **Push gate: open**
- Round 3 on `28d8b44`: Must 0 · Should 1 (the PR body, not opened yet) · Nice 2 · **Push gate: open**
- Optional second review (owner's own account): not run

## Pre-merge gate

Run on the pushed head by `just gate`; the signed note on `refs/notes/gate` holds the result.

| Step | Result |
|---|---|
| 0 CI mirror | GitHub Actions disabled; `just check` is the local equivalent |
| 1 Tests | ✅ `just check` exit 0 on `b0ac56a` (131 wiring checks) · ✅ `just test-docker` exit 0 on `992ce5f` |
| 2 Coverage | n/a — no application code (project replaces coverage by linters, `CLAUDE.md`) |
| 3 SonarQube | ✅ PASSED on `992ce5f`; runs again in `just gate` |
| 4 Secrets | ✅ gitleaks clean on `992ce5f` · no tracked .env but the templates · diff read: nothing sensitive |
| 5 E2E/smoke | throwaway n8n on the PC (amd64, fake data): 2.47.2 to 2.50.19, webhook to Telegram mock, archive rollback; on the Pi after the deployment |

## 🔴 Must Have

_None._

## 🟡 Should Have

Fixed:

- PR body `[adversarial]` · did not explain the choice of 2.50.19 over 3.7.5; the PR carries the decision matrix.
- `services/n8n/BACKUP.md` `[adversarial]` · no upgrade and rollback procedure; the restore steps would have started the new image again.
- `services/n8n/BACKUP.md` `[adversarial]` · the upgrade steps did not update the checkout nor check the running version.
- Commit `992ce5f` `[adversarial]` · "2.47.2 does not start on a migrated database" had no saved proof: reproduced in four more runs, `ZodError` and exit 1 (about 18 s after the start in the one timed run).

## 🔵 Nice to Have

_None open._ Fixed: Trivy triage date, duplicate Uptime Kuma header, data loss of a rollback, symptom wording in `FIRSTBOOT.md`.

## ⚪ Disagree / Intentional

- `services/n8n/BACKUP.md` `[adversarial]` · the pre-upgrade archive stays on the Pi only · same as the 2.47.2 upgrade; the nightly archives are copied to the PC.

## Per-dimension summary

- Adversarial: gate open in all three rounds · Containers: conformant, 2 Nice fixed (triage date and duplicate Uptime Kuma header in `.trivyignore.yaml`) · Security: no secret, seven advisories fixed, no fixable Critical CVE left in the n8n image · Correctness: migration and rollback tested

## Out of scope (follow-up)

- `justfile:81` · `trivy image --platform linux/arm64` scans a local amd64 copy when there is one; `--image-src remote` avoids it. No issue yet.
- Already tracked: restore-test image (#221), digest pinning (#352).
