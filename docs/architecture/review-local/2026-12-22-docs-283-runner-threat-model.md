# Local review — bb-homelab (branch docs/283-runner-threat-model)

- Date: 2026-12-22
- Commit: 698136f, then a last commit with the round 3 wording fix and this report
- Scope: branch diff origin/main...HEAD (runner threat model, ADR 0017, notes in ADR 0013 and ADR 0016, two `forgejo-ci` diagrams, security index, Forgejo README, docs conventions)
- Checks run: adversarial (fresh reviewer) · docs · secrets; design, tests and correctness not applicable (documentation only, no code); security covered by the adversarial rounds and by tests on a throwaway forge
- Verdict: ship as-is · Must 0 open · Should 1 open (issue comments, before the merge) · Nice 0 open

## Adversarial review (#236)

- Round 1 on `df7be3f`: Must 3 · Should 7 · Nice 2 · unverified 1 · Push gate: closed
- Round 2 on `cf3088c`: 11 fixed · 1 not fixed (issue texts) · 0 regressed · new Must 0 · new Should 3 · new Nice 1 · Push gate: open
- Round 3 on `698136f`: 3 fixed · 1 open (issue comments, posted after the push) · 0 regressed · new Must 0 · new Nice 1 (wording of CK-10, fixed) · **Push gate: open**

## Pre-merge gate

Run on the pushed head by `just gate`; the signed note on `refs/notes/gate` holds the result.

| Step | Result |
|---|---|
| 0 CI mirror | GitHub Actions disabled; `just check` is the local equivalent |
| 1 Tests | ✅ `just check` exit 0 on `cf3088c`, no skipped step (125 wiring checks) |
| 2 Coverage | n/a — documentation only (project replaces coverage by linters, `CLAUDE.md`) |
| 3 SonarQube | runs in `just gate` on the pushed head |
| 4 Secrets | ✅ gitleaks clean on `cf3088c` (241 commits) · no tracked .env |
| 5 E2E/smoke | n/a — no runtime change |

## 🔴 Must Have

_None open._ Fixed: nightly restore that an intruder could postpone; snapshot refresh that could capture an intruder; stale sentence of ADR 0013 on the registration credential.

## 🟡 Should Have

- Issues #287, #288, #289, #290, #294, #311 `[adversarial]` · their text misses or contradicts controls of the model · a comment on each, posted before the merge, names the superseded lines.

Fixed: administration path into the VM, unused runner registrations and their cleanup schedule, dead runner mistaken for a waiting one, full rights of the job token, `persist-credentials` relabelled, Proxmox host defended and tested, notes and status lines of ADR 0013 and ADR 0016, Docker prune credited to the right ADR.

## 🔵 Nice to Have

_None open._ Fixed: one forced SSH command for two operations, `/mailpit` redirect, loss of older signed notes, letters D and E in ADR 0017, link from the Forgejo README, security index.

## ⚪ Disagree / Intentional

- `docs/decisions/0017-forgejo-runner-registration-and-job-trust.md` `[adversarial]` · means of the administration path left open · owner decision, recorded as a requirement of #288.
- `docs/security/threat-model-forgejo-runner.md` `[docs]` · test results repeated in short form in ADR 0017 and the sequence diagram · each needs them to be read alone, and both link the source.

## Per-dimension summary

- Adversarial: gate open since round 2 · Docs (separate audit): Must 1, Should 4, Nice 6; all fixed but two Nice (one intentional, one out of scope) · Design, Tests, Correctness: n/a · Security: no secret, no address

## Out of scope (follow-up)

- `network/tailscale.md:71` `[docs]` · "everything on your tailnet is visible" no longer holds with per-source access rules.
- `docs/decisions/0016-hardened-ci-baseline.md:57-59` `[adversarial]` · says the Forgejo port of `attest.sh` and `just merge` awaits #311, but both scripts already contain that path · to settle in #311.
