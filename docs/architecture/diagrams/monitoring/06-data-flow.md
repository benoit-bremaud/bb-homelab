# Data-flow diagram — monitoring — what flows and what is sensitive

> **Feature**: issue #44 — monitoring Stack B
> **Related ADRs**: ADR 0004 (monitoring architecture), ADR 0015 (ntfy)
> **Decisions captured**: fault-only alerting + ntfy for tailnet emitters,
> Telegram bot as the external channel

## Context

This diagram tracks **what data moves where** across the monitoring
layers, and flags the **sensitive edges** so a privacy/secret review
cannot be skipped. The data is operational (status, timestamps, check
names) — there is no service *content* and no end-user PII in the
monitored payloads. The sensitive edges are the **bot token** (a
secret), the **destination chat id** (the owner's Telegram id) and the
**ntfy publish token** (a secret).

It does **not** cover component boundaries (see `03-component.md`).

## Diagram

```mermaid
flowchart LR
  kuma["Uptime Kuma"] -->|"active probe (HTTPS via Caddy)"| svc["Pi services — n8n, Caddy"]
  svc -.->|"response → derived up/down"| kuma
  timer["Pi 5 timer"] -->|"heartbeat: check id + timestamp"| hc["Healthchecks.io"]

  kuma -->|"alert + Secret: ntfy token"| ntfy["ntfy (Pi)"]
  ntfy -.->|"tailnet only: topic, title, message"| phone(("Owner phone"))
  kuma -->|"ntfy monitor alert"| bot["bb-infra-alerts bot"]
  hc -.->|"webhook payload + Secret: bot token"| bot
  bot -.->|"PII: chat_id (owner Telegram id)"| phone
```

## Notes

- **Fault-only**: edges into `bot` only fire on a *down* transition
  (Healthchecks.io webhook configured for the down event; Uptime Kuma
  on DOWN). No "recovered" / heartbeat messages by design — "no news is
  good news" (ADR 0004).
- **Secret edge** (`hc -.-> bot`): the webhook URL embeds the Telegram
  **bot token**. It lives in the Healthchecks.io integration config and
  the password manager — never in git. Rotating it = re-issue via
  BotFather + update the webhook.
- **Secret edge** (`kuma -> ntfy`): the `notifier` token lives in the
  Kuma notification, the password manager, `~/.config/bb-homelab/ntfy-token`
  on publishing machines and `user.db` (hence its backup). Rotation:
  services/ntfy/README.md, #340.
- **PII edge** (`bot -.-> phone`): the only quasi-personal datum is the
  destination `chat_id` (the owner's Telegram id). No other PII transits.
- **What does NOT flow off-site**: service contents, logs, n8n data —
  none of it. Healthchecks.io receives a bare ping; Telegram receives a
  short status string; ntfy traffic never leaves the tailnet. Minimal-disclosure by construction.
