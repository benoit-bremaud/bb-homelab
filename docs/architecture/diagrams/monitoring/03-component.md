# Component diagram — monitoring — layered active + passive

> **Feature**: issue #44 — monitoring Stack B
> **Related ADRs**: ADR 0004 (monitoring architecture), ADR 0002 (Caddy),
> ADR 0015 (ntfy alert channel)
> **Decisions captured**: the 3 monitoring layers + two alert channels
> (ntfy for tailnet emitters, Telegram as the external channel)

## Context

This diagram shows the **structural boundaries** of the monitoring
setup: which component runs where, and the dependencies between them.
It deliberately makes the **egress points** explicit — the only paths
that leave the home site are the heartbeat to Healthchecks.io and the
Telegram alerts. ntfy alerts stay inside the tailnet (ADR 0015).

It does **not** cover timing/ordering (see `06-data-flow.md` for what
flows) nor the decommissioned laptop watchers (`wan-monitor`,
`n8n-watchdog`) which are removed per ADR 0004.

## Diagram

```mermaid
flowchart LR
  user(("You — phone: ntfy + Telegram apps"))

  subgraph home ["Home site — shared mains"]
    subgraph pi5 ["Pi 5 — always-on host"]
      kuma["Uptime Kuma — active prober"]
      n8n["n8n"]
      caddy["Caddy"]
      hcping["hc-ping job — systemd timer"]
      ntfy["ntfy — push server (ADR 0015)"]
      kuma -->|"HTTPS via Caddy (ADR 0009)"| caddy
      caddy --> n8n
      caddy --> ntfy
      kuma -->|"notify on DOWN"| ntfy
    end
    subgraph pi3 ["Pi 3 — planned"]
      xwatch["cross-watch prober"]
    end
    xwatch -.->|"planned"| pi5
  end

  subgraph offsite ["Off-site SaaS"]
    hc["Healthchecks.io — dead-man's-switch"]
  end

  subgraph tg ["Telegram"]
    bot["bb-infra-alerts bot"]
  end

  hcping -->|"heartbeat every N min"| hc
  kuma -->|"ntfy monitor DOWN only"| bot
  hc -->|"webhook: down only"| bot
  bot --> user
  ntfy -->|"tailnet, port 2586"| user
```

## Notes

- **Single egress for the dead-man's-switch**: only `hc-ping job → hc`
  leaves the site as an outbound heartbeat. If the Pi, mains, or WAN
  dies, that heartbeat stops and Healthchecks.io alerts from off-site —
  the whole point of layer 2 (ADR 0004).
- **Two alert sinks** (ADR 0015, superseding the single bot of
  ADR 0004): tailnet emitters notify through ntfy; the off-site
  dead-man's-switch and the monitor that watches ntfy itself keep the
  `bb-infra-alerts` bot, so a dead ntfy is still reported. Emitters move
  to ntfy one by one; until then they still use the bot.
- **Pi 3 is dashed/planned**: it watches the Pi 5 for *isolated*
  failures only; same-mains means a power cut is common-cause and is
  covered by layer 2, not by the cross-watch.
- **Decommissioned** (not drawn): laptop `wan-monitor` and
  `n8n-watchdog` — laptop sleep made their signal misleading.
- Anti-pattern this makes visible: hosting Healthchecks.io *inside*
  `home` would create a same-box egress with no off-site observer — the
  watcher paradox.
