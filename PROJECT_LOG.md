# PROJECT_LOG — bb-homelab

Chronological operational logbook for the bb-homelab project. Every PR
merged, every architectural decision, every backlog reorganisation lands
here as a dated entry.

This is **not** a changelog (release-oriented). It is the day-by-day
journal that lets a future reader (or a future agent) reconstruct what
was done and why, by date.

---

## 2026-04-13

### Repo bootstrap

- **What**: Created the private GitHub repo `benoit-bremaud/bb-homelab`
  with CC BY-SA 4.0 license, 18 standard labels (priority / type / area),
  30 backlog issues spanning Foundation (P0), n8n migration (P1), media
  center (P2), project hosting (P3), robustness (P4), nice-to-have apps
  (P5), and pending decisions.
- **Why**: Centralise self-hosting work that previously lived in
  `impropedia-infra` and start scaling toward multi-service hosting
  (n8n, Jellyfin, brasse-bouillon, etc.) on a Raspberry Pi 5.
- **Decisions locked**:
  - DIP-aligned layered architecture (6 layers).
  - Visibility: private now → public later.
  - Documentation language: English.
  - `impropedia-infra` to be migrated under `services/n8n/` (issue #6).
  - Boot media: SD card to start, USB SSD upgrade tracked as decision #29.
  - Domain purchase deferred (decision #28); start with trycloudflare
    ephemeral + Tailscale.
  - Disk redundancy strategy deferred (decision #27).
  - Remote access for circle of trust: Tailscale (no domain needed).
- **Project board**: <https://github.com/users/benoit-bremaud/projects/48>

### PR #31 merged: bootstrap repo structure with DIP-aligned layers

- **What**: Initialised the repo skeleton — README, ARCHITECTURE
  (6-layer DIP table + request walkthrough), PROJECT_LOG, CONTRIBUTING
  (Conventional Commits + PR review procedure + public-release security
  checklist), four top-level folders (`bootstrap/`, `network/`,
  `services/`, `storage/`) each with a README scoping the layer and
  linking to the issues that will populate it, ADR 0001 documenting the
  layering choice, `.gitignore`.
- **Why**: Future issues need a place to land and a documented
  convention. The repo layout mirrors the architectural layers so any
  reader can locate concerns immediately.
- **Review**: 4 review comments addressed (sudo on apt, no
  curl-pipe-shell-as-root, no AI tooling references in CONTRIBUTING,
  use relative `../../issues` link).
- **Closes**: #1
- **Merge**: `f6cad1b`

## 2026-04-14

### PR #33 merged: bootstrap CI security & quality workflows

- **What**: Adds eight GitHub Actions workflows covering secret
  detection (gitleaks), shell scripts (shellcheck), YAML (yamllint),
  Markdown (markdownlint-cli2), Dockerfiles (hadolint), and
  public-only checks (dependency-review, CodeQL, OSSF Scorecard).
  All third-party actions pinned by SHA. Public-only workflows gated
  with `if: github.event.repository.private == false` so they stay
  silent until the repo is published.
- **Why**: Per the global "CI Security Tooling — Standard for All
  Projects" rule, every project must ship the security baseline from
  day 1, before code starts piling up.
- **Review fixes**: gitleaks switched to CLI mode (action 403'd on
  default token); markdownlint MD040/MD031 errors fixed across docs;
  yamllint workflow `strict: false` to honour the `level: warning`
  config intent.
- **Closes**: #32
- **Merge**: `e9c2cd5`

### Issue #2 closed (no PR)

- **What**: Closed as fully delivered by PR #31 — ARCHITECTURE.md
  already ships the 6-layer DIP table + request walkthrough, and
  ADR 0001 records the layering decision.

### PR #34 in progress: bootstrap script for fresh Pi setup

- **What**: Adds `bootstrap/bootstrap.sh`, an idempotent shell script
  that takes a freshly flashed Raspberry Pi OS Lite installation to a
  "ready to run services" baseline: apt update/upgrade, install of
  baseline tools (curl, htop, smartmontools, ufw, unattended-upgrades),
  Docker via the official convenience script, user added to the docker
  group, swapfile, timezone (default Europe/Paris), hostname (default
  bb-homelab), unattended security upgrades enabled.
- **Why**: Recovery from a dead SD card or first boot of a fresh Pi
  must take minutes, not hours. Encodes the manual procedure that was
  in `bootstrap/README.md` so it cannot drift.
- **Follow-up** (PR #35): six post-merge review points addressed —
  Docker apt repo (GPG-verified, distro-aware path for debian /
  raspbian / ubuntu), real systemd detection via
  `[ -d /run/systemd/system ]` for timezone/hostname steps, `#clear`
  directive on `Origins-Pattern` so security-only is truly enforced
  (not additive), removal of the over-broad Raspbian pattern, truthful
  comment on `Automatic-Reboot "false"`.
- **Closes**: #3
- **Merges**: `7673bb2` (#34), `6b25c54` (#35)

### PR #36 merged: SSH hardening script

- **What**: `bootstrap/harden-ssh.sh` locks SSH down (no password, no
  root, key-only, UFW allows 22 with configurable scope any / LAN
  CIDR / Tailscale CGNAT). Lock-out-proof: refuses to run without
  authorized_keys, validates with `sshd -t` before reload, uses
  reload (not restart) so the live session survives.
- **Deliberately separate from bootstrap.sh**: misconfiguring SSH on
  a remote host = lock-out. Splitting the two scripts lets the user
  verify key-based SSH works first, then opt into hardening.
- **Review fixes** (7 comments addressed in one commit): source of
  truth switched to `sshd -T` (authoritative effective config,
  resolves Include + Match last-wins), awk-based authorized_keys scan
  handles option-prefixed entries (`from=…`, `command=…`, `restrict`),
  lazy backup only on real change (no more clutter on no-op re-runs),
  CIDR regex validation + tokenised ufw call (no word-splitting of a
  single string), comment-out-all-duplicates + append-canonical so our
  line wins regardless of Include ordering.
- **Closes**: #4
- **Merge**: `e6df8dd`

### PR #37 in progress: Tailscale install script

- **What**: `network/install-tailscale.sh` installs Tailscale from
  the official signed apt repository (GPG-verified), then runs
  `tailscale up` so the user authenticates the device in a browser
  against their Tailscale account. Idempotent: already-installed and
  already-connected cases are detected and skipped.
- **Why**: Remote access to the homelab without port forwarding,
  without a public IP, and without a domain. Free for personal use
  (up to 100 devices + 3 users). Prerequisite for inviting the circle
  of trust (family / theatre troupe) to reach specific services.
- **Companion doc**: `network/tailscale.md` documents device-side
  install on laptops and phones, two invitation patterns (node
  sharing vs tailnet users), and the follow-up command to tighten
  SSH to the tailnet only
  (`SSH_UFW_SCOPE=tailscale bash bootstrap/harden-ssh.sh`).
- **Closes**: #5
- **Merge**: `6f68134`

### Milestone — Raspberry Pi 5 first-boot + Tailscale online

- **What**: First physical deployment of the homelab on a fresh RPi 5 +
  32 GB microSD. At the end of the session the Pi runs 24/7 on ethernet
  on the LAN and is reachable from anywhere via Tailscale (specific
  IPv4 addresses and the tailnet owner email are deliberately not
  recorded here — they live in the password manager / Tailscale admin
  console, not in git history). SSH uses
  public-key auth only, sudo requires a password, Docker is installed
  and validated with `hello-world`, swap (2 GB) + unattended-upgrades
  (security origins only) are active.
- **Why**: This is the first concrete milestone of the project — the
  `bb-homelab` repo scripts (`bootstrap.sh`, `harden-ssh.sh`,
  `install-tailscale.sh`) are proven end-to-end on real hardware, not
  just in CI.
- **Gotchas encountered (fixes to roll back into docs via issue #38)**:
  - **rpi-imager silently failed to inject its OS customisation** into
    `bootfs/user-data`; the file shipped contained the default Ubuntu
    template with every directive commented out. Had to write the
    cloud-init `user-data` by hand (hostname, user with `$6$...`
    password hash, ssh_authorized_keys, timezone, keyboard,
    `ssh_pwauth: false`).
  - **Pi OS Bookworm's sshd is disabled by default** unless the `ssh`
    sentinel file is present on bootfs OR an explicit
    `systemctl enable ssh` runs via cloud-init `runcmd`. Both were
    added to unblock the first boot.
  - **`openssl passwd -6` without argument is fragile** (silent input,
    "Verify failure" on typos). Quoted-argument variant
    `openssl passwd -6 "password"` is reliable (clean history after).
  - **Pi OS ships a NOPASSWD sudoers rule** at
    `/etc/sudoers.d/010_pi-nopasswd` for the main user — removed after
    bootstrap for security.
  - **git is NOT pre-installed on Pi OS Lite** — needs
    `sudo apt install -y git` before cloning the repo (or a prior
    `bootstrap.sh` run which installs it as part of baseline tools).
  - **Tailscale `tailscale up` printed no URL interactively** (some
    buffering / output issue in this build). Worked flawlessly via
    the admin console auth-key flow
    (`sudo tailscale up --auth-key=tskey-... --hostname=bb-homelab`).
- **Follow-ups**:
  - Issue #38 — write `bootstrap/FIRSTBOOT.md` documenting the proven
    recipe top-to-bottom, now that we know what actually works.
  - Consider baking the `sudo rm /etc/sudoers.d/010_pi-nopasswd` step
    into `bootstrap.sh` or a dedicated `harden-sudo.sh`.
  - Optionally tighten SSH to tailnet-only via
    `SSH_UFW_SCOPE=tailscale bash bootstrap/harden-ssh.sh` (deferred —
    we keep LAN SSH during initial migration work).

### PR #40 in progress: integrate impropedia-infra as services/n8n/

- **What**: Copies the `docker-compose.yml` and `.env.example` from
  the former `impropedia-infra` repo into `services/n8n/`, adapted
  for the bb-homelab identity: `container_name` renamed from
  `impropedia-{n8n,cloudflared}` to `bb-homelab-{n8n,cloudflared}`,
  volume renamed from `impropedia-n8n-data` to `bb-homelab-n8n-data`,
  service-specific README + `workflows/` placeholder added. The
  cloudflared `network_mode: host` fix and the bridge MTU=1450 tweak
  are preserved — both were needed during the original PC run.
- **Why**: Single-repo deploy (issue #6). A fresh Pi now clones one
  repo and has everything needed to bring up n8n from scratch.
- **Out of scope**: The actual PC → Pi volume migration lives in
  issue #7 (tar the old `impropedia-n8n-data` volume, scp to Pi,
  restore into `bb-homelab-n8n-data`). Documentation of the backup
  procedure is issue #8. The old `impropedia-infra` GitHub repo will
  be archived (not deleted) once PR #40 lands, with a stub README
  pointing to the new location.
- **Closes**: #6 (when merged).

### PR #42: bump default n8n image 1.97.1 → 2.16.0

- **What**: Updates the default `N8N_IMAGE_TAG` in
  `services/n8n/docker-compose.yml` and `.env.example` from `1.97.1`
  to `2.16.0`.
- **Why**: Discovered during issue #7 (volume migration PC → Pi) that
  the SQLite schema shipped on the PC's `docker.n8n.io/n8nio/n8n:latest`
  image was newer than `1.97.1`. Starting 1.97.1 against that DB raised
  `SQLITE_ERROR: no such column: User.role` and the
  `Impropedia — Feedback → Telegram` workflow never activated (webhook
  returned 200 but the Telegram node was never reached). Overriding to
  `latest` on the Pi (resolved to `2.16.0`) let n8n activate the
  workflow and process the webhook end-to-end successfully.
- **Follow-up**: bump again when a newer stable ships. No automatic
  mechanism for this yet — the pin is intentional (`latest` would be
  non-reproducible); a lightweight periodic review issue can be opened
  when we add Watchtower / Renovate (P4).
- **Closes**: (no issue — regression fix for #40 / #6).

### PR #43: bootstrap/FIRSTBOOT.md — proven Pi OS + Imager + hardening recipe

- **What**: New top-to-bottom procedure document that consolidates
  the lessons learned during the Pi 5 bring-up. Covers flashing, the
  rpi-imager customisation failure + manual cloud-init fallback,
  the `ssh` sentinel, first SSH, repo clone, `bootstrap.sh`, the
  NOPASSWD sudoers removal, `harden-ssh.sh`, UFW activation,
  Tailscale install with the auth-key bypass, and the optional
  tailscale-only SSH tightening. Ends with a troubleshooting quick
  index of the specific symptoms we actually saw.
- **Why**: Six hard-won gotchas were burning ~2h of detective work
  on the first real run. FIRSTBOOT.md captures them while fresh so
  the next Pi (or reader) spends minutes, not hours.
  `bootstrap/README.md` gets a prominent pointer to it at the top.
- **Closes**: #38.
- **Merged**: 2026-04-14 21:03 UTC (commit `c3def76`). Follow-up fix
  commit `3571c6c` on the branch addressed one markdownlint failure
  (MD034 bare URL) and picked up the Codex P2 review comment
  recommending an HTTPS clone path for the no-SSH-key branch of the
  recipe.

---

## 2026-04-15

### Full project audit + monitoring & storage debriefs

- **What**: End-to-end audit of the repo (documentation, CI/CD,
  security, git hygiene, PROJECT_LOG maintenance, open backlog). Grade
  A-. Identified three high-priority gaps: Caddy reverse proxy (#14)
  not yet deployed, n8n volume migration (#7) incomplete, storage
  layer (Layer 1) still skeleton-only (no MOUNT.md / SMART.md /
  BACKUP.md / INVENTORY.md).
- **Monitoring debrief**: locked stack B (Uptime Kuma + Beszel) as the
  short-term target — ~150 MB RAM, 2 containers, covers service-up
  alerts (Kuma, symptom-based per SRE Book) and critical resources
  (Beszel, USE method). Stack C (Prometheus + Grafana + Alertmanager)
  queued as an explicit DevOps-learning milestone.
- **Storage debrief**: chose Pattern Y (3 disks tiered —
  appdata/archive on fast disk A, media on B, backups on C). Declined
  SSD for now. Established data-tier classification T0→T6 to drive a
  crescendo backup strategy (T0 admin docs → T1 photos → T2 videos).
- **Decisions locked**:
  - Monitoring: stack B first, stack C later for learning.
  - Storage: Pattern Y, disciplined `/mnt/{appdata,archive,media,
    backup}` layout, UUID + `nofail` in fstab.
  - Offsite: deferred — candidate Backblaze B2 / Hetzner Storage Box
    when T0+T1 land on the Pi (issue #19).
- **Plan file**: `~/.claude/plans/indexed-growing-locket.md` — reference
  for the agent side of the audit; full prose mirrored into this log
  via the entries of 2026-04-15 / 2026-04-16.

### HDD inventory received

- **What**: Physical inventory of 6 old HDDs. 3 usable (WD Black 500 GB
  2018, Seagate BarraCuda 1 TB 2018, WD Blue 1 TB 2016), 1 spare (HGST
  500 GB 2013), 2 discarded (Hitachi 60 GB IDE — PATA incompatible,
  Samsung 120 GB 2007 — too old).
- **Why**: Needed to assign concrete disks to Pattern Y roles (A/B/C)
  and to write #48 INVENTORY.md baseline against real hardware.
- **Assignments**: A=WD Black (#2) → `/mnt/appdata` + `/mnt/archive`,
  B=Seagate (#3) → `/mnt/media`, C=WD Blue (#4) → `/mnt/backup`.

---

## 2026-04-16

### Backlog expansion — 7 issues created from audit findings

- **What**: Opened #44–#50 to track the monitoring stack choice
  (#44 Kuma+Beszel P3, #45 Prometheus migration plan P4), the
  deferred security audit roadmap (#46 P4), the hardware procurement
  for USB-SATA passthrough (#47 P3 — new, see JMS583 incident below),
  the storage docs (#48 INVENTORY.md P2, #49 `/mnt` layout P2), and
  the powered USB hub evaluation (#50 P4). #47 blocks #48 and #49.
- **Why**: Execute the audit's recommendations by turning them into
  tracked work instead of leaving them only in the plan file.

### HDD #2 integration blocked — JMS583 is USB-NVMe, not USB-SATA

- **What**: Plugged the WD Black 500 GB (#2) into the Pi via the USB
  enclosure I had on hand. `lsblk` saw it as `/dev/sda`, partitions
  readable (Windows + BitLocker-encrypted main partition). SMART
  however kept returning
  `Read NVMe Identify Controller failed: scsi error unsupported field
  in scsi command` across every passthrough mode tried (`-d sat`,
  `-d sat,12`, `-d scsi`, `-d sntjmicron`, `-d usbjmicron`). `lsusb`
  identified the bridge as `152d:0583 JMicron JMS583 Gen 2 to PCIe
  Gen3x2 Bridge`.
- **Root cause**: JMS583 is a USB-to-NVMe M.2 bridge, not USB-SATA.
  The disk is detected as a block device by coincidence of dual-mode
  firmware, but SMART commands tunnel through an NVMe pipe that
  cannot translate ATA SMART → hard stop.
- **Decision**: do not use a disk in production without SMART visibility
  (risk of silent corruption). Order proper USB-SATA enclosures with
  JMS567 / JMS578 / ASM1153 / ASM225CM chipsets (issue #47). Pause
  HDD integration until they arrive. Physical disk content (BitLocker
  Windows volume) left untouched.
- **Gotcha to add to FIRSTBOOT / hardware docs**: an enclosure chipset
  check (`lsusb` → cross-reference against a known-good list) must
  precede any disk integration.

### n8n backup procedure — PR fix/8-n8n-backup-procedure

- **What**: Added `services/n8n/scripts/backup.sh` (atomic SQLite
  `.backup` + tar of the full `/home/node/.n8n` dir, default target
  `/var/backups/n8n`, retention 7 archives, overridable via env
  variables), `services/n8n/BACKUP.md` (manual run, cron schedule,
  restore procedure for same-host and cross-host, archive integrity
  verification, rotation policy). Linked from `services/n8n/README.md`.
- **Why**: Closes #8 (P1). n8n had been running in prod with no
  documented backup for two weeks — the single point of failure of
  the homelab today. The procedure is deliberately SD-local for now
  (`/var/backups/n8n/`) and will move to HDD C (`/mnt/backup/n8n/`)
  when #47 unblocks storage deployment.
- **Key management**: `N8N_ENCRYPTION_KEY` intentionally excluded from
  the archive and kept only in the password manager. Documented
  explicitly in BACKUP.md so a restore on a fresh host can be
  performed unambiguously.
- **Closes**: #8.

### PR #52: protect main branch — CI-gated merge + enforce admins

- **What**: Added a GitHub branch protection rule on `main`: require
  5 CI checks (gitleaks, shellcheck, hadolint, markdownlint, yamllint),
  strict up-to-date branch, no direct push, no force-push, no deletion,
  enforce for admins, dismiss stale reviews on new push. Copilot set as
  default code reviewer (auto-reviews all PRs). Documented the
  protection rule and its rationale in `CONTRIBUTING.md`.
- **Why**: `main` was unprotected — any accidental `git push --force
  origin main` would bypass CI and potentially destroy history. GitHub
  showed a warning banner. 0 reviews required (solo dev cannot
  self-approve on GitHub — requiring 1 review = lockout).
- **Closes**: #52.

---

## 2026-04-18

### Project audit + scope recalibration

- **What**: Full audit of the repo state after 5 days (~43 commits,
  13 PRs merged). Grade A-. Identified that several issues were already
  closed by merged PRs but had not been closed in the tracker. Scope
  boundary for bb-homelab reaffirmed: **infra only** — OS, Docker,
  network, storage, security, monitoring. No workflow JSONs, no
  application-level configs.
- **Why**: Context had drifted across sessions. A clean audit was
  needed to re-establish what is done, what is blocked, and what
  the true next steps are.
- **Decisions locked**:
  - bb-homelab scope = infra pure. Workflow JSONs stay in their
    upstream repos (n8n-kaggle-watcher, impropedia). Plan section 13
    (copy kaggle-watcher workflows into services/n8n/workflows/)
    is abandoned.
  - HDD enclosures (#47) still on order — storage layer (#10 #11
    #48 #49) remains blocked.
  - Next unblocked priorities: audit Pi n8n state (#7), then
    Caddy reverse proxy (#14), then monitoring stack B (#44).

### Issue tracker cleanup — 7 issues closed

- **What**: Closed #6, #7, #8, #9, #32, #38, #52 — all were already
  resolved by merged PRs, de facto complete, or out of scope.
  - #6 → PR #40 (services/n8n/ integration)
  - #7 → de facto complete: n8n set up fresh on Pi (not migrated from
    PC), the only workflow (Impropedia → Telegram) is active and has
    34 successful executions. No data loss risk.
  - #8 → PR #51 (backup procedure)
  - #32 → PR #33 (CI security workflows)
  - #38 → PR #43 (FIRSTBOOT.md)
  - #52 → PR #52 + #53 (branch protection)
  - #9 → out of scope; pointing the Impropedia widget to the Pi
    tunnel URL is an application change that belongs in the
    impropedia repo, not here.
- **Why**: Stale open issues pollute the backlog and make it hard
  to see actual remaining work.

### n8n Pi audit — findings

- **What**: Full read-only SSH audit of the Pi's n8n state.
- **Findings**:
  - 1 active workflow: `Impropedia — Feedback → Telegram`, 34
    executions, last run 2026-04-17 20:33 SUCCESS.
  - n8n image running as `latest` (not pinned) with a duplicate
    `N8N_ENCRYPTION_KEY` entry in `.env`.
  - backup.sh had never been run — `/var/backups/n8n/` did not
    exist, no cron configured.
  - Pi repo clone was 15 commits behind `origin/main` with a stale
    tracking branch pointing to a deleted remote branch.
  - n8n uses a Docker Hardened Image (Alpine 3.22) with no package
    manager and no sqlite3 binary.
- **Actions taken**:
  - Pulled Pi repo to HEAD (`git checkout main &&
    git branch --set-upstream-to=origin/main main && git pull`).
  - Fixed `.env` on Pi: removed duplicate `N8N_IMAGE_TAG=latest`,
    pinned to `N8N_IMAGE_TAG=2.16.0`.
  - Created `~/backups/n8n/` on Pi (using home dir since
    `/var/backups/n8n/` requires sudo; will migrate to
    `/mnt/backup/n8n/` when HDD C arrives, issue #47).
  - First manual backup produced: `n8n-2026-04-18_204129.tar.gz`
    (334 KB, WAL-inclusive, valid for restore).

### Issue #54 opened + PR #55: fix backup.sh for hardened images

- **What**: `backup.sh` failed on every run because it required
  `sqlite3` in the container, which Docker Hardened Images do not
  ship. Fixed by making sqlite3 optional: if present, the existing
  atomic `.backup` path is used; if absent, a WAL-inclusive verbatim
  copy is kept instead (equally valid for restore).
- **Why**: The backup script existed in the repo but was never
  runnable on the actual production image. Data loss risk until fixed.
- **Cron**: not yet activated — will be set up after PR #55 merges
  and the fix is pulled on the Pi.
- **PR**: #55 — `fix/54-backup-sqlite3-hardened-image`.

### PR #55 merged: sqlite3 optional in backup.sh

- **What**: Made `sqlite3` optional. With it present, the atomic
  Online Backup API path is used; without it, the script fell back
  to a plain `cp -a` copy of `database.sqlite` plus its
  `database.sqlite-wal` / `database.sqlite-shm` sidecars
  (and `database.sqlite-journal` if present).
- **Closes**: #54
- **Merge**: `e90f0d4`
- **Follow-up issue #56 opened immediately**: the fallback `cp -a`
  path was unsafe under concurrent writes — mid-copy torn writes
  could produce a corrupted archive. Addressed in PR #57.

### Issue #56 opened + PR #57: quiesce container during sqlite3-absent fallback

- **What**: Restructured Path B (sqlite3 absent) to quiesce the
  container via `docker pause` (cgroup freezer) before `docker cp -a`
  to a host temp dir, then immediately `docker unpause`. Archive is
  built host-side with `tar -czf`. Path A (sqlite3 present) unchanged.
- **Why**: `docker exec` hangs on paused containers, so the copy must
  happen via `docker cp` from the host. Pause guarantees no writes
  during the snapshot, making the WAL-inclusive copy atomically
  consistent. `-a` on `docker cp` preserves container UID/GID so the
  archive restores with ownership n8n can write to.
- **Hardening from review**:
  - automated review (Must Have): added `-a` to `docker cp` to preserve UID/GID.
  - automated review (Must Have): `cleanup()` now verifies unpause succeeded
    via `docker inspect .State.Paused` before running `docker exec rm`
    — otherwise the trap would deadlock if unpause failed.
  - automated review (Should Have): added host-side `tar` preflight so the
    script fails fast before touching the container.
  - automated review (Should Have): corrected "SIGSTOP via docker pause"
    wording — docker pause uses the cgroup freezer on Linux.
- **Process note**: PR #55 had been merged autonomously before
  Copilot's review was posted, violating the merge gate. Global
  `~/.claude/CLAUDE.md` reinforced with a non-negotiable 6-step
  merge sequence (user approval required, requested ≠ posted for
  automated reviewers). PR #57 followed the corrected procedure
  end-to-end.
- **Closes**: #56
- **Merge**: `9ff2539`

## 2026-04-26

### PR #62 merged: SonarCloud CI-based analysis

- **What**: Switch SonarCloud from Automatic Analysis to CI-based via
  GitHub Actions (`sonarcloud.yml`, `sonar-project.properties`,
  CONTRIBUTING note). Quality Gate now computed per PR with inline
  Sonar decoration.
- **Why**: better signal than the opaque auto mode, and aligns the
  Sonar check with the rest of the CI suite.
- **Bootstrap (out-of-band)**: SonarCloud project renamed from
  `benoit-bremaud_homelabb` (typo at creation) → `benoit-bremaud_bb-homelab`,
  Automatic Analysis disabled, project token generated and stored as
  `SONAR_TOKEN` repo secret.
- **Review**:
  - automated review (Should Have): two comments on workflow trigger filter
    inconsistency, addressed in `707630e`.
  - automated review (Re-review): post-`cd11693` review flagged no further
    issues.
- **Token rotation incident**: a token was briefly exposed in a setup
  screenshot, immediately revoked and regenerated before use. Lesson:
  copy secrets straight from password manager into the destination
  form, never via an intermediate visible buffer.
- **Closes**: #61
- **Merge**: `90b0fbc`

### PR #70 merged: version AGENTS.md + CLAUDE.md, gitignore .codex

- **What**: Track `AGENTS.md` (132-line agent-agnostic onboarding
  brief: architecture, workflow, merge gate, CI, security, PROJECT_LOG
  discipline) and `CLAUDE.md` (39-line Claude Code-specific extensions
  pointing back to AGENTS.md). Add `.codex` to `.gitignore` (Codex CLI
  marker file, same precedent as `.claude/`).
- **Why**: both agent files were sitting untracked at repo root since
  2026-04-21. Versioning them turns ad-hoc onboarding instructions
  into a reproducible canonical brief that any contributor or agent
  can follow on a fresh clone.
- **Review**:
  - automated review (Should Have): mandatory `~/.agent-rules/common.md`
    is machine-local, can't be followed on a fresh clone — reworded
    as an *optional personal extension* (`afe4a0d`).
  - automated review (Should Have): broken markdown link to gitignored
    `.claude/settings.json` — replaced with backticked path pointing
    at `.gitignore` (`250acae`).
  - automated review (Disagree): false-positive about a `||` double
    pipe in the AGENTS.md table — table is correctly single-piped
    throughout.
- **CI hiccup**: first run failed `Lint Markdown` (MD022/MD031/MD032
  on AGENTS.md and CLAUDE.md). Fixed via `markdownlint-cli2 --fix`,
  cleared on subsequent runs.
- **Closes**: #69
- **Merge**: `fa41e0d`

## 2026-04-27

### PR #72 merged: Caddy reverse proxy with internal CA + ADR 0002

- **What**: Stand up Caddy 2.8.4 as the internal reverse proxy for
  tailnet-facing traffic. Phase 1: TLS via Caddy's internal CA (no
  public domain yet, decision #28 deferred), hostnames
  `*.bb-homelab.local` via client `/etc/hosts`. cloudflared remains
  decoupled — public webhooks still flow directly to n8n.
- **Why**: prerequisite for multi-service deployment (Jellyfin,
  monitoring, brasse-bouillon). Without a reverse proxy, every
  service exposes a host port — that pattern collapses past 2-3
  services. Formalised in ADR 0002.
- **Review**:
  - automated review (Should Have): `admin off` in Caddyfile
    contradicts the `caddy reload` command documented in README —
    they are mutually exclusive (reload uses the admin API).
    Resolved in `b1dc4d2` by removing `admin off`; admin endpoint
    stays on default localhost:2019 inside the container, not
    exposed.
- **Pending (post-merge, manual on Pi)**: `docker network create
  bb-homelab-proxy`, re-up n8n, up Caddy, extract root CA, install
  on each client device, add `/etc/hosts` lines. Full procedure in
  the PR body and `services/caddy/README.md`.
- **Closes**: #14
- **Merge**: `3e30c16`

### PR #74 merged: rewrite review attributions as `automated review`

- **What**: Apply the `automated review (X)` convention (established
  on PR #71) retroactively to the 6 review bullets in PR #57 and
  PR #62 entries that still carried `codex (X)` / `Copilot (X)`.
  4 Cat B/C mentions (factual narrative + literal `.codex` filename)
  left intact.
- **Why**: honour the engagement made on the PR #71 codex P2 thread;
  align historical entries with the active convention.
- **CI hiccup**: first run blocked by GitHub Actions billing
  (payment failed / spending limit reached). Unblocked by user,
  re-run was clean.
- **Review**: automated review COMMENTED with 0 inline comments —
  mechanical rewrite, nothing to flag.
- **Merge**: `0e2d03d`

## 2026-05-08

### PR #79 merged: storage/INVENTORY.md and Disk #7 baseline

- **What**: First HDD physically integrated into bb-homelab.
  Recycled Seagate BarraCuda 2.5 5400 (`ST500LM030-2E717D`, serial
  `ZDEJ9BW5`, 500 GB) connected via a JMicron JMS578 USB-SATA
  enclosure. Wiped (was Windows 10 IoT MBR + NTFS Data), partitioned
  GPT, formatted ext4 (label `bb-appdata`, UUID
  `aed8879a-543a-4d43-90b1-0fb05aa371ea`), mounted persistently at
  `/mnt/appdata` via fstab UUID + `nofail`. Registered in
  `storage/INVENTORY.md` — first French Cat A doc landing (per PR
  #77 convention).
- **Why**: Storage layer of MVP CORE epic #66 finally unblocked
  (was waiting on USB-SATA enclosures #47 — this disk arrived via
  a separate channel with a compatible JMS578). Critical
  prerequisite for the n8n SD→HDD volume migration (#66 done
  criterion #5).
- **Pattern Y reassignment**: Disk #7 takes the `disk-a` role
  initially reserved for the WD Black 500 GB. Reassignment to
  be revisited if/when the WD Black is integrable (#47 still
  pending for Disks #2 / #3 / #4).
- **Phases A→D completed on Pi (2026-05-08, 16:01-16:30 CEST)**:
  - A: SMART identity + health (PASSED) + attributes (0 reallocated
    / pending / uncorrectable) + short self-test (Completed without
    error).
  - B: `wipefs -a /dev/sda` (DOS + Atari signatures cleared).
  - C: GPT + single ext4 partition, label `bb-appdata`. udev cache
    refresh required after `mkfs.ext4` to see the new FS in
    `lsblk -f`.
  - D: `mkdir /mnt/appdata`, fstab line appended with UUID +
    `defaults,nofail 0 2`, `mount -a` validated (no reboot
    needed), write test confirmed.
- **Out of scope (Phase 1)**: `/mnt/archive` mount point deferred
  per Option γ (1 partition / direct mount, no bind-mount). Will
  activate when additional disks arrive.
- **Review**:
  - automated review (Must Have): wipefs without explicit
    "validate the target disk first" was a real safety gap on
    multi-disk setups — fix added a dedicated identification step
    in the procedure (`52e09cb`).
  - automated review (Should Have): inconsistent `Barracuda` /
    `BarraCuda` spelling — normalised to `BarraCuda` with an
    explanatory note (`52e09cb`).
  - automated review (Should Have): `smartctl` commands missing
    `/dev/sdX` target — fixed (`52e09cb`).
  - automated review (Should Have): two FR/EN mixed labels in the
    identity table — translated (`52e09cb`).
- **Pending follow-ups**: reboot test of the new fstab entry,
  long SMART self-test (3-4h, scheduled later), eventual `MOUNT.md`
  (#10) and `SMART.md` (#11) full procedures.
- **Closes**: #78 (and contributes to #66 done criteria #1, #3).
- **Merge**: `41e0302`

## 2026-05-14

### PR #83 merged: modularise Claude rules + version .claude/rules

- **What**: Phase 2 of Claude config modularisation. Move from a
  44-line monolithic `CLAUDE.md` to a short navigation index + 4
  modular rules under `.claude/rules/` (docs / infra / workflow-pr /
  security). `.gitignore` switched to selective pattern: keeps
  `settings.json` + `settings.local.json` gitignored but tracks
  `rules/`, `skills/`, `agents/`, `commands/` subdirectories.
- **Why**: single-file CLAUDE.md mixed multiple concerns (docs,
  infra, workflow, security). Modular rules scale better and let
  Claude Code load the relevant subset for a task. Selective gitignore
  preserves machine-local permissions while sharing the policy.
- **Review**:
  - automated review (Should Have): incorrect claim that markdownlint
    rule `MD042` catches broken local links — MD042 only checks empty
    `[]()` syntax, not target resolution. Reworded in `f8be7bc` to
    state actual MD042 behaviour and point at `markdown-link-check` /
    `lychee` as the right tools.
- **Closes**: #82
- **Merge**: `18ac435`

### PR #86 merged: refactor .claude/ to align with Claude Code conventions

- **What**: Phase 7 conformity refactor per the official
  [Claude Code docs](https://code.claude.com/docs/fr/claude-directory).
  Adopt a **hybrid** split between rules and skills:
  `docs-conventions` becomes a rule with `paths: ['**/*.md']` for
  path-scoped loading; `security-invariants` stays a rule without
  `paths:` (loads at session start); `infra-patterns` and
  `pr-workflow` move to `.claude/skills/<name>/SKILL.md` with proper
  YAML frontmatter (`name`, `description`). `CLAUDE.md` rewritten as
  a short navigation index explaining the rules/skills split.
- **Why**: PR #83 had introduced `.claude/rules/` as 4 plain markdown
  files without frontmatter. After re-reading the official Claude
  Code docs, both rules (path-scoped + always-on) and skills
  (behaviour-scoped + workflow-scoped) are first-class mechanisms —
  the split is by semantic, not by quality. Skills also need
  frontmatter for autodiscovery. Retrofit each artefact to use the
  mechanism that fits best.
- **Review**: automated review COMMENTED with 0 inline comments —
  mechanical refactor, no logic change.
- **Closes**: #85
- **Merge**: `ad24344`

### PR #88 merged: add 4 workflow skills — audit-status, pr-cycle, restore-test-n8n, new-service

- **What**: Phase 3 of Claude config rollout. Four slash-command
  workflow skills under `.claude/skills/` with
  `disable-model-invocation: true` so the model never auto-triggers
  them — most have side-effects (push / merge / deploy / scaffold);
  `audit-status` is read-only but kept explicit so the model
  doesn't auto-run a multi-command snapshot on every ambiguous
  status question:
  - `/audit-status` — read-only project snapshot (branch, working
    tree, last commits, open PRs, hardware blockers, dette).
  - `/pr-cycle <issue>` — full 7-phase PR workflow from issue to
    merge readiness + post-merge PROJECT_LOG mini-PR (with explicit
    termination rule to prevent infinite Phase G recursion).
  - `/restore-test-n8n` — validate n8n backup is restorable on the
    Pi via an isolated test container (port 5679, separate volume,
    prod encryption key reused). Zero risk to prod.
  - `/new-service <name>` — scaffold a new Docker service under
    `services/<name>/` (compose template, FR README, .env.example,
    optional Caddy route).
- **Why**: Phase 3 of the broader Claude Code conformity initiative
  (Phase 2 = PR #83 modular rules; Phase 7 = PR #86 hybrid rules+
  skills layout; Phase 3 = today, runnable workflows). With these
  skills, repeated operations (PR cycle, n8n restore test, new
  service scaffolding, status snapshots) get a canonical
  step-by-step procedure that survives session boundaries instead
  of being re-discovered each time.
- **Review**:
  - automated review (Must Have): pr-cycle Phase C CI monitor only
    waited for completion, not success — a FAILURE/CANCELLED/
    TIMED_OUT check would still exit the loop and let the workflow
    declare merge-ready on a broken build. Added explicit
    conclusion gate after the monitor (`9ddf87f`).
  - automated review (Must Have): pr-cycle Phase G called `/pr-cycle`
    recursively for the PROJECT_LOG mini-PR, which would itself
    trigger another Phase G → infinite recursion. Added a
    termination rule: if branch starts with `docs/project-log-pr`,
    skip Phase G (`9ddf87f`).
  - automated review (Should Have): restore-test-n8n step 1 looked
    for archives under `~/backups/n8n` only, but the script default
    is `/var/backups/n8n`. Now does multi-location detection:
    `BACKUP_DIR` env override → `~/backups/n8n` → `/var/backups/n8n`
    fallback (`9ddf87f`).
  - automated review (Should Have, 6×): 5 occurrences of
    `pr-workflow`/`infra-patterns` referred to as a "rule" but each
    lives under `.claude/skills/`; renamed all to "skill". Pattern
    Y wording in `new-service` Q&A item 2 contradicted the compose
    template (bind mount vs named volume); reworded to scope
    Pattern Y to `archive`/`media`/`backup` services only. Disk
    space prereq in `restore-test-n8n` widened from `~5 MB` to
    `~5-50 MB` per `services/n8n/BACKUP.md`. All in `41959fc`.
  - automated review (Disagree): `Copilot` /
    `copilot-pull-request-reviewer[bot]` references in pr-cycle were
    flagged as AI-attribution violations, but they are literal
    `user.login` values queried via the GitHub API for review
    automation, not authorship attributions. Extended the
    `security-invariants` exception list to include `.claude/skills/`
    (Category B agent instructions, same rationale as the existing
    `.claude/rules/` exception) to make this functional carve-out
    explicit (`41959fc`).
- **Closes**: #87
- **Merge**: `f29bb14`

## 2026-05-20

### PR #94 merged: bind-mount n8n volume to /mnt/appdata/n8n

- **What**: Migrate the n8n data directory from the SD-card Docker
  named volume (`bb-homelab-n8n-data`) to a host bind-mount on the HDD
  at `/mnt/appdata/n8n`, per Pattern Y for `appdata` services. The
  migration had been started on 2026-05-14 and stalled mid-way: the
  n8n container was removed (`docker compose down`) and data copied to
  `/mnt/appdata/n8n` (uid 1000), but the compose was never repointed —
  leaving n8n offline ~6 days with daily backup-cron failures. This PR
  completed it forward: repointed the compose, brought n8n back online
  (healthy, Impropedia workflow present, healthz 200), confirmed
  backups resume. The `bb-homelab-proxy` external network had to be
  created on the Pi — it was absent (Caddy, its usual creator, is not
  yet deployed; the compose declares it `external`).
- **Why**: MVP CORE done-criterion #5 (epic #66). The HDD is the
  durable tier; the SD-card named volume was fragile and invisible in
  `df`. The bind-mount makes the data explicit, on the HDD, and
  trivially backed up.
- **Review**:
  - automated review (Must Have): a default bind-mount auto-creates
    the source on the root filesystem when `/mnt/appdata` is not
    mounted (HDD uses `nofail`), so a failed mount — including on
    reboot auto-restart — would silently start n8n on an empty SQLite
    DB. Switched to long-form bind with `create_host_path: false` so
    the container fails to start instead; verified on the Pi
    (`ba55070`).
  - automated review (Should Have): compose comment hardcoded block
    device `/dev/sda1`, but fstab mounts by UUID and the node can
    change across boots. Replaced with HDD + UUID-mount reference
    (`2887f55`).
  - automated review (Should Have): documented the fresh-host
    prerequisite (`mkdir -p` + `chown 1000:1000`) in README, pointing
    to BACKUP.md (`2887f55`).
- **Pending**: orphan SD volume `bb-homelab-n8n-data` left intact for
  rollback; delete after a 7-day grace period (~2026-05-27) pending
  continued green operation.
- **Closes**: #93
- **Merge**: `abdee00`

### PR #97 merged: deploy Caddy on the Pi + bind-mount data to HDD

- **What**: Deploy the Caddy reverse proxy on the Pi (configured in #14
  / PR #72 but never run) and move its data to the HDD. Caddy now
  terminates HTTPS for `n8n.bb-homelab.local` via its internal CA and
  routes to the n8n container over the shared `bb-homelab-proxy`
  network. Verified live: container up binding 80/443, internal CA root
  generated under `/mnt/appdata/caddy/data`,
  `https://n8n.bb-homelab.local/healthz` → HTTP 200 through Caddy, and
  HTTP 200 with no `-k` from the laptop after installing the CA
  system-wide + the `/etc/hosts` entry. Completes MVP CORE
  done-criterion #7 (epic #66).
- **Why**: single HTTPS entry point for tailnet traffic to every
  backend service; prerequisite for the monitoring stack and
  brasse-bouillon / Postgres. Caddy data (internal CA root) on the HDD
  for the same durability reason as n8n (#93).
- **Review**:
  - automated review (Should Have): named→bind switch has no migration
    path, so a host that already ran Caddy would orphan its data and
    regenerate a CA. Verified moot here (this Pi never ran the
    named-volume layout); added a README migration note for the
    already-deployed case, e.g. future VPS migration #30 (`a290d21`).
  - automated review (Should Have, 2×): the `create_host_path: false`
    fail-fast claim was overstated (only fails when the source is
    absent, not when a dir was created on the rootfs while unmounted)
    and the bootstrap `mkdir` lacked a mount check. Reworded the claim
    and added a `mountpoint -q /mnt/appdata` guard before `mkdir`
    (`7f9f8bb`). Code-enforced start-time guard deferred — services
    start via `docker compose up`, same decision as #93.
- **Closes**: #96
- **Merge**: `5009e48`

## 2026-05-21

### PR #99 merged: document the /mnt layout convention (Pattern Y)

- **What**: Add `storage/LAYOUT.md` formalising the `/mnt` mount-point
  convention — the four roles (`appdata` / `archive` / `media` /
  `backup`), Pattern Y (one role per disk, no RAID/LVM), the current
  integration state (only `/mnt/appdata` mounted; archive deferred;
  media/backup blocked on #47), the "don't write to an unmounted
  `/mnt/<role>`" invariant, and the fstab UUID + nofail convention.
  Referenced from `storage/README.md` and `ARCHITECTURE.md` Layer 1.
- **Why**: a stable, predictable `/mnt` layout every service, backup
  script, and compose file can reference — avoids dead symlinks, broken
  binds, ad-hoc paths. Written while Pattern Y is fresh from the n8n
  (#93) and Caddy (#96) migrations.
- **Review**:
  - automated review (Should Have): the `/new-service` skill still told
    `appdata` services to use a named Docker volume, contradicting the
    bind-mount convention established by n8n/Caddy and documented in
    LAYOUT.md. Updated the skill so every role bind-mounts under
    `/mnt/<role>/<name>/data` with `create_host_path: false` (`27b8374`).
    Caveat (flagged in review on the log mini-PR): that `data` sub-path
    itself diverged from LAYOUT.md's `/mnt/<role>/<service>/` and from
    n8n's actual layout (no `data` subdir — Caddy uses `data`/`config`).
    The sub-path convention (service dir, mounted directly or via
    subdirs) is unified in a follow-up.
- **Refs**: #49 (docs criteria done; physical mounts blocked by #47)
- **Merge**: `22c4387`

### PR #101 merged: unify new-service sub-path convention

- **What**: Follow-up to the review on #100. The skill alignment in #99
  (`27b8374`) had hardcoded a `/data` subdir, diverging from
  `storage/LAYOUT.md` and from n8n (which mounts the service dir
  directly; only Caddy uses `data`/`config` subdirs). Unify on
  `/mnt/<role>/<service>/` as the per-service directory — mounted
  directly for single-volume services, via subdirs for multi-volume —
  across the `/new-service` skill and LAYOUT.md.
- **Why**: keep the skill, the doc, and the two deployed services (n8n,
  Caddy) describing one convention, so the next service scaffolds right.
- **Review**:
  - automated review (Should Have): the prose shorthand
    `/mnt/appdata/caddy/data + /config` conflated host and container
    paths; spelled out both host subdirs and their container targets
    (`966f70e`).
  - automated review (Should Have, 6×): harmonised the `<service>`
    placeholder to `<name>`; softened the overstated
    `create_host_path: false` "fail-fast" claim (it fails only when the
    source is absent — the real invariant is `mountpoint -q /mnt/<role>`)
    in both the Q&A
    and the compose-template comment; added a Bootstrap note to create
    multi-volume subdirs (`5271c78`, `78e479e`).
- **Refs**: #49
- **Merge**: `c5ac2f1`

## 2026-05-23

### PR #104 merged: UML deliverables for the Jellyfin media center

- **What**: Added the UML deliverables for the media-center feature
  under `docs/architecture/diagrams/jellyfin/` — use-case (viewer vs
  admin goals grouped by domain), sequence (watch-from-projector,
  making the Direct-Play-vs-transcode branch explicit), component
  (three access paths: LAN `:8096` / tailnet / Caddy; Pattern Y
  storage; the no-off-site-egress property).
- **Why**: model-first per the UML-first rule — the diagrams are the
  contract the deployment must satisfy. Modelled here in parallel with
  the build; going forward conception precedes code.
- **Notes**: `class`/`state`/`data-flow` intentionally omitted (no new
  domain types, no critical state machine, no outbound PII). Branched
  cleanly from `main` in a git worktree to avoid contaminating a
  parallel chantier's uncommitted work in the shared tree.
- **Refs**: #12
- **Merge**: `e89d0fa`

### PR #103 merged: deploy Jellyfin media server

- **What**: Scaffolded the Jellyfin service (`services/jellyfin/`) —
  pinned image `10.11.9` (multi-arch → arm64 on the Pi),
  `config`/`cache`/`media` bind-mounts on the `appdata` role
  (Pattern Y), port `8096` published for direct tailnet/LAN access,
  shared `bb-homelab-proxy` network, `/health` healthcheck. Added
  ADR 0003 (Jellyfin over Plex/Emby via a weighted decision matrix +
  Direct-Play-first strategy for the Pi 5), the Caddy route
  `jellyfin.bb-homelab.local`, and the service-index status.
- **Why**: the media center is the P2 service after n8n (issue #12);
  Jellyfin chosen for its all-open-source, no-account, no-cloud fit with
  the tailnet-only homelab (decision #28).
- **Decision**: the media library lives temporarily on the `appdata`
  disk (read-only) because the media disk (Disque B, `/mnt/media`) is
  not mounted yet (#47); migration path documented in ADR 0003.
- **Review**: no automated review posted — the configured reviewer
  could not be added via API (422, not a collaborator); waived per
  CONTRIBUTING's non-blocking-review rule for a solo developer. CI was
  green (5/5 required + Sonar) and `mergeStateStatus` CLEAN; #103 was
  re-synced with `main` (strict mode) after #104 merged, then squash-
  merged.
- **Closes**: #12
- **Merge**: `1bc321e`

## 2026-05-24

### PR #106 merged: deploy Uptime Kuma + monitoring architecture (Stack B, part 1)

- **What**: Deployed Uptime Kuma (`services/uptime-kuma/` — pinned
  `2.3.2`, HDD bind-mount Pattern Y, healthcheck), the Caddy route
  `status.bb-homelab.local`, and captured the monitoring architecture in
  **ADR 0004** (layered: active Uptime Kuma for service-down + external
  Healthchecks.io dead-man's-switch for Pi-dead / WAN-down + planned
  Pi 3 cross-watch; single fault-only Telegram channel) with UML
  component + data-flow diagrams. A dedicated Telegram bot was wired into
  Kuma (n8n + Caddy monitors); a real DOWN→alert was validated
  end-to-end.
- **Why**: a multi-service homelab needs proactive alerting; ADR 0004
  maps each need (Pi-dead / service-down / WAN-down) to the monitoring
  paradigm that can actually satisfy it (issue #44).
- **Scope**: Beszel (originally bundled in #44) was **dropped** per
  ADR 0004 in favour of an external Healthchecks.io dead-man's-switch
  (Phase 2). This PR delivers the Uptime Kuma half.
- **Review**: automated review posted 3 comments. Two addressed
  (`1505c1b`): a stale "ADR 0003 reserved/not-yet-written" note (0003
  exists post-rebase) and the data-flow edge direction (Uptime Kuma
  probes actively, so `Kuma → services`). One **Disagree**: the French
  `services/uptime-kuma/README.md` is intentional per docs-conventions
  §Category A (which overrides AGENTS.md's general English rule); a real
  AGENTS.md-vs-docs-conventions inconsistency was flagged for a separate
  cleanup.
- **Incident**: Uptime Kuma was first deployed from the unmerged
  `feat/44`; the Pi's checkout of `main` (for the Jellyfin deploy)
  reverted the Caddyfile and dropped the `status` route (TLS error on
  `status.bb-homelab.local`). Restored via a temporary local Caddyfile
  edit, then made permanent by this merge + `git pull` on the Pi. Lesson:
  do not leave a deployed service relying on an unmerged branch.
- **Refs**: #44
- **Merge**: `d90a8d6`

## 2026-05-25

### PR #108 merged: detail the Jellyfin add-content procedure

- **What**: Expanded `services/jellyfin/README.md` with a full "Ajouter
  du contenu" procedure — films/series tree, one-time split of the two
  libraries (Movies → `/media/films`, Séries → `/media/series`, so the
  scanner does not mix them), naming rules (`Titre (Année)`, `SxxEyy`,
  sidecar subtitles), server-side deposit (SFTP via the file manager or
  `scp`; the web UI does not upload), then scan + Identify for mismatches.
- **Why**: clarify the mental model — Jellyfin reads files already in the
  media folder and auto-fetches metadata from a correctly-named file —
  so content can be added autonomously without guesswork.
- **Review**: automated review posted 3 comments, all addressed
  (`9dc6e84`) + replied inline. `automated review (Should Have)`: the
  hardcoded LAN IP was replaced with `http://bb-homelab:8096` (consistent
  with the bootstrap section, no DHCP fragility). `automated review
  (Should Have)`: a permissions inconsistency — the bootstrap creates
  `media/` via `sudo mkdir` (root-owned), so SFTP/scp as `benoit` would
  fail; added an explicit `chown` step and pointed the upload note to it.
  `automated review (Should Have)`: the default series metadata provider
  is TheMovieDb (not TheTVDB, which is optional) — reworded accordingly.
- **Refs**: #12
- **Merge**: `47a34e3`

### Jellyfin went live on the Pi

- **What**: Deployed Jellyfin on the Pi from the #103 recipe — container
  `healthy`, port `8096` reachable on the LAN (`192.168.1.216`, DHCP) and
  the tailnet; first-run wizard completed (admin account, one initial
  Movies library on `/media`); a Creative Commons test file was indexed
  with auto-fetched metadata, validating the end-to-end pipeline.
- **Libraries**: at go-live a single Movies library pointed at `/media`
  (the file sat in `/media/films`, found by the recursive scan). The
  two-library split (Movies → `/media/films`, Séries → `/media/series`)
  is the documented #108 setup, to apply when series are added.
- **Operational note**: `/mnt/appdata/jellyfin/media` was `chown`-ed to
  `benoit` so files can be dropped over SFTP/scp without `sudo` (the #103
  bootstrap created it root-owned). This step is now reflected in the
  README procedure (#108).
- **Pending**: TV client login on the projector via Quick Connect (the
  IR remote makes password entry impractical) — deferred.
- **Refs**: #12

## 2026-06-04

### PR #111 merged: scaffold the Vaultwarden service (password vault)

- **What**: Scaffolded `services/vaultwarden/` (Bitwarden-compatible,
  self-hosted password vault) on the existing homelab layers — pinned
  image `vaultwarden/server:1.36.0`, no host port (Caddy reaches it as
  `vaultwarden:80` on `bb-homelab-proxy`), bind-mount
  `/mnt/appdata/vaultwarden` → `/data` with `create_host_path: false`,
  Argon2 `ADMIN_TOKEN` with fail-fast, `/healthcheck.sh` healthcheck,
  consistent-snapshot `backup.sh`, a tailnet-only Caddy route
  (`vaultwarden.bb-homelab.local`, `tls internal`), `README` + `BACKUP`,
  and ADR 0005.
- **Why**: a private, self-hosted password vault reachable from the
  Bitwarden apps, with nothing in a third-party cloud.
- **Decision (ADR 0005)**: Vaultwarden over HashiCorp Vault (the right
  tool for human password management, light on the Pi, consistent with
  the `bw`-based secret conventions); tailnet-only (decision #28);
  internal CA (ADR 0002); **install now but NOT a Tier-0 dependency**
  until a unified off-site backup, a restore drill, the Uptime Kuma probe
  and the dead-man's-switch are green (#19) — a break-glass copy stays
  off-Pi until then.
- **Review**: automated review posted 9 comments across two rounds, all
  addressed (`b118c0c`, `836f60e`, `2bd60da`) + replied inline.
  `automated review (Must Have)`: `SIGNUPS_DOMAINS_WHITELIST` overrides
  `SIGNUPS_ALLOWED=false`, so the bootstrap "close" step now requires the
  whitelist to stay empty. `automated review (Should Have)`: the backup DB
  snapshot is taken before the attachment/send blobs are copied (no
  DB-vs-blob race). `automated review (Should Have)`: `KEEP=0` now disables
  rotation instead of wiping every archive, including the one just written.
  `automated review (Should Have)`: the README status was reworded as
  scaffold, not "installed and usable". `automated review (Should Have)`:
  the admin-hash command was pinned to `vaultwarden/server:1.36.0`.
  `automated review (Should Have)`: `BACKUP.md` documents the
  sqlite3-absent pause fallback.
- **Language (to correct)**: per `.claude/rules/docs-conventions.md`
  (which takes precedence over AGENTS.md), Category-A human-facing docs —
  `services/*/README.md` and ADRs — are **French**. During review the
  service docs were switched to English on an AGENTS.md §4 reading that
  misses this authoritative rule; the `README` and ADR 0005 language is to
  be corrected to French in a follow-up. `PROJECT_LOG.md` itself is
  Category C (English), so this entry stays English.
- **Scope**: repo scaffold only — the live deploy on the Pi follows; #25
  stays open until go-live.
- **Refs**: #25
- **Merge**: `ae463ab`

### PR #113 merged: correct README + ADR 0005 to French

- **What**: Switched `services/vaultwarden/README.md` and ADR 0005 from
  English to French, per `.claude/rules/docs-conventions.md` (Category-A
  human-facing docs are French; that rule takes precedence over
  AGENTS.md). Closes the "Language (to correct)" follow-up flagged in the
  PR #111 entry above.
- **Refs**: #25
- **Merge**: `ab56d7a`

### Vaultwarden went live on the Pi

- **What**: Deployed Vaultwarden on the Pi from the merged scaffold — the
  container is `healthy` and reachable only through Caddy over HTTPS
  (`vaultwarden.bb-homelab.local`, `/alive` → 200, no host port). The
  single account was created through a one-time signup window (set
  `SIGNUPS_ALLOWED=true`, registered, then back to `false`; the domain
  whitelist was kept empty so it cannot override the close). The Argon2
  admin token and the account master password live only in an external
  password manager (break-glass) — never on the Pi.
- **Backup**: first consistent snapshot taken via the pause + `docker cp`
  fallback (sqlite3 is absent from the stock image; the container resumed
  cleanly), archive `chmod 600` containing `db.sqlite3` + `rsa_key.pem`.
  A daily 03:05 user cron now runs `backup.sh` (`KEEP=7`) to
  `~/vaultwarden-backups`. `PRAGMA integrity_check` is deferred to the
  restore drill (no sqlite3 on the host) — a Tier-0 gate item anyway.
- **Incident fixed in passing**: Caddy had been left attached to no
  Docker network after the earlier outage restoration — the container
  was running but orphaned from `bb-homelab-proxy`, so nothing listened
  on host `:80`/`:443` and *every* service was unreachable from clients,
  not just Vaultwarden. Root cause: the restoration `docker restart`-ed
  Caddy instead of recreating it, and `restart` does not re-attach a lost
  network. Fixed with `docker compose up -d --force-recreate`; Uptime
  Kuma sent the `Caddy Up` recovery. n8n and Jellyfin ingress recovered
  with it.
- **Observation**: Caddy serves the web-vault assets uncompressed; over
  the Pi's flaky DERP-relayed 5G uplink (~24 KB/s) the multi-MB web vault
  times out. The lightweight Bitwarden clients (extension/app) are the
  intended daily path; enabling `encode zstd gzip` on Caddy is a cheap
  follow-up that also helps n8n and Jellyfin.
- **Pending**: browser-extension and mobile pairing (deferred — needs the
  internal CA on the client and a usable link); the Uptime Kuma probe on
  `/alive`; off-site backup + restore drill (#19). #25 stays open until
  client pairing is done.
- **Status**: live and usable on the tailnet, but **not Tier-0** (ADR
  0005 gate) — the existing password manager remains the source of truth.
- **Refs**: #25, ADR 0005, #19

## 2026-06-05

### PR #115 merged: Vaultwarden client onboarding guide (CLIENTS.md)

- **What**: Added `services/vaultwarden/CLIENTS.md` — how to pair the
  Bitwarden clients with the self-hosted instance: the master-vs-admin
  password distinction, why the lightweight clients beat the Web Vault on
  the relayed uplink, internal-CA trust + self-hosted server setup, the
  Firefox extension flow (log in, never "Create account" cloud),
  desktop/CLI, deferred mobile (split-DNS), and troubleshooting.
- **Language**: English, consistent with its sibling `BACKUP.md`. Per
  `.claude/rules/docs-conventions.md`, Category-A French covers
  `services/*/README.md` and ADRs — not the other operational service
  docs, which stay English.
- **Review**: automated review posted 7 comments across two rounds, all
  addressed (`a0d185d`) and replied inline; the re-review returned no
  further comments. `automated review (Should Have)`: the master-password
  wording was corrected — the raw password never leaves the device, but a
  derived authentication hash does. `automated review (Should Have)`: the
  mobile rationale was corrected — Caddy does publish `:443`, so the
  blocker is hostname resolution + TLS match, not missing host ports.
  `automated review (Should Have)`: the CA filename (`bb-homelab-root.crt`)
  and the SSH host alias (`benoit@bb-homelab`) were aligned with
  `services/caddy/README.md`.
- **Refs**: #25 — the browser-extension acceptance criterion is now met in
  practice; mobile pairing remains, so #25 stays open.
- **Merge**: `169512c`

### Vaultwarden clients paired, monitored, and backup-verified

- **What**: Onboarded the Firefox extension end to end — imported the
  Caddy internal CA into Firefox's own store, pointed the extension at the
  self-hosted server (`https://vaultwarden.bb-homelab.local`), and logged
  in with the master password (not a cloud account). The browser-extension
  acceptance criterion of #25 is now met in practice.
- **Monitoring**: registered the Uptime Kuma probe on
  `http://vaultwarden:80/alive` (plain HTTP over `bb-homelab-proxy`,
  accepted status 200-299, 60 s interval, `BB Infra Alerts` Telegram
  notification attached). Verified `Up`, `200 - OK`, ~3 ms response. This
  closes Tier-0 gate criterion 3.
- **Backup verification**: ran the non-destructive *"verifying an archive
  is restorable"* check from `BACKUP.md` — extracted the latest archive to
  `/tmp`, `PRAGMA integrity_check` → `ok`, expected rows present (1 user,
  1 device, `rsa_key.pem`), then cleaned up (`sqlite3` is absent from the
  host, so the check ran via `python3`). A manual `backup.sh` then captured
  the first vault item and re-verified (`ciphers: 1`, integrity `ok`).
  This is **not** the full Tier-0 restore drill: `BACKUP.md` defines that
  as `extract → integrity_check → bring up a throwaway instance → log in`,
  and the throwaway-instance + login step has not been run — so criterion 2
  stays open.
- **Tier-0 gate**: 1/4 — only criterion 3 (Uptime Kuma probe) is green.
  Criterion 2 (restore drill) is partially advanced (archive integrity
  verified; the throwaway-instance + login step remains). Remaining:
  criterion 1 (unified off-site backup, #19), criterion 2's full drill,
  and criterion 4 (Healthchecks.io dead-man's-switch — confirmed not yet
  wired, no `hc-ping` in the backup path).
- **Status**: live, monitored, and usable on the tailnet via the Firefox
  extension — still **not Tier-0** (ADR 0005 gate). The existing password
  manager stays the source of truth.
- **Refs**: #25, ADR 0005, ADR 0004, #19

## 2026-06-16

### PR #118 merged: Docker healthcheck for Caddy

- **What**: Added a healthcheck to the Caddy service
  (`services/caddy/docker-compose.yml`) — probes a new plain-HTTP
  `/healthz` route (a `localhost`-only site in the Caddyfile) every 30 s
  (timeout 5 s, 5 retries, `start_period` 10 s). Caddy was the last
  homelab service without a liveness probe, despite being the frontal
  reverse proxy (80/443) for every tailnet-facing service.
- **Why**: a dead/wedged proxy now surfaces in `docker ps` and to Uptime
  Kuma. Chose a dedicated `/healthz` route over the admin API —
  deterministic, tests the port-80 data plane, independent of the admin
  endpoint. No `depends_on` to the backends (separate compose projects on
  the external `bb-homelab-proxy` network; `depends_on` does not cross
  projects).
- **Also**: corrected `services/caddy/README.md` Security notes, which
  wrongly claimed *"Admin API disabled (`admin off`)"* — the admin API
  listens on `localhost:2019` (required by `caddy reload`).
- **Verification**: `caddy validate` plus a throwaway-container run proved
  `/healthz` returns 200, the probe command exits 0 (`wget` is the BusyBox
  applet shipped in the Alpine image), and the existing
  `*.bb-homelab.local` HTTP→HTTPS redirects still work. Pi verification
  (`docker compose up -d` → `healthy`) pending a maintenance window.
- **Review**: `automated review (Disagree)`: a reviewer flagged `wget` as
  missing from `caddy:2.8.4`; refuted inline with proof it is the BusyBox
  `wget` applet (`/usr/bin/wget` → `/bin/busybox`), same probe family as
  n8n's healthcheck.
- **Scope**: Caddy only; `start_period` for n8n + uptime-kuma deferred to
  a follow-up.
- **Refs**: #117
- **Merge**: `b8ecd54` (squash).

### Repository flipped to public visibility

- **What**: Changed `bb-homelab` from private to public
  (`gh repo edit --visibility public`). Trigger was a GitHub Actions
  billing hold (failed payment / spending limit) that blocked CI on PR
  #118; public repos get unlimited free Actions.
- **Public Release Checklist**: ran the full gate before flipping —
  `gitleaks detect` on full history (73 commits) returned **0 leaks**; no
  secrets / certs / keys / tokens / bot-tokens in any tracked file; only
  `.env.example` files ever tracked (no real `.env` in history); gitleaks
  CI present. All checklist items satisfied.
- **Residual disclosure (accepted)**: non-routable IPs remain in tracked
  files and history — the tailnet IP (CGNAT `100.64.0.0/10`, reachable
  only from the tailnet) and LAN IPs (`192.168.1.x`, RFC1918). A
  forward-only scrub was rejected as cosmetic (history retains them) and a
  history rewrite as disproportionate for non-routable addresses.
- **Free alternatives considered**: resolving the billing hold (private
  repos include 2 000 free Actions min/month) and a self-hosted runner —
  both keep the repo private; the maintainer chose public.
- **Follow-up**: invariant docs synced to public visibility (PR #119);
  reverting to private remains possible (`gh repo edit --visibility
  private`) but does not un-expose already-public history.
- **Refs**: #118, #119

## 2026-06-17

### PR #126 merged: Homepage Level 1 link-launcher dashboard + ADR 0006

- **What**: Added `services/homepage/` — Homepage (gethomepage, pinned
  `v1.13.2`, multi-arch arm64) as the homelab's single entry point.
  Level 1 = a link launcher with tiles for n8n, Jellyfin, Vaultwarden
  and Uptime Kuma (French descriptions, dashboard-icons) plus a French
  date/time header. Config-as-code lives in-repo at
  `services/homepage/config/` via a relative bind (`./config`), **not**
  `/mnt/appdata`: Homepage has no runtime state at L1/L2, so its config
  is code. `LOG_TARGETS=stdout` and all 9 config files are committed so
  Homepage writes nothing into the git-tracked dir at startup (it only
  creates missing files, never overwrites). Caddy route
  `home.bb-homelab.local` → `homepage:3000` (`tls internal`,
  tailnet-only).
- **Why**: 5 services existed with no landing page; an aggregator pays
  off once several services exist (#125). Homepage was the only tool
  combining config-as-code in git AND a native Uptime Kuma widget (the
  monitoring source of truth, ADR 0004).
- **Decision (ADR 0006)**: Homepage over Glance / Dashy / Homarr on a
  weighted matrix (Homepage 90/100 vs Glance 86, Dashy 81, Homarr 74).
  Config is code — a deliberate, documented Pattern-Y departure (no
  `/mnt/appdata`, boots even HDD-unmounted). Roadmap: L1 now, L2 Uptime
  Kuma status widget next PR, L3 live Docker stats deferred to a future
  Docker-socket-exposure ADR.
- **Review**: automated review posted several comments; all addressed
  and replied inline.
  - `automated review (Should Have)`: the ADR index title was switched
    to English to match every existing entry (incl. the French ADR
    0005, whose index title is English); the ADR body stays French.
  - `automated review (Should Have)`: the README now notes the tiles
    also link to `n8n` / `jellyfin` / `vaultwarden` / `status`
    hostnames, which must already resolve in the client `/etc/hosts`.
  - `automated review (Disagree)`: the ADR body stays **French** —
    `.claude/rules/docs-conventions.md` classifies ADRs as Category A
    (French), which took precedence over AGENTS.md when ADR 0005 was
    switched EN→FR in PR #113. ADRs 0001–0004 are legacy pre-convention
    English.
- **Verification (pre-merge)**: `docker compose config`, `caddy
  validate`, `yamllint`, `markdownlint`, `gitleaks` all clean; a
  throwaway container rendered the L1 dashboard correctly (French
  datetime, tiles + icons).
- **Closes**: #125
- **Merge**: `3e58f0c` (squash)

### Homepage deployed on the Pi (Level 1 live)

- **What**: Pulled `main` on the Pi, `docker compose up -d` in
  `services/homepage/` (image pulled; `bb-homelab-homepage` healthy on
  `bb-homelab-proxy`, no host port — Caddy fronts it), then recreated
  Caddy to load the new route. `home.bb-homelab.local` returns HTTP 200
  and the four existing routes are unaffected (n8n 200, status 302,
  jellyfin 302, vaultwarden 200). `git status` on the Pi stayed clean —
  config-as-code (Approach A) confirmed in production, no skeleton/log
  drift.
- **Caddyfile bind-mount gotcha (root cause logged)**: the new route did
  **not** activate on `caddy reload`. Caddy bind-mounts the Caddyfile as
  a **single file**, which binds the inode; `git pull` replaced the file
  (new inode), so the container kept serving the old inode and `reload`
  reported `config is unchanged` (host inode vs in-container inode
  differed). Fixed with `docker compose up -d --force-recreate` of Caddy
  (~3-5 s proxy blip; the backend services themselves were untouched). A
  durable fix — mount a directory so `reload` survives a `git pull` — is
  tracked in **#127**.
- **Client access**: add `100.121.134.61  home.bb-homelab.local` to each
  client `/etc/hosts` (same pattern as the other services); the internal
  CA is already trusted, so `https://home.bb-homelab.local` opens without
  a warning.
- **Refs**: #125, #127, ADR 0006, ADR 0002

## 2026-10-22

### Backlog review and alignment on the global rules

- **What**: reviewed the open issues against the repo and the log.
  #44 closed (Uptime Kuma delivered, Beszel dropped per ADR 0004);
  checkboxes and status comments updated on #66, #67 and #25 (all stay
  open: disks B and C wait on #47, mobile pairing and the Tier-0 gate
  remain). Then aligned the repo rules and skills on the current
  cross-agent rules (#129).
- **Changes (#129)**: one stated order of precedence; pre-push gate and
  five-step pre-merge gate, the verbatim merge-approval question, MCDA
  before every choice, one chat per project and one task per chat, and
  the memory compression pass added to the `pr-workflow` skill and to
  `AGENTS.md`; QA evidence convention in `docs/architecture/qa/`; table
  of applicable global skills in `CLAUDE.md`.
- **Decision (AI attribution)**: policy moved from strict to allowed but
  sober, on a weighted matrix (aligned-but-sober 405/500, strict 330,
  allow-everywhere 350). A commit trailer and a PR footer are permitted;
  docs and this log carry no AI tool names. Fallback: the strict policy.
- **Deviations kept on purpose**: documentation split FR/EN by category;
  the repo stays public; tests and doc coverage replaced by linters,
  config validation and a README per service (no application code).
- **Review**: local review before push (`docs/architecture/review-local.md`):
  4 Must and 6 Should applied, 5 Nice left to the owner.
  PR review round 1 (`automated review (Should Have)` x4, all verified
  and validated one by one): the `.env*` secret gate now excludes the
  `.env.example` templates; an evidence-only final commit no longer
  re-runs the gate; review artefacts are Category C (English);
  reviewer tool names removed from the review report.
- **Decision (code quality)**: SonarCloud retired; the repo now uses the
  shared local SonarQube instance (project `bb-homelab`, global analysis
  token, first scan passed the quality gate). The CI token had started
  returning 403. The cloud workflow is removed and the quality gate is a
  local pre-merge step, as on brasse-bouillon (PR #1216). #65 is obsolete;
  the `SONAR_TOKEN` Actions secret is deleted after merge and the old
  cloud token revoked by the owner.
- **Follow-ups**: #130 (Dependabot for compose images), #131 (non-root
  and privileges audit), #90 (image scan), #127 (Caddyfile mount).
- **Refs**: #129, #44, #66, #67, #25

## 2026-10-23

### Homelab audit and recovery (outage since 2026-08-24)

- **What**: every service had been down since 2026-08-24: the appdata
  disk (`/mnt/appdata`, sda1) dropped off the USB bus, the containers
  bound to it stopped, and the nightly backups failed every night for
  two months without anyone knowing. SMART healthy, archive of the disk
  taken before touching it, then the 10 containers brought back one by
  one (Vaultwarden, Caddy, certificates, n8n, Uptime Kuma, Jellyfin…).
  Tailscale re-authenticated on the Pi and on the dev PC.
- **Lesson**: a backup that fails silently is not a backup. Led to #133
  below.
- **Refs**: #133, #47 (USB enclosures), ADR 0004

### PR #135 merged: alert on failed nightly backup and pull archives off the Pi

- **What**: `backup.sh` (n8n, Vaultwarden) sends a success-only heartbeat
  to an Uptime Kuma Push monitor; 26 h of silence turns the monitor DOWN
  and alerts on Telegram. The dev PC pulls the archives nightly through
  `storage/scripts/pull-backups.sh` and a user systemd timer
  (04:00–04:10, catch-up after boot, three bounded attempts, desktop
  notification on failure). Docs: `storage/OFFPI-COPY.md`, a failure
  alert section in both `BACKUP.md`, UML sequence + state diagrams,
  QA evidence under `docs/architecture/qa/2026-10-23-backup-alert/`.
- **Decisions**: the PC pulls (the Pi holds no credential for the PC);
  heartbeat on success only; the push URL stays in
  `~/.config/bb-homelab/` on the Pi, handed to curl on stdin; archives
  already copied are never overwritten; no PC-side retention.
- **Review**: local review round 1 (1 Must + 8 Should applied, 6 Nice
  filed as #134). `automated review (Should Have)` x3, each verified and
  fixed: bounded restarts with a single `OnFailure` notification
  (`RestartMode=direct`), restore sections aligned on the real backup
  directories, 26 h heartbeat window for the autumn DST night. Only one
  automated reviewer is active since #132 (the second was removed by the
  owner, the third no longer posts); owner decision: proceed with it.
- **Gate**: linters, gitleaks on full history, local SonarQube passed,
  full QA on the Pi (both cron lines run as cron would, archives
  written, heartbeats received, pull from the PC rc 0).
- **Deployed**: Pi crontab updated, both Push monitors live (93600 s),
  Pi clone on `main`, PC timer enabled.
- **Closes**: #133 · **Merge**: `b4cdcc5`
- **Follow-ups**: #134 (Nice to Have), #19 (encrypted off-site copy),
  full security audit and updates (next brick).

### PR #137 merged: 2026-10-23 security audit and update roadmap (#46, step 1)

- **What**: `docs/security/AUDIT.md` (French, linked from the README):
  controls in place, version inventory of the 10 containers and the
  host (127 apt upgrades pending, kernel 6.12 → 6.18 waiting for a
  reboot, SD card at 94 %), container posture, 14 risks scored
  V × I with P1–P4, a 7-step roadmap for the rest of #46 and the
  deferrals filed as issues. Owner-run sudo readings integrated (UFW,
  `sshd -T`, sockets, swaps, `du`).
- **Key findings**: P1 = apt backlog (R1), cloudflared two years behind
  and unsupervised (R2), n8n on `latest`, 28 minors behind and
  Internet-exposed through the tunnel (R6), SD at 94 % (R3). Docker
  published ports bypass UFW (R10): Internet exposure stays unverified
  until an owner-run WAN probe from 4G, IPv4 and IPv6, TCP plus
  UDP/443, scheduled as the first action of step 2.
- **Roadmap**: 2 WAN probe + SD cleanup (exit: SD under 80 %) · 3
  cloudflared + n8n + Caddy with cold archives of n8n and the Caddy PKI,
  restore-based rollbacks and an end-to-end Uptime Kuma monitor on the
  tunnel URL · 4 Vaultwarden · 5 Uptime Kuma + Homepage (cold Kuma
  backup first) · 6 `apt full-upgrade` by the owner, no reboot until
  physically at the Pi · 7 closures and journal.
- **Backlog triage**: new issues #138 (Caddy PKI, Kuma, Jellyfin
  backups), #139 (Docker ports vs UFW), #140 (unattended-upgrades
  scope), #141 (host hardening), #142 (Jellyfin 12 migration), #143
  (named tunnel); #46 and #29 raised to P2; #131, #90, #130 to P3; #26
  reworded (P4). Board #48 reconciled: every open issue carries a status.
- **Review**: local review round 1 (3 Must, 6 Should, 3 Nice, all
  fixed before push). `automated review` over 12 rounds, 17 threads,
  every claim verified against the repo and upstream sources before
  being fixed, each resolution chosen by the owner on a weighted
  matrix: WAN test scope (IPv6, QUIC), R10 and R2 kept conditional
  until the probe, n8n reclassified Internet-exposed (P1) and moved to
  step 3, tunnel URL rotation handled in step 3, cloudflared image is
  distroless so the Compose healthcheck became a Kuma monitor,
  rollbacks for n8n, Vaultwarden, Kuma and Caddy that restore the
  pre-upgrade archive with the old tag pinned before anything starts
  (n8n: old tag first, since its `BACKUP.md` restore ends with
  `up -d`),
  SD threshold moved before any image pull, gate record listing every
  pushed head.
- **Gate**: linters, gitleaks `origin/main..HEAD`, local SonarQube
  passed and CI 7/7 green on every pushed head including the final
  one; docs-only diff, no runtime touched.
- **Process**: owner restatement during this PR, every proposal,
  including the resolution of a single review comment, is weighted
  with the MCDA matrix (all chats, all agents); written into the shared
  agent rules.
- **Pending**: `.claude/rules/docs-conventions.md` should list
  `docs/security/**` under Category A (one-line edit, blocked by a hook
  in the worktree session).
- **Refs**: #46 (stays open: steps 2–7) · **Merge**: `04183d1`

## 2026-10-24

### PR #147 merged: step 2 results, SD cleanup and WAN probe (#46, step 2)

- **SD cleanup** (2026-10-23, owner-approved): 4 unused images,
  `~/.platformio` (6 GB, unused since June), the orphan `/var/swap` and
  `apt clean`. SD 92 % → 64 %, step 2 exit condition (< 80 %) met; the
  10 containers untouched. R3 rescored mitigated (2 × 3 = 6, P3), SSD
  decision still in #29.
- **WAN probe**: no tested TCP port reachable from the Internet
  besides the n8n tunnel; IPv6 UDP/443 (Caddy QUIC) left unresolved,
  tracked on #139. IPv4: the six ports time out from external check-host.net
  nodes. IPv6: external IPscan scan of the Pi's global address, 105/105
  ports stealth, including the six target TCP ports (22, 1883, 8096
  and 8123 added as custom ports, 80 and 443 in the default list). Box
  read by the owner: 5G router with an IPv6-only WAN (carrier-translated
  IPv4, so no inbound IPv4 at all), no port forwarding, DMZ or UPnP.
  R10 Internet exposure ruled out in TCP and its deferral to #139
  confirmed; UDP/443 over IPv6 only inferred, never probed directly.
- **Lesson**: a first probe from the owner's laptop was invalid, its
  endpoint security agent completes every outbound TCP connection (any
  port, any host, any network). Port scans must run from external
  services, never from that laptop.
- **Side findings**: zigbee2mqtt restart loop (network Zigbee
  coordinator unreachable, pre-existing, #26). The box UI redirects to
  a vendor hostname with no DNS record; a temporary hosts-file entry
  reaches it.
- **Review**: `automated review` round 1, 2 threads: IPv6 coverage
  (TCP already probed, UDP/443 reworded as inferred and tracked) and R3
  status (marked mitigated); round 2 clean. Each resolution chosen by
  the owner on a weighted matrix.
- **Gate**: markdownlint, gitleaks `origin/main..HEAD`, local SonarQube
  passed, CI 7/7 green; docs-only diff.
- **Refs**: #46 (stays open: steps 3–7) · **Merge**: `dd7f0e2`

### PR #148 merged: Vaultwarden 1.37.4 (#46, step 4)

- **What**: default image bumped from 1.36.0 to 1.37.4 (compose,
  `.env.example`, README).
- **Why**: Bitwarden clients 2026.7 and later failed to log in ("KDF
  config response does not contain a valid KDF type"): 1.36.0 answers
  the prelogin with flat KDF fields, current clients read the nested
  `kdfSettings` object returned from 1.37.0 on. Also resolves risk R5
  of the security audit.
- **Checked**: 1.37.x breaking notes against this setup (legacy
  prelogin and register endpoints, `IP_HEADER`, CLI send) and the
  arm64 manifest.
- **Rollout**: the Pi runs 1.37.4, container healthy (checked
  2026-10-24).
- **Refs**: #46 step 4 · **Merge**: `206befc`

### PR #150 merged: n8n 2.44.6 and cloudflared 2026.10.3 (#46, step 3a)

- **What**: compose defaults and `.env.example` bumped from n8n
  2.16.0 and cloudflared 2024.8.3. Direct jump chosen on a weighted
  matrix: the only workflow uses Webhook v2.1 and Telegram v1.2, none
  deprecated, and the SQLite migrations are automatic.
- **Rollout on the Pi**: cold archive of `/mnt/appdata/n8n` first
  (n8n stopped about a minute); the two `N8N_IMAGE_TAG=latest` lines
  removed from the Pi `.env` so the compose defaults apply; pull and
  recreate; migrations finished without error. The quick-tunnel URL
  rotated, `WEBHOOK_URL` and `N8N_HOST` updated, n8n recreated.
- **Tests**: `/healthz` 200 through the tunnel; one end-to-end POST on
  the feedback webhook reached Telegram (owner confirmed). The
  Impropedia widget needs no repointing: it is disabled in production
  until a stable URL exists (#143).
- **Monitoring**: new Uptime Kuma HTTPS monitor on the tunnel
  `/healthz`, to update at each URL rotation until #143.
- **Side findings**: `WEBHOOK_URL` deprecated in favour of
  `N8N_WEBHOOK_URL` (#151); the feedback webhook reflects any `Origin`
  in its CORS answer (#152).
- **Rollback**: stop, pin 2.16.0 first, restore the archive, `up -d`.
- **Review**: `automated review` clean on the first round.
- **Gate**: yaml-lint, `docker compose config`, gitleaks, local
  SonarQube passed, CI 7/7 green.
- **Refs**: #46 (stays open: steps 3b, 5–7; step 4 done in PR #148) ·
  **Merge**: `afaf2d5`

### PR #149 merged: step 2 log entry

- **Review**: `automated review` round 2 (P3): the IPv6 probe line
  claimed six custom ports; only 22, 1883, 8096 and 8123 were custom
  (80 and 443 in the default list). Fixed and replied inline. A slow
  re-review was replaced by the local review, at the owner's request.
- **Merge**: `d59d66f`

### PR #154 merged: Caddy 2.11.7 (#46, step 3b)

- **What**: compose default, `.env.example` and README bumped from
  2.8.4. Release notes 2.9.0 → 2.11.7 checked against the Caddyfile:
  none of the 2.11 breaking changes applies (16 KiB header limit,
  dropped `_`/`.` header fields, 1-minute idle timeouts, stricter
  validation); `caddy validate` passes with 2.11.7.
- **Cold archive**: Caddy stopped under a minute, `/mnt/appdata/caddy`
  archived through a throwaway container (no sudo needed), internal
  root fingerprint recorded. The archive holds the CA private keys and
  was first created world-readable; tightened to mode 600 in a 700
  directory right away (single-user host, no exposure).
- **Rollout**: pull and recreate (about 10 s of HTTPS downtime). Root
  fingerprint unchanged, so trusting devices are unaffected; the five
  sites answer over HTTP/2; Vaultwarden API and prelogin OK; Kuma
  dashboard live over websockets; owner confirmed Jellyfin playback
  and the Vaultwarden extension login.
- **Rollback**: stop, pin 2.8.4 first, restore the archive, `up -d`.
- **Review**: `automated review` clean on the first round.
- **Gate**: `caddy validate`, yaml-lint, markdownlint, gitleaks, local
  SonarQube passed, CI 7/7 green.
- **Refs**: #46 (stays open: steps 5–7) · **Merge**: `88fb637`

### PR #157 merged: Uptime Kuma 2.5.7 and Homepage v2.7.0 (#46, step 5)

- **What**: Uptime Kuma 2.3.2 → 2.5.7 and Homepage v1.13.2 → v2.7.0
  (compose defaults, `.env.example`, READMEs). Kuma release notes
  2.4.0 → 2.5.7 announce no breaking change. The only Homepage v2
  breaking change is the authentication gate, opt-in; enabling it is
  tracked in #156.
- **Cold archive**: Kuma stopped about 30 s, `/mnt/appdata/uptime-kuma`
  archived through a throwaway container, mode 600 in a 700 directory;
  the archived database passes `PRAGMA integrity_check` with its 8
  monitors.
- **Rollout**: pull and recreate both services; both healthy, Kuma
  logs clean, 7 monitors up (the eighth is the standing test monitor),
  Homepage and Kuma answer through Caddy.
- **SD space**: the new images pushed the SD card to 83 %, above the
  80 % bar of the audit. The five superseded images (n8n 2.16.0,
  cloudflared 2024.8.3, Caddy 2.8.4, Kuma 2.3.2, Homepage v1.13.2,
  about 6.5 GB) were removed with owner approval: SD back to 68 %.
  Rollbacks now re-pull the old tag; the data archives are kept.
- **Review**: `automated review` clean on the first round.
- **Gate**: `docker compose config`, yaml-lint, markdownlint, gitleaks,
  local SonarQube passed, CI 7/7 green.
- **Refs**: #46 (stays open: steps 6–7), #156 · **Merge**: `81edbc1`

### Issue #46 closed: host upgrade, reboot and issue triage (steps 6 and 7)

- **Step 6 (host)**: the owner ran `sudo apt full-upgrade` in `tmux`
  over the LAN: 127 packages (OpenSSH, OpenSSL, sudo, systemd, Docker
  29.9.2, Tailscale 1.104.2), 0 pending afterwards. Rebooted with the
  owner next to the Pi: kernel 6.18.50 active, `/mnt/appdata` mounted
  again by UUID, every container healthy, the five Caddy sites answer,
  SD card at 71 %.
- **Tunnel**: the quick-tunnel URL rotated twice (Docker restart, then
  reboot); each time `WEBHOOK_URL` and `N8N_HOST` were updated, n8n
  recreated and the Kuma tunnel monitor repointed, both back up.
- **Step 7 (triage)**: #22 closed as not planned (Dependabot #90 and
  weekly Trivy #130 replace Watchtower); #10 and #28 commented with the
  reboot and rotation evidence; #15–17 and #81 left out of scope.
  Follow-ups opened during the brick: #151, #152, #156.
- **Audit**: `docs/security/AUDIT.md` moved to v2: final versions
  column, R1/R4/R5/R6 resolved, R2/R9 partly resolved, step 6 record
  (§6.2), follow-ups in §5.2.
- **Refs**: closes #46

## 2026-10-28

### UFW: let the Nest Mini fetch Home Assistant audio (#162)

- **What**: one UFW rule on the Pi, `allow from <nest-ip> to any port
  8123 proto tcp` (comment `Nest Mini fetches HA TTS audio`), applied
  by the owner; `ufw status numbered` shows it as rule 2.
- **Why**: confiture Piper TTS (benoit-bremaud/confiture#4) plays
  answers on the Nest Mini, which must fetch the audio from HA on the
  LAN; UFW dropped 8123 from the LAN. Owner MCDA: Nest only 435/500,
  whole LAN 330, Caddy HTTPS 265 (the Nest rejects the internal CA).
  The Nest IP is reserved on the box. HA itself stays tailnet-first.
- **Audit**: `docs/security/AUDIT.md` §6 UFW record updated.
- **Refs**: closes #162

## 2026-10-30

### Storage: disable UAS for the JMS578 bridge of the appdata HDD (#168)

- **What**: `usb-storage.quirks=152d:0578:u` appended to the single
  line of `/boot/firmware/cmdline.txt` on the Pi (backup
  `cmdline.txt.bak-2026-10-30-pre-168`), applied by the owner, then
  rebooted. After the reboot, `lsusb -t` shows `Driver=usb-storage`,
  `/mnt/appdata` is mounted from `sda1` and the whole stack is healthy.
- **Why**: on 2026-10-29 about 22:57 the appdata HDD link stalled;
  the #11 guard (`RequiresMountsFor=/mnt/appdata`) stopped Docker
  cleanly at 23:03 (diagnosis in benoit-bremaud/home-assistant#45).
  SMART is clean (CRC 0, no reallocated or pending sector), so the
  JMS578 bridge in UAS mode is the probable cause. Owner MCDA: disable
  UAS 410/500, observe only 360, powered hub 330, SSD swap 250.
- **Docs**: `storage/INVENTORY.md` Disk #7 gets the post-incident
  SMART read, the quirk note (check and rollback) and a JMS578 reminder
  in the integration procedure.
- **Open**: 7-day watch for UAS/USB resets and ext4 errors, readable
  once the persistent journal (#169) is in place; #168 stays open
  until then.
- **Refs**: refs #168

### Storage: make the #168 UAS rollback safe and document the trade-off (#172)

- **What**: `storage/INVENTORY.md` Disk #7 note: the rollback now
  removes only the quirk with a targeted `sed` plus a `cat` check, the
  `.bak` file is a last resort only; a reboot after a `cmdline.txt`
  edit needs physical access to the Pi; the UAS-off trade-off (BOT, no
  command queuing, slightly lower throughput) is recorded; re-check
  commands added; the integration procedure states that every future
  JMS578 bridge also runs in BOT.
- **Why**: automated review (Should Have) after PR #170: restoring the
  frozen `.bak` would silently drop later `cmdline.txt` edits, and a
  remote reboot on a malformed line can leave the headless Pi
  unreachable. Docs-only, nothing changed on the Pi.
- **Refs**: closes #172, refs #168

### Host: keep the systemd journal across reboots (#169)

- **What**: versioned drop-in `bootstrap/journald/50-persistent.conf`
  (`Storage=persistent`, `SystemMaxUse=100M`, all levels kept),
  installed by a new idempotent `bootstrap.sh` step; install procedure
  and post-restart runbook (`journalctl -k -b -1`) in
  `bootstrap/README.md`.
- **Why**: Raspberry Pi OS ships `Storage=volatile`, so the
  2026-10-29 appdata stall could not be proven after the reboot. Owner
  MCDA: persistent on the SD card 435/500 (HDD 330, remote syslog 330);
  keep all levels 450/500 against `MaxLevelStore=notice` 240 (USB/UAS
  resets are info level); installer step in `bootstrap.sh` 410/500
  against manual procedure only 400.
- **Measured before**: about 8 MB of journal in 10 h; SD root 83 % used.
- **Open**: `journalctl --list-boots` > 1 after the next owner-approved
  reboot; then #168's 7-day watch can be read.
- **Refs**: closes #169, refs #168

## 2026-11-02

### CI: bump scorecard-action to v2.5.0 (#175)

- **What**: `.github/workflows/scorecard.yml` pins
  `ossf/scorecard-action` v2.5.0 (commit `fa7117db`) instead of v2.4.0.
- **Why**: the OSSF Scorecard workflow has never passed on main since
  the repo went public (35 red runs, 2026-06-16 to 2026-10-30). From
  2026-10-22 (20 runs) the v2.4.0 image no longer pulled from
  `gcr.io`; v2.5.0 pulls `ghcr.io/ossf/scorecard-action:v2.5.0`. The
  earlier failures (2026-06-16 to 2026-08-17) were in the analysis
  step itself; their logs have expired, cause unknown. Owner MCDA:
  v2.5.0 440/500 against v2.4.4 370.
- **Checked**: the image pull succeeds on a branch run. The action
  refuses any non-default branch on `workflow_dispatch`, even with
  `publish_results: false` (temporary test commit, reverted), so the
  analysis can only be proven on main after the merge.
- **Accepted risk**: the action pins its image by tag, not digest;
  this is set upstream and cannot be pinned from the workflow.
- **Result**: squash-merged as `a084e96` (PR #176). The first green
  Scorecard run on main (run 41433988517): image pull, analysis,
  publication and SARIF upload all succeed. #175 closed.
- **Refs**: closes #175 (PR #176)

### Host: make status.bb-homelab.local resolve on the Pi across reboots (#161)

- **What**: the `bootstrap.sh` hostname step now adds
  `127.0.0.1 status.bb-homelab.local` (overridable via
  `HOMELAB_STATUS_HOST`) to `/etc/hosts` and to the cloud-init template
  `/etc/cloud/templates/hosts.debian.tmpl`, only when missing;
  `services/uptime-kuma/README.md` documents the Pi-side entry next to
  the client one.
- **Why**: after the 2026-10-24 reboot every push from the Pi failed
  with `Could not resolve host` for about two days: cloud-init
  (`manage_etc_hosts: true`) rewrites `/etc/hosts` from its template at
  each boot and dropped the hand-added line. Hotfix on the Pi
  2026-10-26 (template + `/etc/hosts`, loopback; owner MCDA 465/500
  against `manage_etc_hosts: false` 425 and per-client `--resolve` 330).
  Owner MCDA for the repo fix: bootstrap step 475/500 against a
  cloud-init bootcmd drop-in 390 and a systemd oneshot 300.
- **Open**: confirm the name resolves on the Pi after the next
  owner-approved reboot; faster alert on a fleet-wide push outage to
  be filed separately.
- **Refs**: closes #161

### Backup: nightly archives of the Caddy PKI, Uptime Kuma and Jellyfin (#138)

- **What**: new generic `storage/scripts/appdata-backup.sh`
  (`<name> <container> <path>...`): pauses the container, `docker cp -a`
  the paths, resumes, writes an atomic `chmod 600` archive under
  `~/backups/<name>/`, keeps 7, pings a Kuma Push monitor on success.
  Three cron jobs (03:10 Caddy `/data`, 03:15 Kuma `/app/data`, 03:20
  Jellyfin `/config`), three new `SOURCES` in `pull-backups.sh`, restore
  procedure in `storage/APPDATA-BACKUP.md` linked from the three service
  READMEs.
- **Why**: audit finding R7 (#46): the Caddy internal CA and the Kuma
  data had no backup; losing the CA forces re-trusting every client.
  Jellyfin config added from the PR #137 review (needed before #142).
  Owner MCDA: generic script 480/500 against three copies of the n8n
  script 350 and a root `sudo tar` cron 275. `docker cp` goes through
  the daemon, so the root-owned dirs are read without sudo.
- **Test (2026-11-02, on the Pi)**: the three archives were written
  (16 K, 2.1 M, 4.9 M), the CA root and intermediate keys were in the
  Caddy archive, and the containers were back to healthy after the
  pause. The Kuma archive was restored into a throwaway container:
  `integrity_check` ok, 10 monitors, existing account.
- **Refs**: closes #138

### Security: Caddy and Jellyfin ports bound to loopback and the tailnet (#139)

- **What**: Caddy (80, 443/tcp, 443/udp) and Jellyfin (8096) publish on
  `127.0.0.1` and the Pi's tailnet IP instead of every interface; new
  sysctl drop-in `bootstrap/sysctl/99-bb-homelab-nonlocal-bind.conf`
  (`net.ipv4.ip_nonlocal_bind = 1`, installed by `bootstrap.sh`) so the
  tailnet bind survives Docker starting before `tailscaled`; ADR 0007;
  real per-port exposure table in `network/README.md`; R10 updated.
- **Why**: audit finding R10 (#46): Docker-published ports bypass UFW,
  so both services were open to the whole LAN. 30 days of logs showed
  tailnet clients only. Owner MCDA: bind to loopback + tailnet 395/500
  against `DOCKER-USER` rules 330, accept with an ADR 325 and
  `ufw-docker` 310.
- **Open**: Mosquitto 1883 stays LAN-wide by design (repo
  `home-assistant`).
- **Refs**: closes #139

## 2026-11-03

### Docs: host and network pentest plan and first report (#198)

- **What**: new `docs/security/README.md` (scope split, rules of
  engagement, reports), `docs/security/pentest-plan.md` (E1–E3, T1–T2,
  H1–H2, H4, L1–L2, L6–L7, P1, by criticality) and
  `docs/security/reports/2026-11-03-pentest.md`. `AUDIT.md` stays in
  place and is linked from the README.
- **Why**: owner MCDA (2026-11-03): pentest docs split by target owner;
  hub-service tests live in `home-assistant` `docs/security/`
  (home-assistant#95, PR home-assistant#96), with test IDs shared
  across both plans.
- **Findings**: #196 (n8n editor and login public through the quick
  tunnel, no MFA), #197 (global IPv6, inbound filtering unverified).
- **Refs**: closes #198

## 2026-11-04

### Security: pentest session 2, campaign cards

- **What**: every read-only campaign card run on the Pi (exposure config,
  OSINT, secrets at rest, tailnet, privilege escalation, container
  isolation, SSH config, image and OS vulnerabilities, OS hardening,
  resources, physical); report
  `docs/security/reports/2026-11-04-pentest.md`; plan gains a card column
  and new IDs H9–H12, L11, P5.
- **Why**: owner choice (2026-11-04): full campaign under a scope file
  validated the same day, a separate go per active test.
- **Findings**: #200 (shared proxy network reaches Vaultwarden directly,
  Medium), #201 (fixable Critical CVEs in service images, Medium), #202
  (SD card at 83 %, no disk alert, Medium), #203, #204, #205, #206 (Low).
- **Active cards** (one owner go each): tailnet scan partial (top 1000
  TCP, only expected or tracked ports open); LAN scan partial (routed from another subnet, all
  filtered); web apps partial (by address only); lateral probe refused by
  the scope guard, not worked around.
- **Open**: #207 tracks every card not run (Caddy virtual hosts out of
  scope, same-subnet scan, tailnet full range, SSH audit rerun, Shodan /
  Censys, `sudo` outputs, tailnet ACL export, restore drill,
  maintenance-window cards).
- **Refs**: #200 to #207 (#207 stays open: it tracks the cards not run)

### Storage: disk fill-up alert and Docker storage move runbook (#202)

- **What**: PR #212 adds `storage/scripts/disk-usage-check.sh` and
  `storage/DISK-ALERT.md` (cron every 15 min, push to an Uptime Kuma
  monitor, space and inodes on `/` and `/mnt/appdata`, threshold 80 %)
  with an activity diagram. PR #214 adds `storage/DOCKER-STORAGE-MOVE.md`
  (move `/var/lib/docker` and `/var/lib/containerd` to `/mnt/appdata`:
  preconditions, two-pass copy, config validated before the move,
  same-day and later rollback, one-week cleanup including the orphan
  `bb-homelab-n8n-data` volume) and ADR 0008.
- **Why**: pentest finding H11 (#202, SD card at 83 %, no disk
  alert). Docker 29 uses the containerd image store, so images live
  outside `data-root`: both stores must move. Owner MCDA (2026-11-04):
  move to the HDD 385/500 against cleanup only 330 and booting the Pi
  from SSD or HDD (#29) 285; consequence: no container starts without
  the HDD.
- **Open**: nothing has run on the Pi yet. Order: runbook with the owner
  present once #168 is closed or its journal stays clean, cleanup one
  week later, then install the alert; #213 tracks the Docker and
  containerd settings in `bootstrap/`.
- **Merge**: `8e55131` (#212), `a0bd751` (#214)
- **Refs**: #202 (stays open until `/` is under 80 % and the alert runs)

### Security: one proxy network per backend (#200)

- **What**: the shared `bb-homelab-proxy` bridge is replaced by one
  external network per backend, `bb-homelab-proxy-<svc>`, joined by that
  backend and Caddy only; Caddy gets its own `edge` bridge for its
  default route; every Caddy site is tailnet-only (`tailnet_only`
  snippet) except its exact health path, plus `/api/push/*` on Kuma for
  the Pi's own pushes; Uptime Kuma probes the backends through Caddy over
  HTTPS and trusts only Caddy's `root.crt`. ADR 0009 supersedes point 2
  of ADR 0002; deployment diagram
  `docs/architecture/diagrams/network-isolation/08-deployment.md`.
- **Why**: pentest finding #200 (Medium): any compromised backend reached
  `vaultwarden:8080` directly, skipping Caddy's tailnet and `/admin`
  rules, and could spoof `X-Real-IP`. MCDA choices validated by the
  owner: per-backend networks (430/500), probes via Caddy (410/500),
  tailnet filter on every site (390/500), `bb-homelab-proxy-<svc>`
  naming (420/500).
- **Design review**: automated review (Must Have): host-network
  containers bypass bridge isolation (follow-up #216), no wildcard
  Docker aliases, Caddy needs its own gateway network, new ADR required;
  all fixed in the design before implementation.
- **Cutover (2026-11-05, remote, owner away, one owner go per step)**:
  read-only preflight first (Docker 29.9.2, Compose 5.6.1; Kuma probes,
  pushes, n8n workflows and Home Assistant calls inventoried: only the
  n8n and Vaultwarden probes used Docker names, every push goes through
  `status.bb-homelab.local` on `127.0.0.1`); branch checked out on the
  Pi; five networks created (`172.27`–`172.31.0.0/16`); Caddy and the
  five backends recreated, all healthy; `caddy_edge` got
  `192.168.16.0/20` because the default `172` pool is exhausted (#217);
  n8n and Vaultwarden probes switched to the Caddy names (2 retries),
  200 OK. Card LATERAL by IP: only Caddy reaches Vaultwarden.
- **Incident**: `docker compose up -d` in `services/n8n` also restarted
  `bb-homelab-cloudflared` (`restart: unless-stopped`), stopped since
  2026-11-03 for #196: the quick tunnel ran from 12:29 to 13:16 CET
  before it was stopped by hand; its logs show no registered tunnel URL.
  Runbook fixed: re-up `n8n` alone.
- **Pending**: remove the empty `bb-homelab-proxy` once the nightly
  backup pushes are green; put the Pi checkout back on `main` after the
  merge; the client-side check that `*.bb-homelab.local` resolves to the
  IPv4 tailnet address only was not run.
- **Follow-up**: #217 (restrict the Kuma `/api/push/*` exemption to
  the `edge` gateway).
- **Refs**: #200, #216, #217, ADR 0009

## 2026-11-05

### Security: service image bumps and Critical CVE waivers (#201)

- **What**: bumped every service image to its newest patch release:
  Uptime Kuma 2.5.7 → 2.5.9-slim, Jellyfin 10.11.9 → 10.11.11,
  Vaultwarden 1.37.4 → 1.37.5, n8n 2.44.6 → 2.47.2, Caddy 2.11.7 →
  2.11.8, cloudflared 2026.10.3 → 2026.10.7 (container stays stopped,
  #196); Homepage v2.7.0 was already current. Added `.trivyignore.yaml`
  with one purl-scoped, dated waiver per remaining fixable Critical.
- **Why**: the 2026-11-04 pentest counted 22 fixable Critical CVEs on the
  running images.
- **Result** (`trivy image --platform linux/arm64 --scanners vuln
  --severity CRITICAL --ignore-unfixed --exit-code 1 --ignorefile
  .trivyignore.yaml`, Trivy 0.76.1): Caddy, Homepage, cloudflared and
  Vaultwarden 0; Uptime Kuma 5, Jellyfin 6, n8n 1, all waived (12
  entries). The scan exits 1 without the ignore file and 0 with it.
- **Decisions** (MCDA validated by the owner): n8n to the latest minor
  2.47.2 rather than staying on 2.44.x (430/500); Uptime Kuma on the
  `-slim` variant, which drops Chromium and the embedded MariaDB, after
  a read-only check on the Pi (SQLite, no real-browser monitor), and
  Jellyfin ASP.NET Core waivers tied to the 12.x migration (415/500);
  waivers scoped by exact `purls` (440/500); the reachable `protobufjs`
  waived with a short expiry (465/500).
- **Reachable waivers**, a deliberate exception to "unreachable only":
  Jellyfin ASP.NET Core 9.0.16 (direct on the tailnet IP :8096 and via
  Caddy; the 10.11 branch is frozen, fix is #142) and Kuma `protobufjs`
  (admin-only, through a gRPC monitor proto; none configured), both until
  2027-01-04; n8n `brotli-libs` (libcurl via git, freetype via
  graphicsmagick) until 2026-12-05. Other waivers until 2027-02-03.
- **Review**: automated review (Must Have): stale deployment diagram,
  false "not reachable" claim on `protobufjs`, a scan command that never
  failed without `--exit-code 1`, waivers without a follow-up issue; all
  fixed.
- **Rollout**: see the PR #220 deployment entry below.
- **Follow-up**: #219 (review waivers before expiry).
- **Refs**: #201, #219, #142, #90, #130

### Deployment: PR #220 on the Pi, Jellyfin stopped (#201)

- **What**: PR #220 (squash `c538756`) deployed remotely over Tailscale,
  owner away, one owner go per step. Pi checkout fast-forwarded to
  `c538756`; the `.env` tag overrides were already commented out. Images
  pre-pulled, then recreated one service at a time: Caddy 2.11.8, Uptime
  Kuma 2.5.9-slim, Vaultwarden 1.37.5, n8n 2.47.2 (`up -d n8n` alone;
  cloudflared stayed stopped, #196). All healthy, every site answers
  through Caddy, 12 of 14 Kuma monitors green (checked before the
  Jellyfin stop; Kuma has no Jellyfin HTTP probe, only `backup-jellyfin`).
  Merge gate on the PR head `1d9c55c`: CI 7/7, local SonarQube passed,
  hosted review with no findings; the Pi smoke check ran after the merge.
- **Backups**: cold archives before the database migrations, in
  `~/backups/` on the Pi (`/mnt/appdata` is root-writable only, and
  `sudo` needs a password): `vaultwarden-pre-1.37.5-2026-11-05.tar.gz`,
  `n8n-pre-2.47.2-2026-11-05.tar.gz`, mode 600, SD card only (the PC pull
  copies per-service folders only): delete them once the new versions
  have run a week without trouble. n8n migrations ran cleanly; the 2
  active workflows are identical before and after.
- **Jellyfin stopped**: owner decision (MCDA, option C 360/500): Jellyfin
  will be replaced by PopcornTV, so it is stopped (`docker compose stop`)
  instead of upgraded. Its nightly backup cron line was removed (copy of
  the crontab kept on the Pi) and the `backup-jellyfin` Kuma monitor is
  paused. The Homepage tile and the Caddy route now return 502, as
  expected. The #202 runbook expects four nightly archives instead of
  five. The two ASP.NET Core waivers stay until the image
  leaves the compose files.
- **Disk**: the SD card was at 95 % (1.6 GB free) with old and new images
  side by side; removing the five unused images by explicit tag
  (`docker image rm`, no global prune) brought it to 77 % (6.4 GB free).
  The move of Docker storage to the HDD (#202 runbook) is still pending.
- **Known red monitors** (red for 6 hours before the rollout, unrelated):
  `n8n tunnel (public)` (cloudflared stopped, #196) and `ZZ-TEST-alerte`
  (test monitor).
- **Notes**: n8n warns that `binaryData` becomes `storage` in v3; the
  vaultwarden login-alert patterns still match 1.37.5 (upstream diff).
- **Refs**: #201, #220, #196, #202, #219

## 2026-11-06

### Docs: n8n workflow inventory (#222)

- **What**: read-only inventory of n8n on the Pi
  (`n8n export:workflow --all` in the container; last execution read
  from a copy of the database in a `mktemp -d` folder on the Pi, deleted
  right after). A French "Qui fait quoi"
  table now sits in `services/n8n/README.md`.
- **Finding**: n8n holds one workflow, `Impropedia — Feedback →
  Telegram` (active, webhook `POST /webhook/feedback` → Telegram message, last
  run 2026-10-24), and one credential, `Telegram account`. The Kaggle
  watcher does not run in n8n. The 2026-11-05 entry counted "2 active
  workflows": `n8n list:workflow` (all and `--active=true`) lists one,
  so that count was wrong. The webhook is unreachable while cloudflared
  stays stopped (#196). The credential drives a dedicated bot,
  "Impropedia Feedback" (identified by the owner), not the shared one.
- **Decision**: keep the workflow (owner, MCDA 425/500); no change on
  the Pi.
- **Refs**: #222

### PR #226 merged: n8n workflow inventory (#222)

- **What**: squash `cd9e4ad`; issue #222 closed. Docs only, no change
  on the Pi.
- **Merge gate** on the head `a9139a4`: CI 7/7, local CI mirror green
  (markdownlint MD060 only, yamllint, shellcheck, gitleaks full
  history), local SonarQube passed, no open comment.
- **Review**: automated review on `a9139a4`: no findings. The second
  bot reviewer was requested but the request registered nothing (no
  error, no pending request); the owner waived that review for this PR
  (no issue).
- **Pi checkout**: still on `c538756`. One `git pull --ff-only` with a
  60 s timeout printed nothing and left the checkout on `c538756`. The
  #201 session saw Pi → github.com fail with `curl` exit 35 (connection
  reset by peer, DNS fine) six times over an hour that morning.
  Networking left untouched; no tracking issue yet. Pull again once
  github.com answers.
- **Follow-ups**: #225 (stale `.env.example` variables, workflow name in
  `ARCHITECTURE.md`), #227 (sort all Telegram bots).
- **Refs**: #222, #226, #225, #227

### Telegram bot inventory and sort (#227)

- **What**: new `docs/telegram-bots.md` lists the seven bots the owner
  created (homelab and other projects), each with its user, last use
  and decision; n8n and Uptime Kuma READMEs link to it. Read-only
  survey: repo and Pi configs (variable names only), the Uptime Kuma
  notification list, the Telegram Web chat list (no bot chat opened,
  no token seen). `@bb_infra_alerts_bot` also serves the Healthchecks.io
  down-only webhook (ADR 0004). The notification name in the backup and
  disk-alert docs is corrected from `bb-homelab-alerts` to the real
  `BB Infra Alerts`.
- **Decisions** (owner, 2026-11-06): keep `@bb_infra_alerts_bot`
  (Uptime Kuma alerts), `@impropedia_feedback_bot` (n8n),
  `@kaggle_watcher_bb_bot` (Kaggle only), `@bbd_feedback_pipeline_bot`,
  `@brasse_bouillon_notif_bot`; delete `@bb_homelab_bot` (unused since
  2026-06-16) and `@BalanceBotWeeklyBot` (no longer used). The owner
  deletes them in BotFather, which revokes their tokens.
- **Open**: password-manager entry names, the bot used by `aristech`,
  the target chat of the non-homelab bots, and a `/mybots` cross-check.
- **Refs**: #227, #222

### PR #230 merged: Telegram bot inventory (#227)

- **What**: squash `51e3f4e`; issue #227 closed. Docs only, no change
  on the Pi.
- **Merge gate** on the head `3369dc7`: CI 7/7, local CI mirror green
  (markdownlint MD060 only, yamllint, gitleaks; shellcheck not run
  locally, no shell file changed), local SonarQube passed, no open
  comment.
- **Review**: local adversarial review in two rounds (round 1: 2 Must,
  5 Should, all fixed or answered; round 2: gate open); automated
  review (no findings) on `3369dc7`. No second bot reviewer was
  requested, since such requests registered nothing on #226.
- **Pi checkout**: the pull pending since #226 was not
  retried.
- **Pending (owner)**: delete `@bb_homelab_bot` and
  `@BalanceBotWeeklyBot` in BotFather after checking the Healthchecks.io
  integrations.
- **Follow-ups**: #229 (password-manager entry names, aristech bot,
  target chats, `/mybots` cross-check, `@HealthchecksBot` integration).
- **Refs**: #227, #230, #229

## 2026-11-07

### PR #242 merged: PopCornTV replaces Jellyfin (#240)

- **What**: squash `a8ec3a7`; issue #240 closed. Adds
  `services/popcorntv/` (image built on the Pi, own proxy network
  `10.203.60.0/29`, `web-sync` into the `popcorntv-web` volume served by
  Caddy), the Caddy site block, network and volume, the nightly backup
  at 03:25 with the off-Pi pull, and moves the media to
  `/mnt/appdata/media`. Jellyfin will be removed two weeks after cut-over.
- **Pi (owner)**: media moved to `/mnt/appdata/media`; PopCornTV data,
  cache and backup folders, network and volume created. Not yet done:
  image build, compose up, Caddy recreate, Kuma monitors, cron line.
- **Merge gate** on `c4d987e`: GitHub Actions is disabled (billing), so
  the local mirror was the gate: yamllint, markdownlint, shellcheck,
  gitleaks green, local SonarQube passed. CodeQL, Dependency Review,
  hadolint and Scorecard were not run; merged with
  `MERGE_GATE_WAIVER="github-actions-disabled-billing #240"` on the
  owner's yes.
- **Branch protection**: the 5 required status checks were removed from
  `main` (owner MCDA, 400/500); PR, `enforce_admins` and the force-push
  ban stay. Local attested gate tracked in #243.
- **Review**: local adversarial review in two rounds (round 1: 3 Must,
  all fixed, among them a `web-sync` `find -exec` that always exited 1,
  also fixed in popcorntv PR #120); hosted automated review hit its
  usage limit, none posted.
- **Follow-ups**: #241 (Homepage tile, network diagram, ADR superseding
  0003, `--ip-range`), #243 (local attested gate).
- **Refs**: #240, #242, #241, #243

## 2026-11-13

### PR #252 — feat(immich): deploy Immich on the Pi for the screenshot triage pipeline

- **What**: adds `services/immich/` (Immich v3.4.1, images pinned by
  digest, ML limited to OCR at upload time, internal backend network
  with an egress network for ML only, server with `cap_drop: [ALL]`),
  port 2283 on `127.0.0.1` + tailnet IP for the phone, the Caddy site
  `immich.bb-homelab.local` on its own proxy network, a nightly
  `pg_dumpall` with a Kuma push, and the home-laptop mirror over the LAN
  (`rrsync -ro`, `from=`, 30-day delayed delete). ADR 0010, three UML
  diagrams, README runbook, BACKUP.md.
- **Decisions (owner MCDA)**: host Pi (445), `/mnt/appdata/immich` (450),
  OCR-only ML (410, then OCR at upload 440), phone through the tunnel
  and PC through Caddy (465), dump + mirror (470), 30-day delayed delete
  (370), home laptop target (380). Six MCDA totals mis-added at
  presentation were corrected in review; no winner changed.
- **Pi deploy suspended**: Trivy finds fixable CRITICAL CVEs in the
  upstream server, ML and Postgres images; the owner chose to wait for
  fixed upstream images (470) over waivers. screenshot-triage #3 waits.
  Right after the merge, create `bb-homelab-proxy-immich` on the Pi
  (Caddy refuses to start without it).
- **Merge gate** on `56478cc`: no attestation in this repo; SonarQube
  passed, gitleaks clean, shellcheck, yamllint, markdownlint green; the
  Pi smoke test was not run (deploy suspended); merged on the owner's
  explicit yes. The log entry rides in this PR (owner MCDA 460).
- **Review**: local adversarial review in two rounds (round 1: 7 Must,
  all fixed); automated review (Must Have): restore made fail-fast;
  automated review (Disagree): an internal proxy network would stop the
  port publish the phone needs.
- **Follow-ups**: #250 (mirror freshness alert), #251 (Postgres 14 EOL);
  #141 must keep LAN SSH for the laptop (AUDIT R13).
- **Refs**: #224, #252, #250, #251

## 2026-11-18

### PR #253 — fix(caddy): drop capabilities and set no-new-privileges

- **What**: Caddy runs with `cap_drop: [ALL]`, `cap_add: [NET_BIND_SERVICE]`
  and `no-new-privileges`. First hardening step of #131.
- **Decisions (owner MCDA)**: capabilities + `no-new-privileges` only, no
  `read_only` or non-root yet (430); keep `NET_BIND_SERVICE` so a rollback
  below 2.11.8 still starts (470).
- **Constraint**: `/mnt/appdata/caddy` must stay owned by `0:0`, or Caddy
  fails to start (README, APPDATA-BACKUP).
- **Merge gate**: no attestation in this repo. Linters and gitleaks green
  on `cbdc780`; SonarQube passed on `d1bd07e` (two earlier runs failed on
  a 95 % full dev disk). Merged head `6443830` adds only the review
  report. Merged on the owner's explicit yes.
- **Review**: local adversarial review in three rounds (last on
  `cbdc780`), 0 Must; automated review: no findings.
- **Pi deploy**: done, see 2026-11-19.
- **Refs**: #131, #253

## 2026-11-19

### Deployment: PR #253 on the Pi (#131)

- **Deployed**: Pi checkout on `818ba12`; Caddy recreated
  2026-11-19T08:31Z.
- **Hardening**: `healthy`, `CapEff 0x400` (NET_BIND_SERVICE only),
  `NoNewPrivs 1`.
- **Data**: `/data` and `/config` all `0:0`; no permission error in the
  logs since start.
- **Renewal**: leaf `notBefore` 2026-11-19T15:21Z, after the 08:31Z
  start: renewed under the hardening.
- **HTTPS**: 200 in Chrome on status, vaultwarden, n8n, popcorntv; home
  loaded (status not captured).
- **Down backends**: 502 on the health paths of jellyfin (stopped) and
  immich (not deployed); `/` answers 403 from loopback (tailnet_only);
  both with `curl -k`.
- **Not checked**: Kuma monitors, HTTP/3, port 80 from the tailnet.
- **Refs**: #131, #253

## 2026-11-20

### Maintenance: Pi disk cleanup and container resource limits (#256)

- **Audit**: `/` (SD) 86 %, `/mnt/appdata` 10 %; RAM 7.9 GiB, 5.5 GiB
  available; swap = zram 2 GiB (priority 100, 52 MiB used) + `/swapfile`
  2 GiB on the SD (priority -2, unused); journald already capped at 100 MB.
- **Cleanup on the Pi (owner)**:
  - `/var/lib/{docker,containerd}.old` deleted (#202, 12 GB): `/` 86 % → 44 %.
  - `apt-get clean`, pip and uv caches, ESPHome build cache: about 0.6 GB.
  - `docker builder prune --filter until=168h`: 0 B, the whole cache was
    newer than 7 days (PopCornTV builds); kept.
  - 4 stale local branches and `Caddyfile.bak-2026-11-10` removed from
    the Pi checkout.
- **Repo change**: `mem_limit` + `pids_limit` on caddy (256m/256),
  homepage (384m/256), n8n (1536m/512), uptime-kuma (512m/256) and
  popcorntv (2g/192, the memory and pids caps of its pi-staging compose,
  without its `cpus: 2`); `memswap_limit` = `mem_limit` on these five and
  on vaultwarden, so no container swaps.
- **Decisions (owner MCDA)**: regenerable caches only (405); build cache
  older than 7 days only (420); memory + pids limits (430); keep the SD
  swapfile as an unused fallback behind zram (460); no swap per container
  (420).
- **Deploy**: recreate one service at a time, naming it
  (`docker compose up -d n8n`): a bare `up -d` in `services/n8n` would
  start cloudflared, kept stopped for #196.
- **Follow-up**: popcorntv#405 aligns the reference
  `deploy/homelab/compose.yml`.
- **Merge gate**: no attestation in this repo. yamllint (known
  line-length warnings only), markdownlint, `docker compose config`,
  gitleaks and SonarQube green on `20e4be1`; squash-merged as `1c77c31`
  (PR #257) on the owner's explicit yes.
- **Review**: local adversarial review in two rounds, 0 Must; the
  automated review did not run (usage limit).
- **Pi deploy**: done, see below.
- **Not touched**: Trivy cache (1.7 GB), `~/stt-bench` and `~/confiture-pi5`
  (confiture project), stopped containers, PopCornTV rollback images.
- **Refs**: #256, #202

### Deployment: PR #257 on the Pi (#256)

- **Deployed**: Pi checkout on `1c77c31`; homepage, uptime-kuma,
  vaultwarden, popcorntv, n8n then caddy recreated one at a time after
  the 2026-11-20T21:11Z merge, each `healthy` before the next.
- **Caps applied**: `docker inspect`: `MemorySwap` = `Memory` (no swap)
  and `PidsLimit` set on all six; `docker info` prints no swap-limit
  warning.
- **Use after restart**: caddy 19 MiB / 256 MiB, homepage 107 / 384,
  n8n 411 / 1536, uptime-kuma 148 / 512, popcorntv 43 / 2048,
  vaultwarden 19 / 512.
- **cloudflared**: not started (#196): `up -d n8n` names the service.
- **Next check**: OOM kills and restarts on or after 2026-11-27 (#258).
- **Refs**: #256, #257, #258

## 2026-11-21

### Forgejo git forge: conception and compose (#260)

- **What**: `services/forgejo/` (compose, `.env.example`, README),
  Caddy site `git.bb-homelab.local` with its own proxy network
  `bb-homelab-proxy-forgejo`, deployment diagram and ADR 0011.
- **Why**: a git forge under the owner's control, as an alternative to
  GitHub for personal projects.
- **Decisions (owner MCDA, ADR 0011)**: SQLite (450 vs 350); HTTPS
  through Caddy plus built-in SSH on the tailnet IP, port 2222 (455 vs
  390 and 370); LTS 15.0.12 rootless (470 vs 375); closed instance; no
  Actions runner.
- **Image facts checked on the v15.0.12 tag**: one volume
  (`/var/lib/gitea`, no `/etc/gitea` in the rootless image); an empty
  `SECRET_KEY` falls back to a key public in the source, so the compose
  requires `FORGEJO_SECRET_KEY`.
- **Backup**: `appdata-backup.sh forgejo bb-homelab-forgejo
  /var/lib/gitea` at 03:35, Push monitor `backup-forgejo`, pulled to the
  PC by `pull-backups.sh`; procedure in `storage/APPDATA-BACKUP.md`.
- **Pi, 2026-11-21**: empty `~/backups/forgejo` (mode 700) created
  before the deploy, so the PC's nightly `rsync` of the new source does
  not fail (exit 23) while Forgejo is not deployed yet.
- **Checks**: local container run with the compose hardening (healthy,
  read-only rootfs, admin CLI, paused `docker cp` copy passes
  `PRAGMA integrity_check`); Trivy image scan, CRITICAL with a fix: 0.
- **To test at the first deploy**: restore from an archive; a web upload
  above 64 MB and a PR merge (the container `/tmp` is a 64 MB tmpfs).
- **Not done yet**: Pi deployment, admin account (created by the owner),
  restore test, the ADR on Forgejo's role next to GitHub.
- **Refs**: #260

### Backup: Home Assistant off-site unblocked (stale restic lock)

- **What**: the `ha-backup` Push monitor was DOWN. Local archives ran
  every night, but `offsite.sh` failed since 2026-11-08 with
  `repository is already locked`: a lock left on 2026-11-07 12:03 by a
  dead PID (970392) on the `home-assistant` restic repository.
- **Fix**: `restic unlock` (removed 1 stale lock), then a manual
  `offsite.sh` run: backup, retention, 5 % check, heartbeat sent (first
  `curl` timed out, the retry passed).
- **Gap**: archives from 2026-11-08 to 2026-11-14 rotated out locally
  before reaching R2; off-site history has no copy of those days.
- **Follow-up**: #263, clear stale locks before each off-site run (Home
  Assistant and vaultwarden scripts).
- **Refs**: #263

### Network: n8n quick tunnel restarted (owner decision)

- **What**: `bb-homelab-cloudflared` started again so the claude.ai n8n
  connector can reach n8n; new trycloudflare hostname written to
  `WEBHOOK_URL` and `N8N_HOST` in the Pi's `.env` (previous file kept
  outside the checkout, in `~/.config/bb-homelab/env-backups/`), n8n recreated; `/healthz` 200 locally and
  through the tunnel.
- **Why**: owner override of the MCDA (pause monitor 375, named
  tunnel with Access 345, quick tunnel 230): the matrix did not weigh the
  connector's need for a public URL, which only the tunnel options meet;
  quick tunnel over named tunnel because #143 is not ready.
- **Risk accepted**: n8n login and API public again (#196); MFA on,
  community nodes and unauthenticated webhooks (#152) still open.
- **Owner to do**: point the connector, the `n8n tunnel (public)` Kuma
  monitor and the Impropedia widget at the new hostname.
- **Durable fix**: #143 (named tunnel, Cloudflare Access).
- **Refs**: #196, #143, #152

### Backup: stale restic locks cleared before each vaultwarden off-site run (#265, merged)

- **What**: merged as `7e0e48a`. `services/vaultwarden/scripts/offsite.sh` runs a plain
  `restic unlock` before `restic backup`; a killed run no longer blocks
  every later run. New stubbed test `services/vaultwarden/tests/offsite-test.sh`
  (call order, failed unlock stops the run, fails on `--remove-all` or
  `--quiet`); `BACKUP.md` documents the behaviour.
- **Why**: the Home Assistant off-site was blocked for 14 days by one
  stale lock (#263); vaultwarden had the same pattern.
- **Decision (owner MCDA)**: unlock before each run (485) over unlock on
  failure only (405) and no change (300).
- **Rule**: manual restic runs on the Pi use the cron user, never `sudo`:
  the cron user's `unlock` cannot signal a root PID and would remove that
  live lock as stale.
- **Pi check, 2026-11-21**: a `restic backup` killed with SIGKILL left
  1 lock; the next `offsite.sh` run logged `successfully removed 1 locks`,
  then backup, retention, check and heartbeat (Kuma push URL set, no
  heartbeat warning), exit 0, 0 locks left. A 0 B snapshot
  tagged `lock-test`, left by a first botched attempt, was removed with
  `restic forget --prune` (owner's yes); 21 vaultwarden snapshots intact.
- **Not done yet**: the same fix in the home-assistant repository (own
  session); fixed `flock` path (#266).
- **Refs**: #263, #265, #266

## 2026-11-22

### Forgejo: first deployment recorded, instance settings hardened (#268)

- **Deployed, 2026-11-21**: `bb-homelab-forgejo` on the Pi, image
  `15.0.12-rootless`, healthy; web through Caddy on
  `https://git.bb-homelab.local`, git over SSH on `100.121.134.61:2222`.
  Admin account `benoit` created by the owner, 2FA on.
- **Access**: tailnet policy rule limits port 2222 to the dev PC
  (`100.67.85.126`), set by the owner. SSH host key fingerprint recorded
  in `services/forgejo/README.md`; client key `id_ed25519_forgejo` with
  `IdentitiesOnly yes`.
- **Monitoring**: Uptime Kuma HTTP monitor `Forgejo` on `/api/healthz`
  and Push monitor `backup-forgejo`.
- **Backup**: nightly archive at 03:35 (first cron run 2026-11-22,
  `forgejo-2026-11-22_033501.tar.gz`).
- **Restore test, 2026-11-21**: passed, from an archive holding a test
  repository; procedure in `storage/APPDATA-BACKUP.md`. Two fixes to
  that procedure: the integrity check uses `python3` (`sqlite3` is not
  installed on the Pi) and the restore guard refuses a missing or empty
  archive before it deletes anything.
- **Instance settings (compose)**: title `bb-homelab git`; every new
  repository forced private; private preselected for organisations and
  accounts; 2FA required for every account; sessions in the database
  (a restart no longer signs out); mailer off.
- **Checked on a throwaway local 15.0.12 instance**: title shown; session
  kept after a restart; an account without 2FA is sent to the security
  page and its API token is refused. `DEFAULT_PRIVATE` and
  `DEFAULT_ORG_VISIBILITY` only preselect the web form: an API-created
  repository or organisation was public. With `FORCE_PRIVATE=true` an
  API-created repository is private, even with `"private": false`; an
  admin `PATCH` can still publish it.
- **Decision (owner MCDA)**: `FORCE_PRIVATE=true` (470) over the same
  plus an agent convention (445) and the convention alone (225).
- **Found**: `POST /user/repos` needs `write:user`; the agent token
  (user read) creates repositories under an organisation only. Open
  point for the migration (#262).
- **Agent API token**: `user-benoit-agents-2026` (repository, issue and
  organization write, user read; no admin, no notification), created by the owner, value
  only in `~/.config/forgejo/token` on the dev PC. No expiry: rotate by
  hand, reminder 2027-11.
- **Decision (owner MCDA)**: repository layout mirrors GitHub (440/500):
  `benoit-bremaud/*` under `benoit/*`, `StudioB22/*` under a private
  organisation `StudioB22`, same repository names. First repository:
  `benoit/saint-thomas` (private).
- **Checked after review**: an API token of the admin account with
  `write:repository` only can `PATCH` a repository back to public
  (`FORCE_PRIVATE` binds non-admins only): residual risk, recorded in the
  README. Forgejo 15 tokens have no expiry field. `reset-mfa` exists for
  a lost second factor. `DEFAULT_USER_VISIBILITY` applies to accounts
  created from the CLI too.
- **Also fixed**: the Uptime Kuma integrity check used `sqlite3` (absent
  on the Pi); both checks open the database read-only, so a missing file
  fails instead of answering `ok`; the restore guard also refuses an
  unreadable archive. Stale "not deployed" lines updated in
  `network/README.md`, `services/README.md`,
  `services/uptime-kuma/README.md`. ADR 0011 left as a dated record.
- **Not done yet**: apply the new settings on the Pi (`git pull`,
  `docker compose up -d`); web upload above 64 MB and a PR merge;
  organisation `StudioB22`; the ADR on Forgejo's role next to GitHub,
  with the repository-layout decision; the migration bricks of epic #262.
- **Refs**: #260, #262, #268

### Deployment: PR #269 on the Pi (#268)

- **Applied, 2026-11-22**: Pi clone fast-forwarded to `518f4f1`,
  `bb-homelab-forgejo` recreated at 22:05 UTC with the hardened instance
  settings, healthy.
- **Refs**: #268, PR #269

### Incident: claude.ai n8n connector "Server not responding"

- **Symptom, 2026-11-22**: the claude.ai n8n connector showed "Server not
  responding".
- **Checked**: n8n healthy (`/healthz` 200, `/mcp-server/http` 401
  without a token); OAuth complete (consent given, authorization code and
  refresh token rows in n8n's SQLite); yet no MCP request reached n8n.
  Temporary debug logging reverted.
- **Root cause**: Cloudflare quick tunnels (`*.trycloudflare.com`) do not
  support Server-Sent Events; the edge buffers `text/event-stream`, which
  n8n's MCP streamable HTTP transport relies on.
- **Decision (owner MCDA)**: named Cloudflare tunnel (470/500) over
  Tailscale Funnel (410) and keeping the quick tunnel (155). Fixed in
  #143 below.
- **Refs**: #143

### Network: n8n named Cloudflare tunnel (#143)

- **What**: cloudflared runs the remotely managed named tunnel
  `bb-homelab-n8n` (`tunnel --no-autoupdate run`, token from the Pi
  `.env` as `TUNNEL_TOKEN`, compose fails fast without it). Public
  hostname `n8n.benoitbremaud.fr` → `http://127.0.0.1:5678`, created in
  the Cloudflare dashboard by the owner. n8n gets `N8N_HOST`,
  `N8N_WEBHOOK_URL` (replaces `WEBHOOK_URL`, deprecated since n8n 2.30,
  #151) and `N8N_PROXY_HOPS=1` (one proxy in front: cloudflared or Caddy;
  silences the express-rate-limit `X-Forwarded-For` warning).
- **Decision (owner MCDA)**: hostname `n8n.benoitbremaud.fr` (410) over
  `automation.` (340) and `hooks.` (300). Totals first shown as 450/310
  were wrong; corrected in review and the owner re-confirmed A. ADR 0012.
- **Token**: tunnel `bb-homelab-n8n`; no expiry on Cloudflare tunnel
  tokens, yearly rotation, next 2027-11 (#273); procedure in
  `services/n8n/README.md`.
- **Docs**: `services/n8n/README.md` (named tunnel, rotation, consumers),
  `network/README.md`, `docs/security/AUDIT.md` (R2/R6 hostname
  addressed), `docs/security/pentest-plan.md`,
  `storage/DOCKER-STORAGE-MOVE.md`, `services/caddy/README.md`.
- **Compose**: `N8N_HOST` and `N8N_WEBHOOK_URL` are now required; a
  localhost default would also become the MCP OAuth issuer.
- **Also updated**: `services/n8n/BACKUP.md` (token not backed up; a
  restore host starts n8n only while the Pi tunnel runs), `AGENTS.md`,
  `ARCHITECTURE.md`, `docs/security/README.md` (the named tunnel
  hostname is public by design).
- **Not done yet**: Pi apply, end-to-end widget webhook test after a
  cloudflared recreation, MCP client reconnection; results go in a log
  entry after the apply.
- **Follow-ups**: #274 (Cloudflare Access on the n8n editor), #273
  (token rotation).
- **Refs**: #143, #151, #46

## 2026-11-26

### Deployment: n8n named tunnel on the Pi (#143)

- **Applied**: Pi `.env` set (`N8N_HOST`, `N8N_WEBHOOK_URL`, tunnel
  token; old `WEBHOOK_URL` removed, mode 600, `docker compose config`
  OK); `docker compose up -d`: 4 tunnel connections registered,
  `https://n8n.benoitbremaud.fr/healthz` 200, `/mcp-server/http` 401
  without a token, HSTS present. `--force-recreate cloudflared` keeps the
  hostname (200). `.env.bak-143` deleted after the checks.
- **MCP connector**: removed and re-added on
  `https://n8n.benoitbremaud.fr/mcp-server/http`, owner login and
  consent, status "Connected"; `search_projects` and `search_workflows`
  answer. The 2 OAuth clients of the quick-tunnel era revoked in n8n;
  3 token-less client rows left.
- **Webhook end to end**: POST on `/webhook/feedback` 200, execution
  succeeded, Telegram message received. The Impropedia widget is
  disabled on GitHub Pages (no endpoint in the bundle,
  `VITE_FEEDBACK_ENDPOINT` unset, Actions off on that repo): nothing to
  repoint.
- **Monitoring**: Uptime Kuma monitor "n8n tunnel (public)" moved to the
  new hostname; it stays red because the Pi has no IPv4 Internet egress
  (gateway answers, `ping -4 1.1.1.1` 100 % loss, IPv6 fine) and the
  Kuma container has no IPv6. Follow-up #307 (owner MCDA: IPv6 probe plus
  IPv4 egress watch, 425/500).
- **Refs**: #143, #151, #307, PR #275

### Token rotation incident: partial N8N_ENCRYPTION_KEY exposure (#143)

- **What**: about 35 of the 64 hex characters of `N8N_ENCRYPTION_KEY`
  were shown in a working session transcript during the Pi apply. No
  value is recorded here.
- **Impact**: credential encryption uses the whole key (about 116 bits
  still unknown, and the attacker also needs `database.sqlite`).
  Session signing was weaker: with `N8N_USER_MANAGEMENT_JWT_SECRET`
  unset, n8n derives its JWT secret from every other character of the
  key (seeded once in the database as `signing.jwt`), leaving about 56
  unknown bits.
- **Decision (owner MCDA)**: set an independent JWT secret, keep the
  encryption key (420/500) over a full key rotation (370) and keeping
  everything (365). The secret was generated on the Pi by the owner,
  stored in the password manager, never displayed in a session.
- **Change**: `N8N_USER_MANAGEMENT_JWT_SECRET` required by the compose
  (fail fast), documented in `.env.example`, `services/n8n/README.md`,
  `BACKUP.md`, `AGENTS.md` and the restore-test skill. Changing it logs
  users out and invalidates n8n API keys (here only the "MCP
  Server API Key", no consumer found); the OAuth MCP connector and the credentials are not
  affected.
- **automated review (Must Have)**: the docs first said only sessions
  were affected (API keys too); `AGENTS.md` bootstrap and `BACKUP.md`
  restore prerequisites lacked the new required variable. Fixed.
- **Not done yet**: Pi deploy after the merge (`git pull`,
  `docker compose up -d n8n`), then the editor login and connector
  check.
- **Refs**: #143

### Deployment: PR #308 on the Pi (#143)

- **Applied, 2026-11-26**: Pi clone fast-forwarded to `182f6f4`,
  `bb-homelab-n8n` recreated, healthy, `N8N_USER_MANAGEMENT_JWT_SECRET`
  present in its environment; `/healthz` 200, `/mcp-server/http` 401
  without a token; the OAuth MCP connector still answers
  (`search_projects`).
- **Not done yet**: owner login to the editor with the new JWT secret.
- **Follow-ups from the review of the n8n workflows and bots**: #309
  (secure the public feedback webhook, error workflow, export),
  benoit-bremaud/n8n-kaggle-watcher#72 (relaunch or retire the stopped
  watcher).
- **Refs**: #143, PR #308, #309, benoit-bremaud/n8n-kaggle-watcher#72

### PR #324 — docs(decisions): add ADR 0014 role of Forgejo against GitHub

- **What**: `docs/decisions/0014-forgejo-role-against-github.md`
  records the owner decisions of 2026-11-26 (epic #262): Forgejo is
  the main forge of every active personal repository and of
  `StudioB22`; everything private, no push mirror to GitHub (MCDA:
  private + mirror 445, all private 375, stay on GitHub 350; owner
  chose all private, portfolio visibility loss accepted); Renovate
  replaces Dependabot (#297); Forgejo boards replace Projects v2
  (#316; Forgejo boards 410, Plane 325, Linear 280); full history,
  issues and PRs with their numbers, labels, milestones and releases
  migrated; GitHub copies archived read-only and private, not deleted (#321).
- **Follow-up**: the global "public by default" rule (ADR-0005) is
  amended in benoit-bremaud/agents-skills#582; this repository's own "public" statements in #323; GitHub Packages added to #313.
- **Refs**: #281, #262

## 2026-11-28

### PR #326 — docs(storage): record the Forgejo disk capacity verdict

- **What**: capacity section in `storage/APPDATA-BACKUP.md`. Measured on
  the Pi: HDD `/mnt/appdata` 391 GB free (11 %), SD card `/` 16 GB free
  (44 %), `~/backups` on the SD card. GitHub repositories to migrate:
  1 148 MB (`benoit-bremaud`, 137) + 24 MB (`StudioB22`, 157), about
  1.5 GB with attachments and releases.
- **Verdict**: data fits the HDD; the Forgejo backup peak (8 archives
  plus the staging copy, about 13.5 GB, 27 GB with growth) does not fit
  the SD card; the PC copy has no retention (about 45 GB a month).
  MCDA: move backups to the HDD 450, restic on the HDD 380, `KEEP=2` on
  the SD card 360, dedicated backup disk 355; owner chose the HDD move
  (archives, staging copy, PC retention), filed as #325 (blocks the
  pilot #306).
- **Refs**: #312, PR #326, #325, #262

## 2026-12-14

### PR #330 — feat(penpot): self-host Penpot on the homelab behind Caddy

- **What**: Penpot 2.19.3 stack in `services/penpot/` (frontend, backend,
  exporter, multi-user MCP server, PostgreSQL, Valkey, Mailpit) behind
  Caddy at `https://penpot.bb-homelab.local`, tailnet only; nightly backup
  at 03:40 with an Uptime Kuma Push monitor.
- **Local tests (2026-12-08)**: 7 containers healthy, `/readyz`,
  `/mailpit/` and `/mcp/stream` reachable on the proxy network, CLI
  account, backup then restore.
- **Pi tests**: site 200 from the tailnet, nothing answers on the LAN IP;
  `/mailpit/` reachable from the admin PC only; nightly backup and
  heartbeat OK; PNG export job ended OK; MCP `initialize` and
  `execute_code` OK; team invitation received in Mailpit with its
  accept link (test invitation then cancelled).
- **Account model**: one account, one team per consumer project, one MCP
  key (180 days, expires 2027-06-12); per-project accounts dropped (owner
  decision). README updated.
- **Migration from the local instance**: two consumer teams
  re-imported; two files too large for a browser upload left for a manual
  import; empty local files not imported. Local instance retired (owner decision), data kept on disk; the #255
  criterion "re-import on the local instance" is dropped.
- **Refs**: #255, PR #330

## 2026-12-15

### PR #334 — fix(penpot): wait for Google Fonts before export captures

- **Symptom**: every export (UI, MCP `export_shape`) rendered Google
  Fonts text (Lato) in a serif fallback; the browser showed Lato.
- **Cause**: not the internal network. The exporter loads Google Fonts
  through the frontend proxy (`/internal/gfonts/`, 200 from its Chromium).
  Its bitmap and SVG renderers sleep a fixed 1 s, wait for the fonts
  already declared, then capture; on the Pi the render page needs about
  3 s to run its scripts, so the capture came before Lato was requested
  (font CSS requests answered 499, client gone). Same code in 2.20.0.
- **Fix**: `services/penpot/scripts/exporter-start.sh`, the exporter's
  command, raises that sleep to 6 s in `app.js` and refuses to start if
  the target is missing (README gives the upgrade fallback). A render
  now takes about 8 s instead of 3 s. The PDF renderer waits differently
  and is not changed nor tested. MCDA: start script 385, WASM render
  engine on the teams 340, upstream report only 275.
- **Pi test**: same patch applied live to the running exporter (owner
  approved), then MCP exports from `01_foundations`, page "Test screen":
  two Lato texts as PNG (900, 400) and one as SVG, all in Lato, font
  requests 200.
- **automated review (Should Have)**: README states the PDF scope, the
  two-render pool limit and the upgrade fallback; upstream report filed
  as follow-up #333.
- **Refs**: #332, PR #334, #333

## 2026-12-17

### Penpot: complete the migration from the local instance (#335)

- **What**: the files PR #330 left on the retired local instance are now
  on the Pi: V-SEA `20_web-app` (25 MB, 184 media objects) and
  `vev-1499_type2-cover` (58 MB, 74), the `benoitbremaud-fr` team
  (projects `00_readme`, `01_foundations`, `90_archive`, one empty file
  each), and the six empty PopCornTV scaffolds in a new project
  `90_archive-local` of the PopCornTV team. Empty files kept this time
  as structure placeholders (owner decision, #335); the two `New File 1`
  drafts hold nothing worth keeping and stay behind.
- **How**: `.penpot` v3 export on the local backend (flag
  `enable-urepl-server` enabled for the export, then removed), import
  through the RPC `import-binfile` (multipart `name`, `project-id`,
  `file`; a `version` field sent as a string fails validation) with a
  one-day access token of the owner, revoked afterwards. The two large
  files, which failed in the browser, import this way.
- **Checks**: every file loads through `get-file`; media object counts
  match the local instance. Ids change; no consumer repository
  referenced the old ids.
- **Local instance**: started for the export, compose file restored
  (identical to its 2026-12-14 backup), stack stopped again, volumes
  untouched; still retired.
- **Refs**: #335, #255, PR #330

## 2026-12-18

### ADR 0013: Forgejo Actions as a mirror of the just recipes (#280)

- **What**: ADR 0013 supersedes ADR 0011 decision 5 for repositories
  that adopt the CI mirror. One `just` recipe per trigger: `just check`
  on pull requests (blocking), `just weekly` for drift (alerts only);
  no check lives only in YAML. `just nightly` stays local.
- **Owner decisions (MCDA)**: pull request checks = base plus security
  (445); docs = base plus structure (415); weekly run = drift only
  (400); alert = Pi timer, Forgejo API, Uptime Kuma, Telegram (440);
  one recipe per trigger (410); runner egress = tailnet tag, ACL to the
  Pi on 443, Caddy refusing the runner IP on every site except the
  forge (430); engine = Docker inside the runner VM (410).
- **Runner host**: a Proxmox VM on the Lenovo ST50 V2 (405). The HP
  ProBook interim phase is dropped: an audit showed it already serves
  the home voice assistant's language model with 8 GB of RAM, so it is
  not dedicated (details in #288). "Forge host" means the system
  running Forgejo; on a shared hypervisor the runner keeps its own VM
  on an isolated bridge (415).
- **automated review (Must Have)**: weekly drift was outside
  `just check`; runner egress reached every Caddy site; compose comment
  pointed to the wrong ADR; `just nightly` collided with the local L3
  tier, hence `just weekly`.
- **automated review (Should Have)**: ADR 0011 status line, compose
  check with generated dummy values that never overwrite a real `.env`,
  scored alternatives, no wildcard tailnet rule on the runner tag,
  registry read with the job token listed as untested.
- **Issues**: #280, #288 and #289 rewritten around the Lenovo VM;
  global rule update filed as benoit-bremaud/agents-skills#670.
- **Merge**: owner waiver, no `just gate` in this repository yet (#171).
- **Refs**: #280, PR #342, #262, #272, #288, #289, #171

## 2026-12-21

### Claude Code Remote Control on the Pi (#339)

- **What**: the Pi runs `claude remote-control` (machine `bb-homelab`)
  as the hardened systemd unit `claude-runner` under a dedicated user:
  sessions driven from the web or mobile execute on the Pi, in the
  sandbox folder `/srv/claude-runner/work`. ADR 0015, runbook in
  `services/claude-runner/README.md`.
- **Pivot**: the first design (`claude self-hosted-runner`, environment
  key, git proxy) needs a Team or Enterprise plan; the owner's
  individual plan does not offer it, so the branch switched to Remote
  Control on the same hardening.
- **Owner decisions (MCDA)**: systemd user over container (430); local
  proxy egress (415); sandbox folder, no repository yet (380); memory
  cap 2 GiB (the Pi had 2.2 GiB available); PR first, merge after the
  Pi checks.
- **Hardening**: `IPAddressDeny=any` except loopback, nft table
  limiting the service UID to tinyproxy on 127.0.0.1:8888, tinyproxy
  allowlist `api.anthropic.com`, `claude.ai`, `platform.claude.com`;
  `/mnt`, `/home`, Docker and Tailscale hidden; binary 2.1.345 installed
  by a signed, checksummed installer, auto-update disabled.
- **Verified on the Pi**: headless run `Connected`; session shows
  `bb-homelab` / `claude-runner` / `/srv/claude-runner/work`; appdata
  and `/home` denied; `example.com` 403 at the proxy; direct egress and
  n8n on loopback refused. A self-installed 2.1.353 copy under
  `~/.local` (first interactive run) was removed.
- **Monitoring**: Uptime Kuma push monitor `claude-runner` (600 s) fed
  by a 5-min cron that stops on any restart. While creating it, Kuma
  was found frozen since 2026-12-16 03:14 (unhealthy, no alert);
  restarted, cause tracked in #344.
- **automated review (Must Have)**: loopback services open, signature
  check accepting any key, secret echoed at entry, `/srv` not masked,
  root-owned `~/.claude` bypassable and breaking state writes; AI tool
  naming rule without an exception for this service (exception added
  to `.claude/rules/security-invariants.md`).
- **automated review (Should Have)**: proxy-independent egress tests,
  `ProtectProc=invisible`, Tailscale paths hidden, `OOMPolicy=continue`,
  monitor blind to a server stuck offline, MCDA arithmetic, token
  exposure stated (account-wide, no documented revocation path).
- **Follow-ups**: #344 (Kuma freeze), #345 (a real repository for
  sessions), #346 (push tokens on curl command lines).
- **Merge**: `824911b`, owner waiver, no `just gate` in this repository
  yet (#171).
- **Refs**: #339, PR #341

### Nightly backup of the Saint-Thomas private data directory (#348)

- **What**: `storage/scripts/saint-thomas-backup.sh` archives
  `/mnt/appdata/saint-thomas/data` every night at 03:45 with a plain
  `tar` (no pause, no `docker cp`: the app writes atomically). Only
  `data/` is archived; `secrets/` and `model/` stay out. 7 archives in
  `/var/backups/saint-thomas`, pulled to the PC. Procedure in
  `storage/APPDATA-BACKUP.md`.
- **Owner decision (MCDA)**: root-owned copy in `/usr/local/sbin` run
  from root's crontab, root-owned backup directory (0750 root:benoit)
  (430) over root cron on
  the repo checkout (360) and a sudoers rule (280): the other two let
  `benoit` reach root.
- **automated review (Should Have)**: archives now `root:benoit 0640`
  and rotated by name, so `benoit` cannot age or rewrite them; the script
  refuses a backup directory another user can write; a refused push URL
  only drops the ping; `backup.log` created at install; restore test
  starts with a manual run.
- **Verified on the Pi (2026-12-21)**: first archive 568 KiB,
  `root:benoit 0640`; Uptime Kuma push monitor `backup-saint-thomas`
  (93 600 s) green; restore test `restore: same files`, every restored
  file owned by `10001`; PC pull copied the archive.
- **Accepted risk**: the PC copy sits on an unencrypted workstation disk
  (SM-21 in the app repository), recorded, not blocking.
- **Merge**: `5bfeee9`, owner waiver, no `just gate` in this repository
  yet (#171).
- **Refs**: #348, PR #350

## 2026-12-22

### Uptime Kuma froze unalerted for five days (#344)

- **What happened**: on 2026-12-16 at 03:15:01 the nightly appdata
  backup ran `docker pause` on Kuma; runc timed out after 10 s waiting
  for the cgroup to freeze. The cgroup stayed frozen while Docker still
  reported the container as running, so the script's `docker unpause`
  was refused (`is not paused`), every health check failed with
  `cannot exec in a paused container`, and the next five backups failed
  with `container not running`. `docker restart` on 2026-12-21 fixed it.
  No alert: Kuma cannot alert on itself.
- **Root cause evidence**: backup log, `dockerd` journal. The kernel log
  shows no OOM, USB reset or hung task, so what slowed the freeze is
  unknown (likely an SQLite write waiting on the USB HDD).
- **Fix**: `appdata-backup.sh` now restarts the container when the pause
  or the unpause fails, then exits non-zero without archive or heartbeat,
  so the backup push monitor alerts; a signal during the pause still
  resumes the container. Covered by `storage/tests/appdata-backup-test.sh`.
- **automated review (Must Have)**: the pause flag is set before
  `docker pause`, so a signal during the pause cannot leave the container
  paused. **(Should Have)**: restart on a failed unpause, health-log
  runbook command, Kuma ping edge in the data-flow diagram, bot inventory.
- **Watchdog (owner decision, MCDA)**: Kuma pings a new Healthchecks.io
  check `uptime-kuma-alive` through an HTTP monitor (470) over extending
  `home-infra-watchdog` service-checks (400), a new script in this
  repository (395) and a restart timer with direct Telegram (310).
  Backup fix: restart on a failed pause (445) over stop/start each night
  (420) and a copy without pause (400). Setup and a "Kuma figé" runbook in
  `services/uptime-kuma/README.md`.
- **Refs**: #344

### PR #356 merged: Kuma watchdog live and tested (#344)

- **Merge**: `de5997a`, owner waiver, no `just gate` in this repository
  yet (#171).
- **Verified on the Pi**: `git pull` to `de5997a`, the 5 backup-script
  tests pass; a manual Kuma backup exits 0 with its heartbeat.
- **Watchdog**: Healthchecks.io check `bb-homelab/uptime-kuma-alive`
  (5 min period, 10 min grace) and Kuma HTTP monitor #24
  `healthchecks-uptime-kuma-alive` (300 s, 2 retries, no notification).
  Freeze test: `docker pause` at 14:41, Telegram alert at 14:55.
- **Healthchecks.io cleanup**: new checks tick every integration by
  default; email and native Telegram are now off on all 4 checks, only the
  down-only webhook stays.
- **Clearer alerts (owner decision, MCDA)**: Healthchecks.io webhook text
  "PANNE + probable cause" (425) over adding an action line (405) and the
  old text (345); Kuma message template that adapts its sentence to push
  or HTTP monitors (415) over a plain title (395) and Kuma's default
  (345). Both formats are in the Kuma README.
- **Incident after the test**: after the 25 min pause, `docker unpause`
  left Kuma refusing every push with HTTP 404
  (`SQLITE_CONSTRAINT` on `stat_hourly`): about 50 min of false DOWN
  alerts on the push monitors. `docker restart` fixed it; the README test
  and runbook now say to restart, never unpause, after a long freeze.
  Tracked in #362.
- **Kuma cleanup**: monitors `ZZ-TEST-alerte` (old test, always down)
  and `backup-jellyfin` (Jellyfin stopped, backup cron removed) deleted.
- **Follow-ups**: #357 (same pause fix for n8n and Vaultwarden), #362,
  home-infra-watchdog#21 and #22.
- **Refs**: #344, PR #356, #362

### ADR 0016: hardened CI baseline for Forgejo (#349)

- **What**: ADR 0016 supplements ADR 0013 after a study against OWASP
  Top 10 CI/CD Security Risks, the OWASP CI/CD Security Cheat Sheet, the
  Forgejo v15 Actions security docs, SLSA and NIST SP 800-204D. Four
  `just` tiers (L0 fast on pre-commit and commit-msg, L1 check on
  pre-push and Forgejo pull requests, L2 gate local and attested, weekly
  drift) and six gaps, each tracked.
- **Why**: nothing is enforced today: no `justfile`, no git hooks, no
  attestation, Forgejo Actions off, GitHub Actions disabled; SonarQube
  and gitleaks run only in a hand-launched review.
- **Decision (owner, MCDA)**: SonarQube stays in `just gate`, Forgejo
  requires the `gate` status on `main` (455) over a tokenless forge job
  reading the analysis (385) and a SonarQube token as a forge secret
  (265). The status is declarative; the signed note checked by
  `just merge` stays the proof; on Forgejo it waits for #311.
- **Gaps → issues**: ephemeral and hardened runner (#289), forks and
  repository creation bounded (#351), signed commits with instance and
  bot signing keys (#287), tag and digest on the public images of the
  eight tag-only services (#352), Forgejo security announcements and audit-log retention
  (#353), SonarQube Community Build single-branch check (#337).
- **automated review (Must Have)**: tag-only list was six services, not
  eight; L1 and weekly drifted from ADR 0013; the OWASP mapping credited
  ADR 0013 with controls it lacks. **(Should Have)**: gate status
  declarative and #311 dependency, signing-key prerequisite, commit-msg
  hook, `typos` excluding French documents, ephemeral claim narrowed,
  log retention split. Push gate open after three rounds.
- **Follow-ups**: #359 (security-invariants still lists required
  GitHub checks), #360 (GitHub automated-review ruleset still active).
- **Merge**: `7bcf925`, owner waiver, no `just gate` in this repository
  yet (#171).
- **Refs**: #349, PR #355, #359, #360

### PR #366 merged: local CI with just fast, check, gate and merge (#171)

- **Merge**: `0517b36`, owner waiver (bootstrap): `just gate` red on
  pre-existing image CVEs (#368), and `.github/allowed_signers` not yet on
  `main`, so `just merge` could not verify. Last merge through
  `gh pr merge`: from now on only `mise x -- just merge <n>` merges, on a
  head that carries the signed `gate` attestation.
- **What**: pinned toolchain (`mise.toml` + `mise.lock`), lefthook hooks
  (L0 on commit, L1 on push), recipes `fast`, `check` (lint, full-history
  gitleaks, env-file guard, every test suite), `gate` (check, SonarQube,
  Trivy on the 19 service images, attestation), `merge`, `qa-pi`; wiring
  tests in `scripts/test-local-ci.sh` (54 checks). L1 runs in 10–14 s.
- **Fix**: ten `grep -q` at the end of a pipe under `pipefail` in the Pi
  scripts (shellcheck 0.12, SC2337).
- **Owner decisions (MCDA)**: scope with attestation (395/500); SC2337
  fixed in place (410); AI attribution aligned on the no-AI-trace rule
  (440); `delete_branch_on_merge` enabled on GitHub (460); Trivy red
  handled by a waiver and a triage issue (440).
- **Review**: automated review (Must Have): 6 in round 1, all fixed;
  push gate open in round 2. Report:
  `docs/architecture/review-local/2026-12-22-ci-171-add-just-gate-recipe.md`.
- **First `just gate`**: red on Trivy (forgejo, immich-server, immich
  postgres, vaultwarden; n8n not scanned, Docker Hub rate limit).
  Triaged in #368, PR #372 `da4cf8c` (entry below).
- **Follow-ups**: #365 (remaining ADR 0016 L1 checks); PR #367, a
  duplicate attempt at #171, closed unmerged.
- **Refs**: #171, PR #366, #365, #368

### PR #372 merged: Critical CVE triage, just gate green on Trivy (#368)

- **Merge**: `da4cf8c`, first merge through `mise x -- just merge`, on the
  attested head `06cb6e1` (gate green: check, SonarQube, Trivy on the 19
  service images; popcorntv is a local build and is not scanned).
- **Triage** (Trivy 0.77.0, DB 2026-12-22): the unmapped findings were
  anyio and certifi in immich-machine-learning, cross-spawn and mongodb
  in Uptime Kuma and n8n. The new DB also flagged gosu in the Penpot
  `postgres:15.20`.
- **Owner decisions (MCDA)**: bump Forgejo to `15.0.14-rootless` (455)
  and Vaultwarden to `1.38.0` (410), both scan clean; keep n8n 2.47.2
  under 30-day waivers (410), upgrade tracked in #371; pull n8n from
  `docker.io` instead of the `docker.n8n.io` proxy (475), same digest, so
  the scan uses the Docker Hub login; Immich waivers serve the gate only
  (455): ADR 0010 amended, the pre-deploy scan runs without the waiver
  file, the deploy stays suspended.
- **Waivers**: 17 new entries in `.trivyignore.yaml` and the expired n8n
  brotli waiver (CVE-2026-111497) renewed once; purl-scoped, expiring
  2027-01-21 (30 days: n8n-only, immich-server, immich-machine-learning)
  or 2027-02-20 (60 days: Immich Postgres, Kuma and n8n npm packages,
  gosu).
- **Review**: automated review (Must Have): 2 in round 1 (Immich waivers
  against ADR 0010; Vaultwarden 1.38.0 passkey failures not counted by
  `login-alert.sh`), both fixed; push gate open in round 2. Report:
  `docs/architecture/review-local/2026-12-22-fix-368-trivy-image-triage.md`.
- **Pending on the Pi** (owner): deploy Forgejo, then Vaultwarden after a
  backup (1.38.0 adds a DB migration). The next `up -d` of n8n recreates
  it and restarts cloudflared (same digest).
- **Follow-ups**: #371 (n8n upgrade); the Jellyfin and Kuma protobufjs
  waivers expire on 2027-01-04 (#219).
- **Refs**: #368, PR #372, #371, #219, ADR 0010

### PR #373 merged: UML of the Forgejo CI runner (#282)

- **Merge**: `e88847b`, through `mise x -- just merge`, on the attested
  head `42c3f94` (gate green; popcorntv is a local build and is not
  scanned).
- **What**: deployment and pull request sequence diagrams under
  `docs/architecture/diagrams/forgejo-ci/`, matching ADR 0013 and
  ADR 0016, linked from both ADRs and the Forgejo docs. They describe the
  target: nothing is installed on the runner side yet.
- **Owner decision (MCDA)**: one sequence, the pull request check only
  (450/500); the weekly run is not modelled.
- **Review**: automated review (Must Have): 3 in round 1 (required `gate`
  status and signed commits missing, runner drawn as persistent, image
  Trivy scan listed as local only) and 2 in round 2 (job token rights,
  place of the Caddy refusal), all fixed; push gate open from
  round 3, confirmed in round 4. Report:
  `docs/architecture/review-local/2026-12-22-docs-282-model-forgejo-ci-runner.md`.
- **Open risks, recorded on #283**: re-registration credential of the
  ephemeral runner, cache server open to jobs by default, job token
  rights on a same-repository branch (the Forgejo v15 docs contradict
  each other), Caddy refusal condition (#288).
- **Follow-ups**: #283 (threat model) is next; ADR 0016 still says the
  Forgejo path of `attest.sh` and `just merge` awaits #311, but both
  scripts already contain it; to settle in #311.
- **Refs**: #282, PR #373, #283, #288, #289, #311, ADR 0013, ADR 0016

### PR #376 merged: remaining ADR 0016 L1 checks in `just check` (#365)

- **Merge**: `75225ef`, through `mise x -- just merge`, on the attested
  head `7a373b0`. The gate skipped the Trivy scan of the local popcorntv
  image; the owner waived that step, tracked in #377 (MCDA, 460/500).
- **What**: `typos` in `just lint`, new recipes `scan` (Trivy config and
  fs) and `rules` (branch name, README per service, ADR format). `typos`
  and the ADR format also run on staged files. ADR 0001 gains its Refs
  section.
- **Owner decisions (MCDA)**: one script each for the branch name and the
  ADR format, the README check inline in the justfile (470/500); Trivy fs
  scans CVEs only, gitleaks owns the secrets, so a gitignored `.env` no
  longer blocks a clean commit (470/500); the key and large-file guard
  and commitlint go to #375 (465/500).
- **Limit**: the repo has no Dockerfile, Trivy does not read its lockfiles
  (`mise.lock`, `aube-lock.yaml`) and has no compose check, so `just scan`
  finds nothing to read today. It guards future files.
- **Review**: automated review (Must Have): 1 in adversarial round 1
  (`typos` read fewer files in `just check` than in the hook) and 2 from
  the design, docs and tests passes (branch types of the skills refused by
  the check, ADR order and several ADRs untested), all fixed; push gate
  open from round 2. Report:
  `docs/architecture/review-local/2026-12-22-ci-365-l1-checks.md`.
- **Follow-ups**: #375, #377, #378 (duplicate ADR numbers, scan comment).
- **Refs**: #365, PR #376, #375, #377, #378, #262, ADR 0016

### PR #380 merged: threat model of the Forgejo Actions runner (#283)

- **Merge**: `d4ef1fb`, through `mise x -- just merge`, on the attested
  head `59b6795`. The gate skipped the Trivy scan of the local popcorntv
  image (#377); the owner approved the merge with that step named.
- **What**: `docs/security/threat-model-forgejo-runner.md` (eight threats,
  each control mapped to an issue or already in place, accepted risks,
  checks CK-1 to CK-10 before the pilot #293) and ADR 0017, which
  amends ADR 0013 decision 9
  and refines ADR 0016 gap 1. Both `forgejo-ci` diagrams updated. Nothing
  is installed yet.
- **Owner decisions (MCDA)**: a timer on the Pi registers a single-use
  runner per job and Proxmox restores the VM every night (405/500, the Pi
  alone is the fallback at 400); runner cache off (480/500); hardened
  protection of `main`, no auto-merge, signed note checked (390/500).
- **Tested** on a throwaway Forgejo 15.0.14 with runner 13.3.0: a job
  token forges the `gate` status, deletes unprotected branches and tags
  and erases the signed note, but cannot push to a protected `main`,
  merge or touch a protected tag. With an auto-merge scheduled by the
  owner, forged statuses merged the pull request without any gate.
- **Review**: automated review (Must Have): 3 in round 1 (nightly restore
  an intruder could postpone, snapshot refresh that could capture an
  intruder, stale sentence in ADR 0013), all fixed; push gate open from
  round 2, confirmed in round 3. Report:
  `docs/architecture/review-local/2026-12-22-docs-283-runner-threat-model.md`.
- **Left open**: the administration path into the runner VM, the owner's
  choice in #288.
- **Follow-ups**: controls recorded as comments on #287, #288, #289, #290,
  #293, #294, #311 and #329; #329 comes before the runner joins the
  tailnet; #381 (tailnet visibility note).
- **Refs**: #283, PR #380, #262, ADR 0013, ADR 0016, ADR 0017

### PR #383 merged: tailnet filter before the PopCornTV handle blocks (#329)

- **Merge**: `2c13081`, through `mise x -- just merge`, on the attested
  head `85e6a84`. The gate skipped the Trivy scan of the local popcorntv
  image (#377); the owner approved the merge with that step named.
- **What**: the global option `order respond before redir` in the
  Caddyfile. The 403 of `tailnet_only` now runs before any `redir`,
  `handle` or `route`, on every site. By default Caddy runs `handle`
  first, so PopCornTV skipped the filter. Exposure was limited: the ports
  are bound to loopback and the tailnet IP (#139), so it only let in the
  Pi itself and its containers.
- **Test**: `services/caddy/tests/tailnet-filter-test.sh` runs the real
  Caddyfile in the pinned image, without network, and checks every site.
  It also checks that a runner refusal added to `tailnet_only` (#288)
  reaches every site but the forge.
- **Owner decisions (MCDA)**: global order (455/500) over a `handle` in
  the snippet (400/500); the test needs Docker, so it runs from
  `just test-docker` in the pre-push hook and `just gate` (450/500), not
  in `just check`, which the CI job will run without a Docker socket.
- **Side effect**: a site-level `respond` now also runs before
  `basic_auth` and `forward_auth`. No site uses them; the rule is at the
  top of the Caddyfile.
- **Deployed** on the Pi by the owner the same day, with
  `docker compose up -d --force-recreate` (a reload keeps the old file,
  #127). From `127.0.0.1` on the Pi, PopCornTV answers 403 except
  `/api/health` (200). From the tailnet, PopCornTV works as before and
  the running sites answer.
- **Review**: automated review (Must Have): 2 from the tests pass (a
  filter opened to the LAN and a closed health path stayed green) and 1
  in adversarial round 2 (ADR 0016 did not know the new recipe), all
  fixed; push gate open from round 3. Report:
  `docs/architecture/review-local/2026-12-22-fix-329-popcorntv-tailnet-filter.md`.
- **Follow-ups**: popcorntv#560 (the reference copy
  `deploy/homelab/Caddyfile` should name the global option), #384 (stale
  Vaultwarden comment in the Caddyfile). #288 is no longer blocked by
  #329.
- **Refs**: #329, PR #383, #127, #139, #255, #283, #288, #292, #377,
  ADR 0009, ADR 0016, ADR 0017

## 2026-12-23

### PR #387 merged: ADR 0018, Remote Control in a VM on the Lenovo (#386)

- **Merge**: `a87cfa0`, through `mise x -- just merge`, on the attested
  head `e8e3f5f`. The gate skipped the Trivy scan of the local popcorntv
  image (#377); the owner approved the merge with that step named.
- **What**: ADR 0018 and the target deployment diagram. Remote Control
  moves from the Pi to a dedicated Proxmox VM on the Lenovo ST50 V2. The
  hardening of ADR 0015 is kept inside the VM. Docs only: no VM, bridge
  or firewall rule exists yet, and the Pi service still runs.
- **Owner decisions (MCDA)**: VM of 6 GiB now (380/500) over a VM after
  the memory upgrade (345) and staying on the Pi (295); two sessions at
  a time, as on the Pi today; merge ADR 0018 first, then start the
  runner VM (#288, 4 GiB) before the memory upgrade (375/500). The
  Penpot and SonarQube VMs on the Lenovo wait for that upgrade.
- **Review**: automated review (Must Have): 1, the draft superseded the
  hardening of ADR 0015 that it reuses. **(Should Have)**: DNS, NAT and
  ports were missing, so the VM had no working way out; other VMs not
  refused; monitoring lost without being stated; shared `HOME` with two
  sessions. All fixed; push gate open in round 2. The last commit
  (`e8e3f5f`, remaining remarks) had no further local round; the
  automated review on the PR found nothing on it. No report committed.
- **Open points for the VM**: NAT together with the Proxmox firewall is
  untested, and no path from the Lenovo to Uptime Kuma is open yet.
- **Follow-up**: PR #358 (two sessions on the Pi) uses ADR number 0017,
  already taken: renumber and rebase it, or close it.
- **Refs**: #386, PR #387, #288, #345, PR #358, #377, ADR 0015, ADR 0018

## 2026-12-24

### Vaultwarden 1.38.0 deployed on the Pi (#368)

- **What**: Vaultwarden 1.37.5 → 1.38.0, the version pinned by PR #372
  (`da4cf8c`). It fixes two Medium advisories (GHSA-mjm7-vhfm-hjp7,
  GHSA-9f85-5g8x-mrr8) and is required by Bitwarden clients 2026.12.0
  and later. No change to the compose file or to `.env`. This closes the
  Vaultwarden half of the deploys left pending by #368. Forgejo 15.0.14
  is still to deploy: the Pi runs 15.0.12.
- **How**: run by the owner on the Pi: image pulled first, service
  stopped, cold archive taken and checked, then `docker compose up -d`.
- **Backup**: `~/backups/vaultwarden-pre-1.38.0-2026-12-24.tar.gz` on the
  Pi, mode 600, SD card only. A test extraction gave
  `PRAGMA integrity_check` ok and the expected item count.
- **Checks**: container healthy with no restart, database migrations
  applied, integrity ok, same item count before and after, HTTPS and
  `/api/version` answer from the tailnet. The owner logged in with the
  Chrome extension.
- **Client note**: the first login from the extension failed with "Failed
  to fetch" while the server answered normally from the same PC. It
  worked after the extension settings were reviewed (server URL, site
  access); the exact cause was not established.
- **Rollback**: changing the tag alone is not enough, because the database
  is migrated. Stop the service, restore the whole cold archive
  (`db.sqlite3` with its `-wal` file) as in
  `services/vaultwarden/BACKUP.md`, then start with
  `VW_IMAGE_TAG=1.37.5`. Items saved since the archive are lost, and
  clients 2026.12.0 and later need 1.38.0.
- **Follow-up**: remove the 1.37.5 image and the cold archive after a week
  without trouble (from 2026-12-31).
- **Refs**: #368, PR #372

### Telegram bots sorted again (#229)

- **What**: `docs/telegram-bots.md` revised after a read-only check of
  each bot (repositories, Pi containers and timers, Uptime Kuma, n8n,
  Worker secret names, public `t.me` pages). No token read, no message
  sent. Rows added for Saint-Thomas, aristech and one private project:
  one bot each.
- **Decisions** (owner, 2026-12-24): keep `@kaggle_watcher_bb_bot` and
  `@impropedia_feedback_bot`, against the MCDA result (delete, 440/500
  and 435/500), because both projects are to be audited and relaunched;
  keep `@brasse_bouillon_notif_bot` (waitlist sign-ups) and update it
  with the project; `@BalanceBotWeeklyBot` stays to be deleted
  (decision of 2026-11-06).
- **Found**: `@bb_homelab_bot` is gone (no public `t.me` page). The
  Kaggle watcher has not run since 2026-05-25, yet its bot shows a
  message of 2026-10-24 whose sender is unknown. The Impropedia widget
  is off, so its n8n workflow receives nothing from the site.
- **Pending (owner)**: first, revoke the exposed token of
  `@brasse_bouillon_notif_bot` (#229) and log it as a token rotation
  incident; delete `@BalanceBotWeeklyBot`; remove the password-manager
  entries of `@bb_homelab_bot` and `@BalanceBotWeeklyBot`; give the
  usernames of the three added bots, and create or confirm those of
  aristech and the private project; confirm in `/mybots` that
  `@bb_homelab_bot` is gone.
- **Pending (check)**: sender of the 2026-10-24 Kaggle Watcher message.
- **Not checked**: Healthchecks.io integrations (last check 2026-12-22,
  #344) and the Cloudflare secrets of Brasse-Bouillon.
- **Refs**: #229, #227, benoit-bremaud/n8n-kaggle-watcher#72

## 2026-12-25

### n8n 2.50.19 deployed on the Pi (#371)

- **What**: n8n 2.47.2 → 2.50.19, the version pinned by PR #389
  (`ecff31d`). It fixes the seven advisories of the n8n security mail of
  2026-12-23. No change to `.env`; cloudflared was not recreated.
- **How**: run by the owner on the Pi, one step at a time, with the
  procedure of `services/n8n/BACKUP.md`. Six pulls from Docker Hub failed
  on the Pi (`connection reset by peer`, over IPv6, on a slow and lossy
  home link). The arm64 image was pulled on the PC, by the digest listed
  in the registry index, sent with `docker save | docker load`, and its
  layer list compared on both sides (same hash).
- **Backup**: `~/backups/n8n-pre-upgrade/n8n-2026-12-25_205102.tar.gz` on
  the Pi, SD card only, taken just before the restart. A test extraction
  gave `PRAGMA integrity_check` ok, one workflow and a last migration
  older than those of 2.50.19. An earlier archive of the same evening
  (`_192638`) was only listed.
- **Checks**: container healthy in about one minute with no restart,
  migrations finished, `n8n --version` 2.50.19, public `/healthz` and
  `/healthz/readiness` 200, REST API refused without login (401), the one
  workflow active. A test payload posted to the feedback webhook reached
  Telegram. The owner confirmed the login, the Telegram message and being
  the only n8n user; the user list was not read independently.
- **Not checked**: the Impropedia widget itself (off on the site).
- **Rollback**: the tag alone is not enough, see "Upgrade and rollback" in
  `services/n8n/BACKUP.md`. The 2.47.2 image on the Pi was pulled from
  `docker.n8n.io`, while the compose file reads `docker.io`: the owner
  tagged it `n8nio/n8n:2.47.2`, so a rollback does not depend on the
  registry.
- **Follow-up**: delete both archives and the 2.47.2 image after a week
  without trouble (from 2027-01-01).
- **Refs**: #371, PR #389, #357, #391

## 2026-12-27

### OOM check after the #256 resource caps (#258)

- **What**: read-only check on the Pi, planned for 2026-11-27 or later. No
  service, cap or file was changed.
- **Result**: no OOM kill found and no restart after a crash
  (`RestartCount` 0) on the six capped services, so no cap is raised.
  homepage and popcorntv were last started by the host reboot of
  2026-11-27 (cause not looked for). Memory peak of each running
  container (cgroup `memory.peak`, page cache included, so not comparable
  with the use logged on 2026-11-20), against its cap:

  | Service | Peak (MiB) | Cap (MiB) | Running since (UTC) |
  |---|---|---|---|
  | caddy | 78 | 256 | 2026-12-22 |
  | homepage | 308 | 384 | 2026-11-27 |
  | n8n | 828 | 1536 | 2026-12-25 |
  | uptime-kuma | 293 | 512 | 2026-12-22 |
  | popcorntv | 177 | 2048 | 2026-11-27 |
  | vaultwarden | 82 | 512 | 2026-12-24 |

- **Not covered**: the kernel journal starts on 2026-12-17, and the
  counters, restarts included, only cover the current container. Nothing
  is proven before 2026-12-17 for caddy, n8n, uptime-kuma and
  vaultwarden, nor before 2026-11-27 for homepage and popcorntv.
- **Found outside the six**:
  - Three OOM kills of a `python3` process at a container cap on
    2026-12-26 (00:31, 00:38 and 00:56 CET). The last one is
    `confiture-piper` (confiture project, cap 1536 MiB); the first two
    come from one container removed since, probably its previous version.
    None in the journal after that.
  - Six containers reached their cap, page cache included, and the kernel
    reclaimed memory without a kill: forgejo (762 times), penpot-frontend
    (147), confiture-satellite (101), penpot-exporter (55),
    penpot-mailpit (10) and penpot-mcp (1). The Penpot backend peaked at
    96 % of its cap, and 965 MiB in use at the check was not cache.
  - Host: 2.2 GiB available of 7.9; swap 1.5 GiB used, of which 363 MiB
    in `/swapfile` on the SD card, which was unused on 2026-11-20. The
    caps of the running containers add up to about 19 GiB, and four more
    have no cap, so raising one is not free.
- **Follow-up** (no issue yet): the swapfile is no longer the unused
  fallback decided on 2026-11-20; the 100 MB journal is too short to
  check a full week (first line 2026-12-25 when read on 2026-12-30).
- **Refs**: #258, #256, PR #257
