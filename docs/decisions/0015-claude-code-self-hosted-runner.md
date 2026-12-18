# ADR 0015 — Runner Claude Code auto-hébergé sous un utilisateur systemd dédié

- **Status**: Accepted
- **Date**: 2026-12-18

## Context

Le propriétaire veut lancer des sessions Claude Code depuis le web, le
mobile ou le bureau et les faire exécuter sur le Pi 5 (issue #339).
Claude Code fournit pour cela un runner d'environnement auto-hébergé
(`claude self-hosted-runner`, bêta publique, plans Team et Enterprise).
Le runner ne reçoit aucune connexion entrante : il interroge
`api.anthropic.com` en HTTPS, clone les dépôts lui-même et lance une
session Claude Code par tâche.

Faits relevés dans la documentation officielle le 2026-12-18 :

- Le runner tourne sous l'utilisateur qui le lance ; les sessions
  partagent son UID. La documentation ne décrit aucun bac à sable
  système : l'isolement revient à l'opérateur.
- Les sessions exécutent du code choisi par le modèle et peuvent lire
  tout ce que leur UID peut lire, identifiants git compris.
- Le premier propriétaire de session verrouille le runner ; tout membre
  de l'organisation peut envoyer une session vers l'environnement.
- Seuls github.com et GitHub Enterprise sont clonés depuis le sélecteur
  d'environnement ; un autre hôte git (Forgejo) n'est utilisable que
  depuis une session lancée en terminal.
- Une session est dimensionnée à 4 Gio de mémoire ; l'arrêt propre
  demande jusqu'à 80 s environ.
- La clé d'environnement expire au bout de 365 jours ; quiconque la
  détient peut prendre les sessions en attente.
- Linux arm64 n'est pas cité explicitement.

Contraintes fixées par le propriétaire :

- le runner ne lit aucun secret des autres services (Forgejo, n8n,
  Penpot, Vaultwarden…) ;
- les sorties réseau se limitent à `api.anthropic.com:443` et aux hôtes
  git (avec le proxy git retenu au point 3, `api.anthropic.com` seul) ;
- aucun dépôt employeur (`~/Documents/01_work`) sur ce runner sans
  l'accord de l'employeur.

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
   `InaccessiblePaths` sur `/mnt`, `/etc/claude`, Docker, containerd et
   Tailscale, `ProtectProc=invisible`, `MemoryMax`, `TasksMax`,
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

   L'unité du runner porte `IPAddressDeny=any` et
   `IPAddressAllow=localhost` : le noyau bloque toute sortie directe du
   groupe de contrôle, sessions filles comprises. Le seul chemin vers
   l'extérieur est tinyproxy sur `127.0.0.1:8888`, en tunnel `CONNECT`
   vers le port 443 seulement, avec une liste blanche réduite à
   `api.anthropic.com`.

   `localhost` ouvre toute la boucle locale (n8n, Home Assistant,
   Caddy…) : une table nftables propre (`inet claude_runner`) limite
   l'UID `claude-runner` au port 8888 de `127.0.0.1`, et le runner ne
   démarre pas sans elle. Cette règle vise un port local fixe, pas un
   jeu d'IP publiques : l'objection faite à E2 ne s'applique pas.

3. **Accès git : proxy git d'Anthropic** (`--use-anthropic-git-proxy`,
   option G1).

   | Critère (poids) | G1. Proxy git d'Anthropic | G2. Jeton à grain fin | G3. Clé de déploiement par dépôt |
   | --- | --- | --- | --- |
   | Secret exposé sur le Pi (35) | 5 | 2 | 2 |
   | Limitation de portée (25) | 3 | 5 | 5 |
   | Exploitation (25) | 4 | 4 | 2 |
   | Accord avec le filtre de sortie (15) | 5 | 4 | 2 |
   | **Total /500** | **425** | **355** | **275** |

   Sensibilité : G2 ne passe devant que si la portée pèse environ 1,9
   fois l'exposition.

   git passe en WebSocket vers `api.anthropic.com` avec le jeton OAuth
   GitHub qu'Anthropic détient pour le propriétaire : aucun jeton git
   n'est stocké sur le Pi, où les sessions pourraient le lire. Limites :
   github.com seulement, push de branches seulement (ni tag ni
   suppression). Aucun dépôt employeur.

4. **Exposition** : `/healthz` et `/metrics` écoutent sur
   `127.0.0.1:8089` seulement (`--health-host 127.0.0.1` ; le port 8080
   est pris par Z2M).

5. **Verrouillage du compte** : `--lock-to-account` sur le compte du
   propriétaire, même s'il est seul dans l'organisation, et
   `--confine-repo-settings enforce`.

6. **Clé d'environnement** : `/etc/claude/environment-secret` en
   `root:root 0600`, remise au seul service par `LoadCredential`.

## Consequences

**Positive:**

- Les secrets des autres services (fichiers `.env` en `0600` de
  l'utilisateur d'administration, `/mnt/appdata`, socket Docker)
  restent hors de portée : autre UID, et chemins masqués par systemd.
- Le filtrage des sorties s'applique dans le noyau à tout le groupe de
  contrôle : une session qui ignore `HTTPS_PROXY` n'a pas de route.
- Pas d'image à construire ni à scanner ; mise à jour par
  remplacement du binaire.

**Negative:**

- Noyau et système de fichiers partagés avec l'hôte : l'isolement est
  plus faible qu'un conteneur ; une faille du noyau ou un fichier
  lisible par tous suffit.
- Un service de plus (tinyproxy) à maintenir ; une coupure du proxy
  coupe le runner.
- Forgejo n'est pas joignable : le sélecteur ne clone que depuis
  GitHub, le proxy git ne sert pas les autres hôtes, et la liste
  blanche exclut le tailnet. L'ouvrir (`--git-ssh-rewrite`, session
  lancée en terminal, clé SSH lisible par les sessions) relève d'une
  décision séparée.
- La documentation recommande un conteneur éphémère par session ; ici
  le répertoire de travail persiste entre sessions.
- Un Pi 5 ne porte qu'une session à la fois (`--capacity 1`), plafonnée
  à 2 Gio au lieu des 4 Gio de la documentation : le 2026-12-18, le Pi
  n'avait que 2,2 Gio disponibles. Les tâches légères passent ; un gros
  build peut être tué par le plafond, qui protège les autres services.
- Les sessions partagent l'UID du runner : elles peuvent lire la copie
  de la clé d'environnement que systemd remet au service. Le filtre de
  sortie ne l'empêche pas de sortir : voir le point suivant.
- Le filtre de sortie n'empêche pas toute fuite : `api.anthropic.com`
  sert tous les clients (une clé d'API tierce y dépose des données), et
  le proxy git pousse vers tout dépôt où le jeton OAuth du propriétaire
  peut écrire, dépôts publics compris.
- `HOME` (`/srv/claude-runner`) persiste entre sessions : une session
  peut y laisser `~/.gitconfig`, `~/.claude.json` (serveurs MCP) ou
  `~/.claude/settings.json` (hooks) pour les suivantes. Risque accepté :
  un seul utilisateur, une session à la fois ; Claude Code doit pouvoir
  écrire son état dans `~/.claude`, qui ne peut donc pas être verrouillé.
- Le proxy git dépend d'Anthropic et du jeton OAuth GitHub du
  propriétaire, dont la portée par session n'est pas documentée.

## Alternatives considered

- **B. Conteneur durci (380)** : meilleur isolement, mais une image
  arm64 à construire (le Dockerfile officiel vise x64), Hadolint et
  Trivy à brancher, des exceptions CVE à suivre.
- **E2. nftables par UID (280)** : filtrage par IP fragile quand les
  adresses CDN changent, et trop large sur une IP partagée.
- **E3. Aucun filtre (300)** : ne respecte pas la contrainte de
  sortie.
- **Conteneur éphémère par session (orchestrateur)** : recommandé par
  la documentation pour les flottes ; disproportionné pour un Pi et un
  seul utilisateur.

## Refs

- Issue #339
- [services/claude-runner/README.md](../../services/claude-runner/README.md)
  — installation et exploitation
- [Diagramme de déploiement](../architecture/diagrams/claude-runner/08-deployment.md)
- [ADR 0007](0007-docker-published-ports-binding.md) — liaison des ports
- Documentation : <https://code.claude.com/docs/en/self-hosted-environments.md>
