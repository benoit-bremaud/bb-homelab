# ADR 0015 — Claude Code Remote Control sur le Pi sous un utilisateur systemd dédié

- **Status**: Accepted (hosting on the Pi and decision 6 superseded by [ADR 0018](0018-claude-runner-vm-on-lenovo.md) once the move to the VM is done)
- **Date**: 2026-12-21

## Context

Le propriétaire veut lancer des sessions Claude Code depuis le web, le
mobile ou le bureau et les faire exécuter sur le Pi 5 (issue #339).

Le premier choix était le runner d'environnement auto-hébergé
(`claude self-hosted-runner`). Il demande un plan Team ou Enterprise ;
l'abonnement du propriétaire est un plan individuel Ultra, qui ne le
propose pas. Le choix s'est reporté sur **Remote Control**
(`claude remote-control`), disponible sur ce plan.

Faits relevés dans la documentation officielle le 2026-12-21 :

- La session tourne sur la machine ; le web et le mobile n'en sont que
  la fenêtre. Seules des requêtes HTTPS sortantes, aucun port entrant.
- Connexion claude.ai obligatoire (ni clé d'API ni jeton
  `setup-token`). Sous Linux, le jeton vit dans
  `~/.claude/.credentials.json` en `0600`.
- Le dossier doit être approuvé d'avance : sans terminal, la commande
  sort sur `Workspace not trusted`. Le fonctionnement sous systemd sans
  terminal n'est pas documenté (la documentation cite `tmux`).
- Mode serveur : un dossier, `--capacity` sessions ; arrêt après
  environ 10 min sans réseau.
- Hôtes cités : `api.anthropic.com`, `claude.ai`,
  `platform.claude.com`. `HTTPS_PROXY` est respecté par Claude Code.
- Les sessions n'apparaissent que dans le compte du propriétaire.
- Claude Code demande 4 Gio de mémoire ; le Pi n'en avait que 2,2 Gio
  disponibles le 2026-12-18.

Contraintes fixées par le propriétaire :

- le service ne lit aucun secret des autres services (Forgejo, n8n,
  Penpot, Vaultwarden…) ;
- les sorties réseau se limitent aux hôtes d'Anthropic ;
- aucun dépôt employeur (`~/Documents/01_work`) sur le Pi sans l'accord
  de l'employeur.

## Decision

1. **Isolement : un utilisateur Unix dédié `claude-runner` sous une
   unité systemd durcie** (option A).

   | Critère (poids) | A. Utilisateur + systemd | B. Conteneur durci |
   | --- | --- | --- |
   | Isolement (40) | 4 | 5 |
   | Simplicité (30) | 4 | 2 |
   | Ressources du Pi (30) | 5 | 4 |
   | **Total /500** | **430** | **380** |

   Sensibilité : B ne passe devant que si l'isolement pèse plus de 60.

   L'unité applique `ProtectSystem=strict`, `ProtectHome=yes`,
   `PrivateTmp=yes`, `NoNewPrivileges=yes`, `ReadWritePaths` limité à
   `/srv/claude-runner` (le reste de `/srv` masqué par un tmpfs),
   `InaccessiblePaths` sur `/mnt`, Docker, containerd et Tailscale,
   `ProtectProc=invisible`, `MemoryMax`, `TasksMax`,
   `KillMode=control-group` et `TimeoutStopSec=90`. L'utilisateur
   n'appartient ni au groupe `docker` ni à `sudo`.

2. **Sorties réseau : proxy local à liste blanche de domaines**
   (option E1).

   | Critère (poids) | E1. `IPAddressAllow=localhost` + proxy local | E2. nftables par UID + jeu d'IP | E3. Aucun filtre |
   | --- | --- | --- | --- |
   | Application (40) | 5 | 4 | 0 |
   | Robustesse (35) | 4 | 2 | 5 |
   | Simplicité (25) | 3 | 2 | 5 |
   | **Total /500** | **415** | **280** | **300** |

   Sensibilité : E1 reste en tête tant que l'application pèse au moins
   23.

   L'unité porte `IPAddressDeny=any` et `IPAddressAllow=localhost` : le
   noyau bloque toute sortie directe du groupe de contrôle, sessions
   filles comprises. Le seul chemin vers l'extérieur est tinyproxy sur
   `127.0.0.1:8888`, en tunnel `CONNECT` vers le port 443 seulement, avec
   une liste blanche réduite à `api.anthropic.com`, `claude.ai` et
   `platform.claude.com`.

   `localhost` ouvre toute la boucle locale (n8n, Home Assistant,
   Caddy…) : une table nftables propre (`inet claude_runner`) limite
   l'UID `claude-runner` au port 8888 de `127.0.0.1`, et le service ne
   démarre pas sans elle. Cette règle vise un port local fixe, pas un
   jeu d'IP publiques : l'objection faite à E2 ne s'applique pas.

3. **Dossier de travail : un bac à sable vide**,
   `/srv/claude-runner/work` (option B).

   | Critère (poids) | A. Clone de `bb-homelab` | B. Bac à sable vide | C. Plusieurs dépôts |
   | --- | --- | --- | --- |
   | Utilité (40) | 4 | 2 | 5 |
   | Risque (35) | 3 | 5 | 2 |
   | Simplicité (25) | 4 | 5 | 2 |
   | **Total /500** | **365** | **380** | **320** |

   Sensibilité : B reste en tête tant que l'utilité pèse moins d'environ
   44. Aucun jeton git sur le Pi ; ajouter un dépôt et son accès en
   écriture relève d'une décision séparée.

4. **Connexion** : le compte claude.ai du propriétaire, connecté une
   fois à la main sous `claude-runner`. Le dossier de travail est
   approuvé au même moment.

5. **Version épinglée** : `install-claude.sh` installe un binaire signé
   et vérifié ; `DISABLE_AUTOUPDATER=1` empêche toute mise à jour par le
   service lui-même.

6. **Mémoire** : une session à la fois (`--capacity 1`), plafonnée à
   2 Gio (`MemoryMax=2G`, `OOMPolicy=continue`).

## Consequences

**Positive:**

- Les secrets des autres services (fichiers `.env` en `0600` de
  l'utilisateur d'administration, `/mnt/appdata`, socket Docker)
  restent hors de portée : autre UID, et chemins masqués par systemd.
- Le filtrage des sorties s'applique dans le noyau à tout le groupe de
  contrôle : une session qui ignore `HTTPS_PROXY` n'a pas de route.
- Aucun abonnement de plus ; pas d'image à construire ni à scanner.

**Negative:**

- Noyau et système de fichiers partagés avec l'hôte : l'isolement est
  plus faible qu'un conteneur.
- Le jeton de connexion claude.ai est lisible par les sessions (même
  UID). Il donne accès au compte entier, pas à un seul environnement,
  y compris aux autres machines Remote Control du propriétaire (*non
  vérifié*). Le filtre de sortie ne l'empêche pas de sortir :
  `api.anthropic.com` et `claude.ai` servent tous les clients. Règle :
  pas de Remote Control sur une machine qui porte des dépôts employeur
  tant que ce jeton vit sur le Pi. Le chemin de révocation du jeton
  n'est pas documenté.
- Le fonctionnement sous systemd sans terminal n'est pas documenté. Il
  marche sur le Pi en 2.1.345 (2026-12-21) ; une version future pourrait
  le casser.
- Les connecteurs claude.ai (serveurs MCP distants) ne passent pas le
  filtre de sortie : les sessions n'y ont pas accès.
- Un service de plus (tinyproxy) à maintenir ; une coupure du proxy
  coupe le service.
- Aucun dépôt dans cette première étape : les sessions ne poussent rien.
- Plafond à 2 Gio au lieu des 4 Gio demandés : les tâches légères
  passent ; un gros build peut être tué par le plafond, qui protège les
  autres services.
- `HOME` (`/srv/claude-runner`) persiste entre sessions : une session
  peut y laisser `~/.gitconfig`, `~/.claude.json` (serveurs MCP) ou
  `~/.claude/settings.json` (hooks) pour les suivantes. Risque accepté :
  un seul utilisateur, une session à la fois ; Claude Code doit pouvoir
  écrire son état dans `~/.claude`.
- Le transcript des sessions est stocké chez Anthropic.
- La surveillance ne voit qu'un service actif et sans redémarrage ;
  un serveur hors ligne se signale par son redémarrage au bout de
  10 min.

## Alternatives considered

- **Runner d'environnement auto-hébergé** (`claude self-hosted-runner`) :
  clé d'environnement à portée réduite, proxy git pour GitHub, mais
  réservé aux plans Team et Enterprise.
- **B. Conteneur durci (380)** : meilleur isolement, mais une image
  arm64 à construire, Hadolint et Trivy à brancher, des exceptions CVE à
  suivre.
- **E2. nftables par UID (280)** : filtrage par IP fragile quand les
  adresses CDN changent, et trop large sur une IP partagée.
- **E3. Aucun filtre (300)** : ne respecte pas la contrainte de
  sortie.

## Refs

- Issue #339
- [services/claude-runner/README.md](../../services/claude-runner/README.md)
  — installation et exploitation
- [Diagramme de déploiement](../architecture/diagrams/claude-runner/08-deployment.md)
- [ADR 0007](0007-docker-published-ports-binding.md) — liaison des ports
- Documentation : <https://code.claude.com/docs/en/remote-control>
