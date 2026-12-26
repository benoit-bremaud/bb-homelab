# Local review — bb-homelab (branch docs/371-log-n8n-deploy)

- Date: 2026-12-26
- Commit: d9c4fda, 3204532 (fixes), then a last commit on this report only
- Scope: branch diff origin/main...HEAD (deployment log, n8n upgrade and rollback procedure, report of PR #389)
- Checks run: adversarial (fresh reviewer, 2 rounds) · design, tests and containers audits not run (docs only)
- Verdict: ship as-is · Must 0 open · Should 0 open · Nice 0 open

## Adversarial review (#236)

- Round 1 on `d9c4fda`: Must 0 · Should 2 · Nice 5 · unverified 7 (4 on the Pi, 3 elsewhere) · Push gate: open
- Round 2 on `3204532`: 7 fixed · 0 not fixed · 0 regressed · new Must 0 · new Should 0 · new Nice 2 (this report, fixed in the last commit) · **Push gate: open**
- Optional second review (owner's own account): not run

## Pre-merge gate

Run on the pushed head by `just gate`; the signed note on `refs/notes/gate` holds the result.

| Step | Result |
|---|---|
| 1 Tests | ✅ `just check` exit 0 on `d9c4fda` and `3204532` |
| 2 Coverage | n/a — no application code |
| 3 SonarQube | ⏸ deferred to the pre-merge run |
| 4 Secrets | ✅ gitleaks clean on `d9c4fda` and `3204532` · diff read: nothing sensitive |
| 5 E2E/smoke | n/a — docs only |

## 🔴 Must Have

_None._

## 🟡 Should Have

_None open._ Fixed:

- `services/n8n/BACKUP.md` `[adversarial]` · the archive check could pass on an old archive when `backup.sh` failed: commands chained, whole block run again after a freeze.
- `PROJECT_LOG.md` `[adversarial]` · the archive used for a rollback had not been checked: extracted and checked on the Pi, result logged.

## 🔵 Nice to Have

_None open._ Fixed: image name wording, freeze cause stated as certain, "over the LAN", digest wording in the log, third review round missing from the report of PR #389.

## ⚪ Disagree / Intentional

- `PROJECT_LOG.md` `[adversarial]` · archive on the SD card only · same practice as the previous n8n upgrade.

## Per-dimension summary

- Adversarial: gate open · Docs: covered by the adversarial rounds · Security: no secret, address or personal data in the diff

## Out of scope (follow-up)

- `.claude/skills/restore-test-n8n/SKILL.md:85` · still uses n8n 2.16.0, which will probably not start on an archive migrated by 2.50.19 (#221).
