# Local review — bb-homelab (fix/368-trivy-image-triage)

Pre-push review of the triage of the Critical CVEs that turned `just gate` red (#368).

- Date: 2026-12-22
- Commit: 3e53802
- Scope: branch diff `origin/main...HEAD`
- Checks run: adversarial (fresh reviewer, 2 rounds) · containers (docker-auditor) · checks (`just check`, SonarQube, Trivy loop) · design, docs and tests n/a (config and docs only, no code)
- Verdict: ship · Must 0 · Should 0 · Nice 3

## Adversarial review (#236)

- Round 1 on `be8a92f`: Must 2 · Should 2 · Nice 1 · unverified 1 · Push gate: closed
- Round 2 on `3e53802`: 2 Must fixed · 2 Should addressed · Nice fixed · unverified fixed · new Must 0 · **Push gate: open**
- Optional second review (owner's own account): not run (never a gate step)

## Pre-merge gate (head SHA 3e53802)

| Step | Result |
|---|---|
| 1 Tests | ✅ `just check`: test-local-ci 54 checks, backup suites ok |
| 2 Coverage | n/a: no application code (CLAUDE.md, known deviations) |
| 3 SonarQube | ✅ PASSED (scan run in `--push` mode, config-only repo) |
| 4 Secrets | ✅ gitleaks clean (225 commits) · no tracked .env · diff read: nothing sensitive |
| 5 E2E/smoke | n/a: no product build; Trivy loop of `just gate` run by hand: 19 images rc=0 |

- Gate: `--push`: **pre-push green** — `just check` passed; `just gate` (attestation) deferred to the pushed head

## 🔴 Must Have

- `.trivyignore.yaml` `[adversarial]` · Immich waivers contradicted ADR 0010 and opened the README pre-deploy scan · fixed in 3e53802: ADR 0010 amendment, README scan without the waiver file (owner MCDA 455 vs 365)
- `services/vaultwarden/scripts/login-alert.sh:39` `[adversarial]` · Vaultwarden 1.38.0 passkey failures (`Invalid credential.`) were not counted · fixed in 3e53802

## 🟡 Should Have

- `Closes #368` `[adversarial]` · Pi still runs Forgejo 15.0.12 and Vaultwarden 1.37.5 · intentional: #368's done-when is the gate on `main`; the Pi deploys follow the merge with the owner, named in the PR body
- `services/n8n/docker-compose.yml:11` `[adversarial|containers]` · the registry change recreates n8n (and cloudflared) at the next `up -d`; same digest `sha256:83ec9349…` · named in the PR body; digest pin left to #352

## 🔵 Nice to Have

- `.trivyignore.yaml:149` `[adversarial]` · "Gate only" is stated on one Immich entry, not in the section comments · ADR and README carry the rule
- `.claude/skills/restore-test-n8n/SKILL.md:85` `[containers]` · still `docker.n8n.io/n8nio/n8n:2.16.0` · pre-existing, #221
- `.trivyignore.yaml` `[containers]` · `--ignore-unfixed` hides unfixed backlog · pre-existing, #219

## ⚪ Disagree / Intentional

- `.github/dependabot.yml` `[containers]` · absent · GitHub-hosted automation is out per the local-CI-only rule (owner rule 2026-11-07); image bumps stay manual, tracked by #219
- `docs/decisions/0011-forgejo-git-forge.md:67` `[adversarial]` · still says 15.0.12 · the ADR records the decision as taken; the pin lives in the compose file

## Per-dimension summary

- Adversarial: 2 Must fixed in round 2, gate open · Containers: no Must from the diff, waiver format sound · Checks: `just check` green, SonarQube PASSED, Trivy loop 19/19 · Design, docs, tests: n/a (no code)
- Out of scope: the Jellyfin and Kuma protobufjs waivers expire on 2027-01-04 (#219)
