# Local review — bb-homelab (branch docs/349-adr-0016-ci-baseline)

- Date: 2026-12-22
- Commit: 63b7763
- Scope: branch diff origin/main...HEAD (`docs/decisions/0016-hardened-ci-baseline.md`, `docs/decisions/README.md`)
- Checks run: adversarial (fresh reviewer, 3 rounds) · docs · secrets · SonarQube; design, tests, security and correctness not applicable (documentation only, no code)
- Verdict: ship as-is · Must 0 · Should 0 · Nice 0

## Adversarial review (#236)

- Round 1 on `e243c8f` (rebased as `51ce6b0`): Must 2 · Should 9 · Nice 4 · unverified 2 · Push gate: closed
- Round 2 on `859d51d`: 15 fixed · 1 regressed (OWASP mapping) · new Must 1 · Push gate: closed
- Round 3 on `63b7763`: all fixed · new Must 0 · **Push gate: open**
- Optional second review (owner's own account): not run (never a gate step)

## Pre-merge gate (head SHA 63b7763)

| Step | Result |
|---|---|
| 0 CI mirror | Legacy `.github/workflows` not running (Actions disabled); the only job relevant to this diff, markdownlint, passes locally (0 issues); `lychee --offline` 0 errors; shellcheck, yamllint, hadolint n/a (no such files changed); CodeQL, dependency-review: CI-only |
| 1 Tests | n/a — documentation only |
| 2 Coverage | n/a — documentation only (project replaces coverage by linters, `CLAUDE.md`) |
| 3 SonarQube | ✅ PASSED on 63b7763 (`bb-homelab`, `**/*.md` excluded) |
| 4 Secrets | ✅ gitleaks clean (origin/main..HEAD) · no tracked .env · diff read: nothing sensitive |
| 5 E2E/smoke | ⏸ deferred to the pre-merge run (`--push`); n/a — no runtime change |

- Gate: `--push`: **pre-push green** — no `justfile` (#171), steps run by hand

## 🔴 Must Have

_None._ (Round 1: tag-only service list incomplete, L1/weekly drift from ADR 0013; round 2: OWASP mapping credited ADR 0013 with controls it lacks — all fixed.)

## 🟡 Should Have

_None._ (Round 1 Should items and the documentation audit items fixed in `859d51d`: gate status declarative and dependent on #311, signing-key prerequisite, commit-msg hook, `typos` config, ephemeral-runner claim narrowed, log retention split, owner validation recorded, study traced to #349, gap 6 conditional.)

## 🔵 Nice to Have

_None open._

## ⚪ Disagree / Intentional

- `docs/decisions/0016-hardened-ci-baseline.md` `[docs]` · MCDA matrix summarised by totals, no per-criterion scores · same practice as ADR 0013 and ADR 0014.

## Per-dimension summary

- Adversarial: three rounds, gate open on 63b7763 · Docs: 8/8 ADR sections in order, index updated · Tests: n/a · Security: no secret, no AI tool name · Correctness: n/a · Design: n/a

## Out of scope (follow-up)

- `.claude/rules/security-invariants.md:85` still claims "CI-gated merge (5 required checks)"; GitHub `main` requires no status.
- The GitHub ruleset "Auto Copilot code review" (id 16667781) is still active, against the 2026-11-07 rule.
