# Local review — bb-homelab (branch docs/282-model-forgejo-ci-runner)

- Date: 2026-12-22
- Commit: efa3300 (diagrams final), then this report only
- Scope: branch diff origin/main...HEAD (two diagrams under `docs/architecture/diagrams/forgejo-ci/`; links in ADR 0013, ADR 0016, the Forgejo README and the Forgejo deployment diagram)
- Checks run: adversarial (fresh reviewer, 4 rounds) · docs · secrets; design, tests and correctness not applicable (documentation only, no code); security covered by the adversarial rounds
- Verdict: ship as-is · Must 0 · Should 0 · Nice 0 open

## Adversarial review (#236)

- Round 1 on `2dea24a`: Must 3 · Should 5 · Nice 5 · unverified 1 · Push gate: closed
- Round 2 on `4c66e13`: 14 fixed · 0 not fixed · 0 regressed · new Must 2 · new Nice 2 · unverified 1 · Push gate: closed
- Round 3 on `83cbc48`: 5 fixed · 0 not fixed · 0 regressed · new Must 0 · new Should 1 · Push gate: open
- Round 4 on `efa3300`: 1 fixed · 0 not fixed · 0 regressed · new Must 0 · new Should 1 and Nice 1 on this report, both fixed · **Push gate: open**
- Optional second review (owner's own account): run on `32f0c31`, no finding (never a gate step)

## Pre-merge gate (head SHA 32f0c31)

| Step | Result |
|---|---|
| 0 CI mirror | GitHub Actions disabled; `just check` is the local equivalent |
| 1 Tests | ✅ `just check` exit 0 on `32f0c31` (54 wiring checks, backup suites) |
| 2 Coverage | n/a — documentation only (project replaces coverage by linters, `CLAUDE.md`) |
| 3 SonarQube | ✅ PASSED on `32f0c31` (`bb-homelab`) |
| 4 Secrets | ✅ gitleaks clean (full history) · no tracked .env · diff read: nothing sensitive |
| 5 E2E/smoke | n/a — no runtime change |

- Trivy on the service images: ✅ no unwaived Critical; popcorntv not scanned (local build, no published image)
- Gate: **GREEN** — `just gate` exit 0, `attest: gate verified on 32f0c31`; re-run on the report-only commit that follows

## 🔴 Must Have

_None open._ Fixed: branch protection ignored the `gate` status and signed commits (ADR 0016); runner drawn as persistent instead of ephemeral; image Trivy scan listed as never run by the runner; false claim on the job token rights; Caddy refusal placed outside the `tailnet_only` block.

## 🟡 Should Have

_None open._ Fixed: path to the Forgejo registry, default cache server, Docker socket target, trust zone name, clipped titles, duplicated notes, wording on `pull_request_target`.

## 🔵 Nice to Have

_None open._

## ⚪ Disagree / Intentional

- `docs/architecture/diagrams/forgejo-ci/08-deployment.md` `[adversarial]` · runner re-registration left open · neither ADR 0013 nor ADR 0016 settles it; the note assigns it to #283, before #289.
- `docs/architecture/diagrams/forgejo-ci/08-deployment.md` `[docs]` · two stereotypes in the legend · Mermaid clips the second title line of a nested frame.

## Open risks handed to #283

- Re-registration credential of the ephemeral runner, out of reach of jobs.
- Runner cache server, open to jobs by default: cache poisoning.
- Job token on a same-repository branch: the Forgejo v15 documentation contradicts itself; assume write access (push, `gate` status, merge) until tested.

## Per-dimension summary

- Adversarial: gate open in round 3 · Docs (separate audit): 3 Must, the same as adversarial round 1, and 5 Should, all fixed · Design, Tests, Correctness: n/a · Security: no secret, no address; three risks handed to #283

## Out of scope (follow-up)

- `docs/decisions/0016-hardened-ci-baseline.md:57-59` `[adversarial]` · says the Forgejo port of `attest.sh` and `just merge` awaits #311, but both scripts already contain that path · to settle in #311.
