# ADR 0013 — Forgejo Actions comme miroir de `just check`

- **Status**: Accepted
- **Date**: 2026-12-18

## Context

L'ADR 0011 (décision 5) interdit tout runner Forgejo Actions : les
contrôles restent locaux. Cette règle a une faille : un contrôle local
se contourne en poussant depuis une autre machine ou avec
`--no-verify`.

Le 2026-11-22, le propriétaire a autorisé une exception pour les dépôts
hébergés sur Forgejo : la forge peut rejouer `just check` comme miroir
des contrôles locaux (benoit-bremaud/agents-skills#564). GitHub Actions
reste exclu.

Cet ADR fixe le cadre de ce miroir (issue #280, phase 1 de
l'epic #262) : ce qui tourne, où, et ce qui reste local. Il remplace
la décision 5 de l'ADR 0011 pour les dépôts qui adoptent le miroir.

Les choix ci-dessous ont été validés par le propriétaire le 2026-12-18.
Les matrices MCDA (poids /100, notes 0–5, total /500) sont résumées par
leurs totaux.

## Decision

1. **Forgejo Actions rejoue `just check`, rien d'autre.** Un job lance
   `mise install` puis `mise x -- just check`. Aucun contrôle n'existe
   seulement dans le YAML : on modifie la recette, pas le workflow.
   Un run rouge bloque la fusion ; un run vert ne l'autorise jamais à
   lui seul. La porte locale (`just gate`) reste la source de vérité.

2. **Invariants de sécurité.**
   - Aucun secret sur la forge (dépôt, organisation, utilisateur) et
     aucun `secrets.*` dans un workflow.
   - Les agents poussent et fusionnent avec un compte bot sans droits
     d'administration.
   - Journaux privés : `gitleaks --redact`, rétention courte, aucune
     donnée privée montée dans un job.
   - Aucun appel à une API payante.
   - SonarQube, le scan de termes privés, le déploiement et la
     publication d'images restent locaux (`just gate`, `just deploy`).
   - Déclencheurs : `pull_request` (contrôle requis, sans filtre
     `paths`), `schedule` hebdomadaire sur `main`, `workflow_dispatch`.
     Pas de `push` sur toutes les branches, pas de
     `pull_request_target`.

3. **Contrôles bloquants en pull request : socle et sécurité.**

   | Option | Total /500 |
   | --- | --- |
   | **A. Socle et sécurité** | **445** |
   | B. Socle seul | 410 |
   | C. Tout en pull request | 335 |

   - Secrets : gitleaks, garde contre les fichiers `.env`, les clés et
     les gros fichiers.
   - Linters : shellcheck, yamllint, hadolint, Biome ou ruff selon le
     dépôt, `docker compose config -q`, ansible-lint.
   - Documentation : markdownlint-cli2, `lychee --offline`, typos.
   - Conventions : commitlint, nom de branche.
   - Workflows : actionlint, zizmor.
   - Sécurité : Semgrep CE (règles locales), osv-scanner, Trivy
     (config et fichiers).
   - Dépôts applicatifs : tests et couverture ≥ 80 %.

4. **Documentation : socle et structure.**

   | Option | Total /500 |
   | --- | --- |
   | **A. Socle et structure** | **415** |
   | B. Socle seul | 400 |
   | C. Orthographe française bloquante | 355 |

   Deux contrôles scriptés s'ajoutent au socle : un README par service,
   et le format des ADR. L'orthographe française (cspell) tourne chaque
   semaine, sans bloquer.

5. **Run hebdomadaire : la dérive seule, non bloquant.**

   | Option | Total /500 |
   | --- | --- |
   | **A. Dérive seule** | **400** |
   | B. Dérive et hygiène | 390 |
   | C. Analyses lourdes | 335 |

   Liens externes (lychee en ligne), nouvelles vulnérabilités
   (osv-scanner, Trivy sur les images), cspell français.

6. **Alerte d'échec hebdomadaire : un timer systemd sur le Pi.**

   | Option | Total /500 |
   | --- | --- |
   | **A. Timer sur le Pi** | **440** |
   | B. Timer sur le PC | 370 |
   | C. Mailer Forgejo | 340 |

   Le timer lit le dernier run planifié par l'API Forgejo et pousse son
   état vers Uptime Kuma, qui alerte par Telegram.

7. **Hôte du runner : le HP ProBook maintenant, une VM Proxmox
   ensuite.**

   | Option | Total /500 |
   | --- | --- |
   | **A. ProBook dédié, puis VM Proxmox** | **395** |
   | B. Attendre Proxmox | 345 |
   | C. Conteneur sur le Pi | 320 |

   Le runner ne tourne jamais sur l'hôte de la forge : l'option C est
   interdite. La cible est une VM sur le Lenovo ST50 V2, installée par
   le même playbook.

   Quand Forgejo migrera à son tour sur le Lenovo, runner et forge
   partageront un hyperviseur : le runner reste dans une **VM dédiée,
   sur un bridge isolé, derrière le pare-feu Proxmox**.

   | Option | Total /500 |
   | --- | --- |
   | **A. VM dédiée, bridge isolé** | **415** |
   | B. Machine physique à demeure | 355 |
   | C. Conteneur LXC non privilégié | 350 |

   Sortie réseau : Internet et le port HTTPS de la forge, aucune autre
   route vers le LAN, la base ou les volumes de Forgejo.

8. **Moteur de conteneurs : un démon Docker dans la machine du
   runner.**

   | Option | Total /500 |
   | --- | --- |
   | **A. Docker dans la machine dédiée** | **410** |
   | B. Podman rootless | 380 |
   | C. Exécution `host` | 280 |

   Le socket Docker d'un autre hôte n'est jamais monté. Passer à Podman
   plus tard revient à changer un rôle Ansible.

9. **Installation par un playbook Ansible de ce dépôt** (#289). Le
   runner est enregistré au niveau du dépôt, jamais de l'instance. Le
   jeton d'enregistrement est saisi par le propriétaire et n'est jamais
   commité.

## Consequences

**Positive:**

- Un contrôle que personne ne contourne : une pull request sans
  `just check` vert ne fusionne pas, quelle que soit la machine.
- Une seule définition des contrôles : la recette `just check`, rejouée
  à l'identique en local et sur la forge.
- Aucun secret sur la forge : un workflow malveillant n'a rien à voler.
- La dérive (liens, vulnérabilités) est vue chaque semaine, avec une
  alerte qui arrive.

**Negative:**

- Une machine de plus à maintenir (ProBook, puis VM), avec son playbook
  et ses mises à jour.
- Prérequis par dépôt : un `justfile` et un `mise.toml` à la racine
  (#171 pour ce dépôt).
- Les workflows hérités sous `.github/workflows/` seraient exécutés par
  Forgejo dès qu'un runner est branché : à nettoyer avant (ADR 0014,
  #314).
- `FORGEJO__actions__ENABLED` passe à `true` dans
  `services/forgejo/docker-compose.yml` (#272).
- Forgejo Actions ressemble à GitHub Actions sans être compatible. À
  vérifier au premier run : `permissions` et `continue-on-error` au
  niveau du job sont ignorés, `upload-artifact@v4` échoue, pas de
  SARIF, zizmor sur `.forgejo/workflows/` non testé, référence extraite
  par `checkout` sur une pull request.
- Le timer d'alerte ajoute un service au Pi et un jeton de lecture de
  l'API Forgejo.
- Runner hors service : seul le propriétaire lève la protection de
  branche, fusionne, la rétablit et le consigne dans `PROJECT_LOG.md`.

## Alternatives considered

- **Rester sans runner** (ADR 0011, décision 5) : laisse la faille du
  contournement local.
- **Tout en pull request (335)** : runs longs, faux positifs bloquants
  (liens externes, nouvelles vulnérabilités sans rapport avec le
  changement).
- **Dérive et hygiène (390)** : TruffleHog sans vérification, jscpd,
  code mort ; ajoutables plus tard, dépôt par dépôt, dans
  `just nightly`.
- **Analyses lourdes (335)** : tests de mutation, Checkov, Grype et
  Syft ; coût trop élevé pour un seul utilisateur.
- **Conteneur LXC (350)** : noyau partagé avec l'hôte, option `nesting`
  requise pour Docker.
- **Podman rootless (380)** : meilleure isolation, compatibilité avec
  le runner non testée ; il passe devant si l'isolation pèse 45.
- **Exécution `host` (280)** : aucun cloisonnement entre les jobs.
- **Mailer Forgejo (340)** : pas de serveur de messagerie sur le
  homelab.
- **Outils écartés** : CodeQL et Scorecard (liés à GitHub), MegaLinter
  et Super-Linter (doublons des linters du socle, images lourdes),
  Vale, KICS, Dockle, Dive, detect-secrets (doublons).

## Refs

- Issues #280, #262 (epic), #272 (activation et runner), #289
  (playbook), #171 (`justfile`), #314 (workflows hérités)
- [ADR 0011](0011-forgejo-git-forge.md) — décision 5 remplacée par cet
  ADR
- [ADR 0014](0014-forgejo-role-against-github.md) — rôle de Forgejo
  face à GitHub
- benoit-bremaud/agents-skills#564 — règle du 2026-11-22
