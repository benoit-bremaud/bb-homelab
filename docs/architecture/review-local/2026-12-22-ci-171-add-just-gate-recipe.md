# Local review — bb-homelab (branch ci/171-add-just-gate-recipe)

Pre-push review of the local CI brick (#171): pinned toolchain, lefthook hooks, `just fast` /
`check` / `gate` / `merge`, attestation scripts, and the SC2337 fix in ten Pi scripts.

- Date: 2026-12-22
- Commit: round 1 on `15e3d9e`, round 2 on `a2cf8a7`, Should fixes on the head of this report
- Scope: branch diff `origin/main...HEAD`
- Checks run: adversarial (fresh reviewer, 2 rounds) · design · docs · tests · security · correctness
- Verdict: ship (push) · Must 0 open · Should 0 open · Nice 4 open

## Adversarial review (#236)

- Round 1 on `15e3d9e`: Must 6 · Should 5 · Nice 5 · unverified 0 · Push gate: closed
- Round 2 on `a2cf8a7`: 6 Must fixed · 4 Should fixed, 1 accepted (bootstrap merge) · new Should 2 (fixed after round 2) · new Must 0 · **Push gate: open**
- Optional second review (owner's own account): not run (never a gate step)

## Pre-merge gate (head SHA: pre-push run)

| Step | Result |
|---|---|
| 1 Tests | ✅ `just check`: 54 wiring checks (`scripts/test-local-ci.sh`) + 3 backup suites (`storage/tests`, `services/vaultwarden/tests`) |
| 2 Coverage | N/A: shell and configuration, no coverage runner; doc coverage: no new service |
| 3 SonarQube | ✅ PASSED (scan of the round 1 tree, project `bb-homelab`); re-run by `just gate` before the merge |
| 4 Secrets | ✅ gitleaks on the full history (228 commits) clean · no tracked env file · diff read: only a public SSH key (`.github/allowed_signers`) |
| 5 E2E/smoke | N/A: no runtime artefact changes; Trivy on the 19 service images runs in `just gate` |

- Gate: `--push`: **pre-push green** — `just check` passed; `just gate` (SonarQube + Trivy + attestation) deferred to the pre-merge run on the pushed head.
- Pre-merge run on `5c05dc3`: **RED — Trivy**. `just check` green, SonarQube PASSED, no attestation written. Critical CVEs fixed upstream in images already deployed (forgejo 3, immich-server 2, immich postgres 16, vaultwarden 4, two unmapped); n8n not scanned (Docker Hub rate limit). Not introduced by this PR: triage in #368. Owner decision (MCDA 440/500): merge this bootstrap PR under a waiver naming the Trivy step and #368; every later gate stays red until #368.
- Bootstrap: this PR adds `.github/allowed_signers`, which `attest.sh verify` reads from `origin/main`, so `just merge` cannot verify it yet. Owner decision: last merge through `gh pr merge` with a recorded waiver, logged in `PROJECT_LOG.md`.

## 🔴 Must Have

_None open._ Fixed in `a2cf8a7`:

- `justfile` `test` `[adversarial]` · ran only the wiring tests · now runs every `*-test.sh` suite, and a wiring test fails on a suite outside the loop.
- `.claude/skills/pr-cycle/SKILL.md` `[adversarial][docs]` · still merged with `gh pr merge --delete-branch` · now `just merge`.
- `pr-workflow`, `AGENTS.md`, `CONTRIBUTING.md` `[adversarial][docs][design]` · five dead GitHub checks presented as the gate · now the `gate` attestation.
- `.claude/skills/infra-patterns/SKILL.md` `[adversarial][docs]` · stale shellcheck command · now `just check`.
- `.claude/rules/docs-conventions.md` `[adversarial][docs]` · unpinned `npx` markdownlint · now `mise x --`.
- `.claude/rules/security-invariants.md` `[adversarial]` · allowed AI trailers that `merge-pr.sh` strips · aligned on the no-AI-trace rule (owner decision, MCDA 440/500).

## 🟡 Should Have

_None open._ Fixed:

- `justfile` gate `[adversarial][design][security][tests]` · empty image list passed Trivy · refused; `service-images.sh` exits 2 on an unreadable file and names skipped images.
- lint configs `[adversarial]` · nested `.claude/worktrees/` linted from the main checkout · excluded (markdownlint, yamllint, lychee).
- `scripts/test-local-ci.sh` `[tests]` · substring checks of the gate · the gate body now runs against stubs (dirty tree, Trivy failure, empty list, attested head); hooks, the 100-character limit and refusal reasons are tested. Mutation check: 4 of 5 mutants killed, the survivor is equivalent (`set -e` stops the loop).
- branches `[adversarial]` · `just merge` keeps remote branches · `delete_branch_on_merge` enabled (owner decision, MCDA 460/500).
- waiver wording, env-file guard, ADR 0016 gaps, `CONTRIBUTING.md` enforcement claim, uncited issues (#365 filed) `[adversarial][design][docs]`.

## 🔵 Nice to Have

- `scripts/test-local-ci.sh` `[adversarial][tests]` · each run still leaves a `mise` trust entry for its temp repo · remove it in the `EXIT` trap.
- `scripts/check-commit-msg.sh:2`, `attest.sh`, `merge-pr.sh` `[adversarial]` · issue numbers are agents-skills ones · kept as verbatim copies.
- `mise.toml` `[adversarial]` · `gh`, `jq`, `curl` not listed as system prerequisites.
- `scripts/merge-pr.sh` Forgejo path `[adversarial]` · branch deletion is GitHub-only · note for #311.

## ⚪ Disagree / Intentional

- `.github/workflows/*` `[adversarial][design]` · not mirrored: Actions disabled, removal tracked in #314.
- `scripts/service-images.sh` parses with `sed`, not `docker compose config --images` `[design]` · the latter fails on 6 of 10 services without their `.env`.
- Out of scope, pre-existing: `security-invariants.md:86` five required checks and strict mode (#359); the expired n8n Trivy waiver (`.trivyignore.yaml`), which may turn the first `just gate` red.

## Per-dimension summary

- Adversarial: 6 Must in round 1, all fixed; gate open in round 2.
- Design: no over-engineering; fail-open Trivy loop fixed.
- Docs: stale merge and lint procedures removed across five files.
- Tests: wiring suite grown from 25 to 54 checks, gate tested by behaviour.
- Security: no Must; SC2337 edits equivalent; no secret in the diff.
- Correctness: `just check` green, 10.5 s.
