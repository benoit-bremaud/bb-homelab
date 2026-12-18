# dep — Runner Claude Code — sessions distantes sur le Pi (prod)

> **Fonctionnalité** : issue #339 — runner Claude Code auto-hébergé
> **ADR liés** : ADR 0015 (runner sous un utilisateur systemd dédié)
> **Décisions capturées** : utilisateur `claude-runner`, unité systemd
> durcie, sorties par tinyproxy vers `api.anthropic.com:443` seulement,
> proxy git d'Anthropic, `/healthz` sur `127.0.0.1:8089`

## Contexte

Le propriétaire lance une session depuis claude.ai (web, mobile ou
bureau) ; le runner du Pi la prend en interrogeant l'API d'Anthropic et
l'exécute localement. Aucune connexion n'entre sur le Pi.

## Diagramme

```mermaid
flowchart TB
  owner["«device» Poste ou téléphone du propriétaire (claude.ai)"]
  api["«node» api.anthropic.com:443 (contrôle, inférence, proxy git)"]
  gh["«node» github.com"]

  subgraph pi5 ["«device» Raspberry Pi 5"]
    subgraph unit ["«executionEnvironment» claude-runner.service (uid claude-runner, IPAddressAllow=localhost)"]
      runner["«artifact» claude self-hosted-runner"]
      session["«artifact» session Claude Code (processus fils)"]
    end
    nft["«artifact» table nftables inet claude_runner (UID claude-runner : 127.0.0.1:8888 seul)"]
    proxy["«artifact» tinyproxy 127.0.0.1:8888 (CONNECT 443, liste blanche)"]
    local["«artifact» services en boucle locale (n8n :5678, HA, Caddy…)"]
    work["«artifact» /srv/claude-runner/work (clones, état des sessions)"]
    secret["«artifact» /etc/claude/environment-secret (root 0600)"]
    cron["«artifact» cron de surveillance"]
    subgraph hidden ["masqués pour l'unité"]
      appdata["/mnt/appdata, /home, socket Docker"]
    end
  end

  owner -->|"HTTPS"| api
  runner -->|"poll HTTPS via proxy"| proxy
  session -->|"inférence, SSE, git en WebSocket via proxy"| proxy
  proxy -->|"HTTPS :443"| api
  api -->|"jeton OAuth GitHub du propriétaire"| gh
  runner -->|"lance"| session
  session -->|"lecture-écriture"| work
  secret -.->|"LoadCredential"| runner
  cron -->|"GET 127.0.0.1:8089/healthz"| runner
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
- **git** : le proxy git d'Anthropic transporte le trafic github.com ;
  aucun jeton git sur le Pi. Forgejo n'est pas joignable.
- **Surveillance** : Uptime Kuma (Docker) ne joint pas `127.0.0.1` de
  l'hôte ; une tâche cron lit `/healthz` et pousse vers un moniteur
  Push.
