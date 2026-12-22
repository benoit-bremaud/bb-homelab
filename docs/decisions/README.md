# Architectural Decision Records (ADRs)

Lightweight log of architectural choices that have more than one
defensible answer. Each ADR captures the context, the decision, and the
consequences — so that future-us (or anyone reading the repo) can
understand *why* a choice was made, not just what was implemented.

Format: `<NNNN>-<slug>.md`. Number monotonically. Never delete; if a
decision is reversed, write a new ADR that supersedes the previous one.

## Index

- [0001 — DIP layering applied to infrastructure](0001-dip-layering.md)
- [0002 — Caddy as the internal reverse proxy](0002-caddy-reverse-proxy.md)
- [0003 — Jellyfin as the media server](0003-jellyfin-media-server.md)
- [0004 — Monitoring architecture: layered active + passive](0004-monitoring-architecture.md)
- [0005 — Vaultwarden as the self-hosted password vault](0005-vaultwarden-deployment.md)
- [0006 — Homepage as the landing dashboard](0006-homepage-dashboard.md)
- [0007 — Docker-published ports bound to loopback and the tailnet](0007-docker-published-ports-binding.md)
- [0008 — Docker storage on the appdata disk](0008-docker-storage-on-appdata-disk.md)
- [0009 — One proxy network per backend](0009-per-backend-proxy-networks.md)
- [0010 — Immich as the source of phone screenshots](0010-immich-screenshot-source.md)
- [0011 — Forgejo as the self-hosted git forge](0011-forgejo-git-forge.md)
- [0012 — Named Cloudflare tunnel for n8n](0012-n8n-named-cloudflare-tunnel.md)
- [0013 — Forgejo Actions as a mirror of the `just` recipes](0013-forgejo-actions-mirror-just-check.md)
- [0014 — Role of Forgejo against GitHub](0014-forgejo-role-against-github.md)
- [0015 — Claude Code Remote Control under a dedicated systemd user](0015-claude-code-remote-control.md)
- [0016 — Hardened CI baseline for Forgejo](0016-hardened-ci-baseline.md)
- [0017 — Forgejo runner registration and trust in jobs](0017-forgejo-runner-registration-and-job-trust.md)
- [0018 — Claude Code Remote Control in a VM on the Lenovo ST50 V2](0018-claude-runner-vm-on-lenovo.md)
