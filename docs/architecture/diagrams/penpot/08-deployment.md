# dep — Penpot — outil de design sur le tailnet (prod)

> **Fonctionnalité** : issue #255 — auto-héberger Penpot sur le homelab
> **ADR liés** : ADR 0009 (un réseau proxy par backend)
> **Décisions capturées** : Penpot 2.19.3 en 7 conteneurs, réseau de pile
> interne, web via Caddy sur `penpot.bb-homelab.local`, serveur MCP
> multi-utilisateur derrière le frontend, Mailpit réservé au PC
> d'administration, données sur `/mnt/appdata/penpot`

## Contexte

Penpot sert aux études de design des projets personnels et
professionnels : un seul compte, une équipe par projet, une clé MCP ;
les agents l'atteignent par le même site que le navigateur.

Ce diagramme montre où tournent les conteneurs, par quels chemins un
client les atteint et où vivent les données. Il ne redessine pas les
autres backends (voir
[`network-isolation/08-deployment.md`](../network-isolation/08-deployment.md)).

## Diagramme

```mermaid
flowchart TB
  client["«device» Poste du tailnet (navigateur, agent MCP)"]
  adminpc["«device» PC d'administration (100.67.85.126)"]
  lan["«device» Machine hors tailnet"]

  subgraph pi5 ["«device» Raspberry Pi 5"]
    subgraph docker ["«executionEnvironment» Docker"]
      subgraph edge ["edge (bridge, route par défaut de Caddy)"]
        caddy["«artifact» caddy"]
      end
      subgraph netpp ["bb-homelab-proxy-penpot"]
        fe["«artifact» penpotapp/frontend (nginx, uid 1001)"]
        mp["«artifact» axllent/mailpit"]
      end
      subgraph stack ["réseau interne de la pile (sans sortie)"]
        be["«artifact» penpotapp/backend (JVM)"]
        ex["«artifact» penpotapp/exporter (Chromium)"]
        mcp["«artifact» penpotapp/mcp --multi-user"]
        pg["«artifact» postgres:15.20"]
        vk["«artifact» valkey:8.1.11"]
      end
    end
    subgraph hdd ["«device» HDD /mnt/appdata"]
      data["«artifact» penpot/postgres, penpot/assets"]
    end
    backup["«artifact» ~/backups/penpot/*.tar.gz (7 archives)"]
  end

  client -->|"HTTPS :443 penpot.bb-homelab.local"| caddy
  adminpc -->|"HTTPS :443 /mailpit/"| caddy
  lan -.->|"refusé : 443 hors tailnet"| pi5
  caddy -->|"HTTP :8080"| fe
  caddy -->|"HTTP :8025 /mailpit/"| mp
  fe -->|"/api, /ws"| be
  fe -->|"/mcp/stream, /mcp/ws (?userToken=)"| mcp
  ex -->|"rendu via http://penpot-frontend:8080"| fe
  be -->|"SMTP :1025"| mp
  be --> pg
  be --> vk
  ex --> vk
  pg -->|"montage bind"| data
  be -->|"montage bind (lecture-écriture)"| data
  be -.->|"03:40 backup.sh (pg_dump + assets)"| backup
```

Légende : le frontend et Mailpit sont aussi sur le réseau interne de la
pile ; Mermaid ne permet pas de dessiner un nœud dans plusieurs
sous-graphes, l'appartenance est donc portée par les arêtes.

## Notes

- **Un seul chemin d'entrée** : Caddy (`tls internal`, filtre
  `tailnet_only`, seul `/readyz` reste ouvert pour Uptime Kuma). Aucun port
  publié.
- **Mailpit** : sans connexion et porteur des liens de réinitialisation,
  il n'est servi qu'au PC d'administration ; les autres reçoivent une 404.
- **Sans sortie** : le réseau de la pile est `internal` ; seuls le
  frontend et Mailpit touchent un réseau non interne, celui partagé avec
  Caddy.
- **Clé MCP dans l'URL** : le site Caddy n'a pas de journal d'accès ; le
  journal du frontend la contient et se lit filtré (README).
- **Données** : `create_host_path: false` empêche un démarrage sur la
  carte SD si le HDD n'est pas monté.
