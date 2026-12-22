# Security — bb-homelab host and network

How the Raspberry Pi 5 host, its network and the future CI runner are secured and tested: the
pentest plan, its rules of engagement, the dated reports and the threat models.

## Scope split

The hub services run on this Pi but are tested from their own repository (owner MCDA,
2026-11-03, home-assistant#95). Test IDs are shared across both plans, so a test keeps one ID.

| Target | Repository | Plan |
|---|---|---|
| Host and network: internet exposure, n8n tunnel, tailnet, OS, Docker daemon and container isolation, this repository's web apps, SSH, LAN announcements, restore drill, SD card | this repository | [pentest-plan.md](pentest-plan.md) |
| Hub services: Mosquitto, Home Assistant, go2rtc, Zigbee2MQTT, Zigbee gateway, ESPHome nodes, curing-chamber resilience | `home-assistant` | [home-assistant `docs/security/`](https://github.com/benoit-bremaud/home-assistant/tree/main/docs/security) |

The 2026-10-23 configuration audit, its risk register and roadmap stay in
[AUDIT.md](AUDIT.md).

## Threat models

- [Forgejo Actions runner](threat-model-forgejo-runner.md) (#283): what a hostile CI job could
  do, the control for each threat and the issue that builds it.

## Rules of engagement

- **Scope file.** Each campaign runs under a private, owner-confirmed `docs/security/scope.yaml`
  (gitignored: targets, maximum risk, expiry); a hook refuses network tools aimed outside it, and
  a refusal is reported, never worked around.
- **Production only.** The Pi has no other tier: every test runs against the live services.
- **Owner's go per test** in chat before any active test (risk *Low* or above). *None* tests
  (read-only) run without asking.
- **High-risk tests** (DoS, firewall changes, reboot) run in a maintenance window agreed with
  the owner, with the rollback written down first; the owner is near the Pi for anything that
  may drop SSH.
- **No secret in a report**: redact tokens, passwords, keys, tunnel credentials; public IPs,
  quick-tunnel URLs and tailnet addresses stay out of the repository; the stable public
  hostname of the named tunnel is public by design (ADR 0012).
- **One issue per finding** (duplicate search first), on GitHub Project #48 `bb-homelab` or
  Project #77 `home-assistant`; the plan's status column links it.
- Each session writes a dated report under [reports/](reports/) (`YYYY-MM-DD-topic.md`).

## Reports

| Date | Report |
|---|---|
| 2026-11-04 | [Pentest session 2 — campaign cards](reports/2026-11-04-pentest.md) |
| 2026-11-03 | [Pentest session 1 — host and network](reports/2026-11-03-pentest.md) |
| 2026-10-23 | [Configuration audit](AUDIT.md) |
