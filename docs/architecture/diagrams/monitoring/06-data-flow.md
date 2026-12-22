# Data-flow diagram — monitoring — what flows and what is sensitive

> **Feature**: issue #44 — monitoring Stack B
> **Related ADRs**: ADR 0004 (monitoring architecture)
> **Decisions captured**: fault-only alerting + single bot channel

## Context

This diagram tracks **what data moves where** across the monitoring
layers, and flags the **sensitive edges** so a privacy/secret review
cannot be skipped. The data is operational (status, timestamps, check
names) — there is no service *content* and no end-user PII in the
monitored payloads. The two sensitive edges are the **bot token** (a
secret) and the **destination chat id** (the owner's Telegram id).

It does **not** cover component boundaries (see `03-component.md`).

## Diagram

```mermaid
flowchart LR
  kuma["Uptime Kuma"] -->|"active probe (HTTPS via Caddy)"| svc["Pi services — n8n, Caddy"]
  svc -.->|"response → derived up/down"| kuma
  timer["Pi 5 timer"] -->|"heartbeat: check id + timestamp"| hc["Healthchecks.io"]
  kuma -.->|"liveness ping + Secret: ping URL (#344)"| hc

  kuma -->|"alert: service name, status, time"| bot["bb-infra-alerts bot"]
  hc -.->|"webhook payload + Secret: bot token"| bot
  bot -.->|"PII: chat_id (owner Telegram id)"| phone(("Owner phone"))
```

## Notes

- **Fault-only**: the Healthchecks.io webhook fires on the *down* event
  only. Uptime Kuma sends DOWN and one recovery message per incident
  (not suppressible, the worst case accepted in ADR 0004); formats in
  `services/uptime-kuma/README.md`. No heartbeat / "all good" messages.
- **Secret edge** (`hc -.-> bot`): the webhook URL embeds the Telegram
  **bot token**. It lives in the Healthchecks.io integration config and
  the password manager — never in git. Rotating it = re-issue via
  BotFather + update the webhook.
- **Secret edge** (`kuma -.-> hc`): Kuma's liveness ping URL
  (`bb-homelab/uptime-kuma-alive`, #344) is a bearer secret: anyone holding it can
  fake pings. It lives in the Kuma database and the password manager —
  never in git.
- **PII edge** (`bot -.-> phone`): the only quasi-personal datum is the
  destination `chat_id` (the owner's Telegram id). No other PII transits.
- **What does NOT flow off-site**: service contents, logs, n8n data —
  none of it. Healthchecks.io receives a bare ping; Telegram receives a
  short status string. Minimal-disclosure by construction.
