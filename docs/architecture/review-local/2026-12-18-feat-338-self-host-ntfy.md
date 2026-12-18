# Local review — bb-homelab (feat/338-self-host-ntfy)

- Date: 2026-12-18
- Commit: 7049baf (round 1), b72e6e3 (round 2), b41bf3e (round 3)
- Scope: branch diff `origin/main...HEAD`
- Checks run: adversarial (fresh reviewer, 2 rounds) · design · docs · tests · containers · security (gitleaks, diff read) · correctness (adversarial, live ntfy container)
- Verdict: fix Must Have first → fixed · Must 9 · Should 14 · Nice 6

## Adversarial review (#236)

- Round 1 on `7049baf`: Must 4 · Should 9 · Nice 6 · unverified 2 · Push gate: closed
- Round 2 on `b72e6e3`: 17 fixed · 0 not fixed · 0 regressed · new Must 0 (new Should 1: empty body without iconv; Nice 2: `-K -` assertion, token expiry date) · **Push gate: open**
- Round 3 on `b41bf3e`: 3 fixed · 0 not fixed · 0 regressed · new Must 0 · Nice 1 (curly apostrophe, README:161, left as is) · **Push gate: open**
- Optional second review (owner's own account): not run (never a gate step)

## Pre-merge gate (head SHA 7049baf, `--push` mode)

| Step | Result |
|---|---|
| 0 CI mirror | ✅ shellcheck (`-e SC1091`, all repo scripts) · ✅ yamllint (0 errors) · ✅ markdownlint-cli2 0.13.0 (0 errors) · hadolint n/a (no Dockerfile) · CodeQL, Scorecard, dependency-review: CI-only |
| 1 Tests | ✅ `test-notify.sh` 56/56 under dash, bash, `bash --posix`, `zsh --emulate sh` · ✅ end-to-end smoke on a throwaway ntfy v2.38.4 with the branch `server.yml` (ACL, 403s, long UTF-8 message, `require_login`) |
| 2 Coverage | n/a — no application code (project deviation, CLAUDE.md); every case of `notify.sh` has a test |
| 3 SonarQube | ✅ PASSED on 7049baf |
| 4 Secrets | ✅ gitleaks clean (`origin/main..HEAD`) · no tracked `.env` · diff read: nothing sensitive |
| 5 E2E/smoke | ⏸ deferred: Pi deployment and phone test by the owner |

- Gate: `--push`: **pre-push green**, Pi deployment and phone test deferred (never GREEN)
- Trivy (repo policy CRITICAL, `--ignore-unfixed`, arm64): 0 CRITICAL; 8 HIGH in Go stdlib 1.27.4 / `x/net` 0.63.0, fixed upstream, v2.38.4 is the latest image

## 🔴 Must Have

- `docs/decisions/0004-monitoring-architecture.md:79` `[adversarial|design]` · single Telegram channel reversed without a superseding ADR · fixed: ADR 0015 (both MCDAs, two-channel consequence), ADR 0004 status, index, present-tense wording in `telegram-bots.md` and the ntfy README
- `services/ntfy/README.md:98` `[design]` · the `ntfy` Kuma monitor could alert through ntfy itself · fixed: notified by Telegram only (README, Kuma README, ADR 0015, diagram)
- `docs/decisions/0007-docker-published-ports-binding.md:52` `[adversarial|design]` · tailnet-IP compose list misses ntfy · fixed
- `network/README.md:33` `[adversarial]` · no 2586/tcp row in the exposure table · fixed
- `services/caddy/README.md:50` `[adversarial]` · bootstrap network loop misses `ntfy` (and `penpot`, pre-existing): Caddy would not start · fixed, both added
- `services/ntfy/server.yml:3`, `.env.example:2`, `docker-compose.yml:12` `[docs]` · dead README section references · fixed
- `services/ntfy/scripts/test-notify.sh:76` `[tests|adversarial]` · "curl not run" only checked the last sad path · fixed: checked inside `expect` for every exit 2
- `services/ntfy/scripts/test-notify.sh` `[tests]` · no stderr assertion, `-K -` not asserted · fixed
- `services/ntfy/scripts/test-notify.sh:59` `[tests|adversarial]` · `VAR=x expect` leaks under `zsh --emulate sh` (1 failure) · fixed: each case runs in a subshell

## 🟡 Should Have

- `services/ntfy/scripts/notify:67` `[adversarial]` · body over 4096 bytes → 400, alert lost · fixed: cut to 4000 bytes on a UTF-8 boundary (verified live: a split character gives 400 without the fix)
- `AGENTS.md:90` `[adversarial|design]` · `notify` not matched by the lint glob · fixed: renamed `notify.sh`, symlinked as `notify`
- `services/ntfy/README.md` `[adversarial]` · no `/etc/hosts` step for the PC · fixed
- `services/uptime-kuma/README.md:73` `[adversarial]` · probe list misses ntfy · fixed
- `services/caddy/Caddyfile:244` `[adversarial]` · comment claims publishing from the PC web app · fixed
- `services/ntfy/README.md:136` `[adversarial]` · token expiry enforced by nothing · fixed: issue #340
- `services/ntfy/README.md:102` `[adversarial]` · tailnet policy may block 2586 (unverified) · fixed: check step in the Android section
- `services/ntfy/README.md:131` `[docs|design|adversarial]` · curl fallback puts the token in argv · fixed: stdin form
- `services/ntfy/docker-compose.yml:52` `[containers]` · healthcheck on `localhost` · fixed: `127.0.0.1`
- `services/README.md`, ntfy README `[docs]` · "replaces Telegram" wording · fixed: "émetteur par émetteur"
- `docs/architecture/diagrams/monitoring/03-component.md`, `06-data-flow.md` `[design]` · diagrams show a single channel · fixed
- `services/ntfy/scripts/test-notify.sh` `[tests]` · missing cases (tags newline, unknown option, missing option value, three args, priority 0/6, word values, 64-char topic, empty topic, token trim, default token path, quote in token) and `HOME` not isolated · fixed
- `services/ntfy/scripts/notify:63` `[adversarial]` · token accepted `"` and `\` · fixed: letters, digits and `_` only
- `services/ntfy/server.yml` `[adversarial]` · web UI loads without login · fixed: `require-login: true`

## 🔵 Nice to Have

- `services/ntfy/README.md:96` `[adversarial]` · cron PATH lacks `~/.local/bin` · fixed: one sentence
- `PROJECT_LOG.md:2561` `[adversarial]` · MCDA cited in another repository · fixed: matrices in ADR 0015
- `services/ntfy/README.md` `[docs]` · 03:45 backup slot note · already in the Sauvegarde section
- `services/ntfy/README.md:34` `[docs]` · "Immich et Jellyfin passent déjà" stale · fixed: Immich only, ADR 0010
- `services/ntfy/scripts/notify:67` `[design]` · `--retry 2` on POST may duplicate a notification · accepted for alerts
- image v2.38.4 `[adversarial]` · 8 HIGH Go CVEs · watch for the next ntfy release

## ⚪ Disagree / Intentional

- `services/ntfy/scripts/notify` `[design]` · "drop the helper, no caller yet" · the brief and the owner-approved plan require a `notify` helper for the phone test and for scripts on the Pi and PC; kept, now linted and tested
- `services/ntfy/docker-compose.yml:7` `[adversarial]` · hard-coded tag + digest instead of a variable · docker-hardening digest pinning
- `services/ntfy/server.yml:21` `[adversarial|design]` · `behind-proxy` unset · phone reaches the direct port; trusting `X-Forwarded-For` would let a client pick its rate-limit identity
- `services/ntfy/docker-compose.yml:35` `[design]` · fifth hard-coded tailnet IP · ADR 0007 writes it in each compose on purpose
- repo-wide `.github/dependabot.yml` missing `[containers]` · pre-existing, CI configuration: follow-up for the owner

## Per-dimension summary

- Adversarial: 4 Must on docs and ADR drift, live-verified script and config; all fixed.
- Design: ADR 0015 needed, ntfy must not watch itself; helper kept by owner decision.
- Docs: dead references and stale wording fixed.
- Tests: suite rebuilt, 25 → 56 cases, portable across four shells.
- Containers: conformant; healthcheck host fixed.
- Security: gitleaks clean, token never in argv, ACL verified live.
- Correctness: long and UTF-8 messages, header injection, ACL 403s verified on a live container.
