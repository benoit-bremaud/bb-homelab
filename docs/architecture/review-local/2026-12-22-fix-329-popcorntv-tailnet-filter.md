# Local review — bb-homelab (branch fix/329-popcorntv-tailnet-filter)

- Date: 2026-12-22
- Commit: b969343, then a last commit with wording fixes and this report
- Scope: branch diff origin/main...HEAD (Caddyfile, tailnet filter test, local CI wiring, docs)
- Checks run: adversarial (fresh reviewer, 3 rounds) · design · docs · tests · security and correctness (covered by the adversarial rounds and a manual read of the diff, no separate flow)
- Verdict: ship as-is · Must 0 open · Should 0 open · Nice 0 open

## Adversarial review (#236)

- Round 1 on `f17123b`: Must 0 · Should 3 · Nice 4 · unverified 1 · Push gate: open
- Round 2 on `9590948`: 7 fixed · 0 not fixed · 0 regressed · new Must 1 · new Should 2 · new Nice 2 · Push gate: closed
- Round 3 on `b969343`: 5 fixed · 0 not fixed · 0 regressed · new Must 0 · new Nice 2 (wording, fixed in the last commit) · **Push gate: open**
- Optional second review (owner's own account): not run

## Pre-merge gate

Run on the pushed head by `just gate`; the signed note on `refs/notes/gate` holds the result.

| Step | Result |
|---|---|
| 0 CI mirror | GitHub Actions disabled; `just check` is the local equivalent |
| 1 Tests | ✅ `just check` exit 0 on `b969343` (131 wiring checks) · ✅ `just test-docker` 8 groups |
| 2 Coverage | n/a — no application code (project replaces coverage by linters, `CLAUDE.md`) |
| 3 SonarQube | ✅ PASSED on `f17123b`; runs again in `just gate` |
| 4 Secrets | ✅ gitleaks clean on `b969343` · no tracked .env but the templates · diff read: nothing sensitive |
| 5 E2E/smoke | the real Caddyfile in the pinned image (`just test-docker`); on the Pi after the deployment |

## 🔴 Must Have

_None open._ Fixed:

- `services/caddy/tests/tailnet-filter-test.sh` `[tests]` · only `127.0.0.1` was tried from outside: a filter opened to the LAN or to global IPv6 stayed green.
- `services/caddy/tests/tailnet-filter-test.sh` `[tests]` · a closed health or push path stayed green.
- `docs/decisions/0016-hardened-ci-baseline.md` `[adversarial]` · the table of tiers did not know `just test-docker`.

## 🟡 Should Have

_None open._ Fixed:

- `justfile` `[adversarial|design]` · the test needs Docker, which a job of the future runner will not have: moved to `just test-docker`, run by the pre-push hook and `just gate` (owner decision, 450/500).
- `services/caddy/Caddyfile` `[adversarial|docs]` · `respond` now also runs before `basic_auth` and `forward_auth`: documented, no site uses them today.
- `services/caddy/tests/tailnet-filter-test.sh` `[tests]` · admin pages and tailnet access to every site were not checked.
- `CONTRIBUTING.md`, `CLAUDE.md`, `AGENTS.md`, `services/caddy/README.md` `[adversarial|docs]` · stale or imprecise descriptions.

## 🔵 Nice to Have

_None open._ Fixed: readiness of every site, message on a broken Caddyfile, health path required for a new site, rules linked from the `new-service` skill, reason of the import rule.

## ⚪ Disagree / Intentional

- `lefthook.yml` `[adversarial]` · a push fails when Docker is down · owner decision, better than a silent skip.
- `services/caddy/tests/tailnet-filter-test.sh` `[design]` · the runner refusal is tested before #288 adds it · it backs a claim of the threat model.

## Per-dimension summary

- Adversarial: gate open after round 3 · Design: fix at the right level, one Should · Docs: 3 Should, 1 Nice · Tests: 2 Must, 2 Should, 2 Nice · Security: no secret, filter stricter than before · Correctness: the test turns red without the `order` option, without a site's import, and with a new site left out of the list

## Out of scope (follow-up)

- popcorntv repository, `deploy/homelab/Caddyfile:3-4` `[adversarial]` · the reference copy does not say that the site needs the global `order` option.
