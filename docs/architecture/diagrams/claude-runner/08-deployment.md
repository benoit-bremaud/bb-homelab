# dep — Claude Code Remote Control — sessions distantes sur le Pi (prod)

> **Fonctionnalité** : issue #339 — sessions Claude Code exécutées sur le Pi
> **ADR liés** : ADR 0015 (Remote Control sous un utilisateur systemd dédié)
> **Décisions capturées** : utilisateur `claude-runner`, unité systemd
> durcie, sorties par tinyproxy vers les hôtes d'Anthropic seulement,
> dossier bac à sable, connexion claude.ai du propriétaire

## Contexte

Le propriétaire pilote une session depuis claude.ai (web, mobile ou
bureau) ; le service du Pi la relaie et l'exécute localement. Aucune
connexion n'entre sur le Pi.

## Diagramme

```mermaid
flowchart TB
  owner["«device» Poste ou téléphone du propriétaire (claude.ai)"]
  api["«node» api.anthropic.com, claude.ai, platform.claude.com :443"]

  subgraph pi5 ["«device» Raspberry Pi 5"]
    subgraph unit ["«executionEnvironment» claude-runner.service (uid claude-runner, IPAddressAllow=localhost)"]
      server["«artifact» claude remote-control --name bb-homelab"]
      session["«artifact» session Claude Code (processus fils)"]
    end
    nft["«artifact» table nftables inet claude_runner (UID claude-runner : 127.0.0.1:8888 seul)"]
    proxy["«artifact» tinyproxy 127.0.0.1:8888 (CONNECT 443, liste blanche)"]
    local["«artifact» services en boucle locale (n8n :5678, HA, Caddy…)"]
    work["«artifact» /srv/claude-runner/work (bac à sable)"]
    creds["«artifact» ~/.claude/.credentials.json (connexion claude.ai, 0600)"]
    cron["«artifact» cron de surveillance (actif et sans redémarrage)"]
    subgraph hidden ["masqués pour l'unité"]
      appdata["/mnt/appdata, /home, socket Docker"]
    end
  end

  owner -->|"HTTPS"| api
  server -->|"HTTPS via proxy"| proxy
  session -->|"inférence via proxy"| proxy
  proxy -->|"HTTPS :443"| api
  server -->|"lance"| session
  session -->|"lecture-écriture"| work
  creds -.->|"lu au démarrage"| server
  cron -.->|"état"| unit
  session -.-x|"refusé"| appdata
  session -.-x|"refusé par nft"| local
  nft -.->|"filtre"| unit
```

## Notes

- **Sens des flux** : tout part du Pi. Anthropic ne se connecte jamais
  au réseau local.
- **Sorties** : `IPAddressDeny=any` sauf `localhost` s'applique dans le
  noyau à tout le groupe de contrôle de l'unité ; la table nftables
  réduit la boucle locale au port 8888 ; tinyproxy est le seul chemin
  vers l'extérieur.
- **git** : aucun jeton ni dépôt dans cette étape.
- **Surveillance** : une tâche cron vérifie que l'unité est active et
  n'a pas redémarré, puis pousse vers un moniteur Push d'Uptime Kuma.
