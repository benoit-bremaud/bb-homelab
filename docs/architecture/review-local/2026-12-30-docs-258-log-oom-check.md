# Local review — bb-homelab (branch docs/258-log-oom-check)

- Date: 2026-12-30
- Commit: 1cdce9e, ad3f9a0 (fixes), then a last commit (one wording fix and this report)
- Scope: branch diff origin/main...HEAD (log entry of the OOM check, #258)
- Checks run: adversarial (fresh reviewer, 2 rounds) · design, tests and containers audits not run (docs only)
- Verdict: ship as-is · Must 0 open · Should 0 open · Nice 0 open

## Adversarial review (#236)

- Round 1 on `1cdce9e`: Must 0 · Should 3 · Nice 3 · unverified 1 · Push gate: open
- Round 2 on `ad3f9a0`: 6 fixed · 0 not fixed · 0 regressed · new Must 0 · new Should 0 · new Nice 1 (fixed in the last commit with the wording proposed by the reviewer, not reviewed again) · **Push gate: open**
- Optional second review (owner's own account): not run

## Pre-merge gate

Run on the pushed head by `just gate`; the signed note on `refs/notes/gate` holds the result.

| Step | Result |
|---|---|
| 1 Tests | ✅ `just check` exit 0 on `1cdce9e` and `ad3f9a0` · `just test-docker` exit 0 on `1cdce9e` |
| 2 Coverage | n/a — no application code |
| 3 SonarQube | ⏸ deferred to the pre-merge run |
| 4 Secrets | ✅ gitleaks clean on the staged changes · diff read: nothing sensitive |
| 5 E2E/smoke | n/a — docs only |

## 🔴 Must Have

_None._

## 🟡 Should Have

_None open._ Fixed, all in `PROJECT_LOG.md` `[adversarial]`:

- "no automatic restart" was too broad: homepage and popcorntv were started by the host reboot of 2026-11-27.
- Six containers that reached their cap without a kill were missing.
- "Memory peak" had no definition: cgroup `memory.peak`, page cache included.

## 🔵 Nice to Have

_None open._ Fixed: restart counts only cover the current container, four containers without a cap, follow-up on the swapfile, journal retention wording.

## ⚪ Disagree / Intentional

- `PROJECT_LOG.md` `[adversarial]` · entry dated 2026-12-27, committed on 2026-12-30 · the date is the one of the measurements.

## Per-dimension summary

- Adversarial: gate open · Docs: covered by the adversarial rounds · Security: no secret, address or personal data in the diff

## Out of scope (follow-up)

- `bootstrap/journald/50-persistent.conf:10` · `SystemMaxUse=100M` held only five days of journal on 2026-12-30.
