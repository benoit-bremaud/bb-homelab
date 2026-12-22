# ADR 0013 — Forgejo Actions comme miroir des recettes `just`

- **Status**: Accepted (manual token entry of decision 9 superseded by [ADR 0017](0017-forgejo-runner-registration-and-job-trust.md))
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

1. **Une recette `just` par déclencheur, rien d'autre.** Un job lance
   `mise install` puis une seule recette : `mise x -- just check` en
   pull request, `mise x -- just weekly` pour le run hebdomadaire.
   Aucun contrôle n'existe seulement dans le YAML : on modifie la
   recette, pas le workflow. Un run rouge en pull request bloque la
   fusion ; le run hebdomadaire alerte sans bloquer. Un run vert
   n'autorise jamais la fusion à lui seul. La porte locale (`just gate`)
   reste la source de vérité.

   `just weekly` ne contient que la dérive de la décision 5. Elle se
   distingue de `just nightly`, qui regroupe localement des contrôles
   plus lourds (tests de mutation, scans dynamiques) que le runner ne
   doit pas lancer. Cet ADR élargit ainsi la règle du 2026-11-22, qui
   ne prévoyait que `just check`.

   | Option | Total /500 |
   | --- | --- |
   | **A. Une recette par déclencheur** | **410** |
   | B. Dérive en local seulement | 390 |
   | C. Étapes de dérive dans le YAML | 340 |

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
     dépôt, `docker compose config -q` par service (valeurs factices
     générées par la recette pour les variables requises et les
     `env_file`, dans une copie temporaire, sans jamais écrire ni
     écraser un `.env` existant), ansible-lint.
   - Documentation : markdownlint-cli2, `lychee --offline`, typos.
   - Conventions : commitlint, nom de branche.
   - Workflows : actionlint, zizmor.
   - Sécurité : Semgrep CE (règles locales), osv-scanner, Trivy
     (config et fichiers).
   - Dépôts applicatifs : tests et couverture ≥ 80 %.

   Cette liste est un menu : chaque dépôt n'active que ce qui le
   concerne (pas de Semgrep sans code applicatif, pas d'osv-scanner
   sans fichier de verrouillage). Trivy (config et fichiers) entre dans
   `just check` par cette décision ; Trivy sur les images reste dans
   `just gate`.

4. **Documentation : socle et structure.**

   | Option | Total /500 |
   | --- | --- |
   | **A. Socle et structure** | **415** |
   | B. Socle seul | 400 |
   | C. Orthographe française bloquante | 355 |

   Deux contrôles scriptés s'ajoutent au socle : un README par service,
   et le format des ADR. L'orthographe française (cspell) tourne chaque
   semaine dans `just weekly`, sans bloquer.

5. **Run hebdomadaire : la dérive seule, non bloquant.**

   | Option | Total /500 |
   | --- | --- |
   | **A. Dérive seule** | **400** |
   | B. Dérive et hygiène | 390 |
   | C. Analyses lourdes | 335 |

   La recette `just weekly` regroupe : liens externes (lychee en
   ligne), nouvelles vulnérabilités (osv-scanner, Trivy sur les images
   publiées, en plus de `just gate`), cspell français.

6. **Alerte d'échec hebdomadaire : un timer systemd sur le Pi.**

   | Option | Total /500 |
   | --- | --- |
   | **A. Timer sur le Pi** | **440** |
   | B. Timer sur le PC | 370 |
   | C. Mailer Forgejo | 340 |

   Le timer lit le dernier run planifié par l'API Forgejo et pousse son
   état vers Uptime Kuma, qui alerte par Telegram.

7. **Hôte du runner : une VM Proxmox sur le Lenovo ST50 V2.**

   | Option | Total /500 |
   | --- | --- |
   | **A. VM sur le Lenovo** | **405** |
   | B. VM KVM sur le HP ProBook | 340 |
   | C. Docker de l'hôte du ProBook | 320 |

   Le choix initial (ProBook dédié, puis Lenovo, 395) supposait un
   ProBook libre. L'audit du 2026-12-18 (consigné dans #288) montre
   qu'il sert déjà le modèle de langage de l'assistant vocal appelé par
   Home Assistant, avec 8 Go de RAM : il n'est pas dédié. Le runner attend donc
   l'installation de Proxmox sur le Lenovo.

   « L'hôte de la forge » désigne le système qui exécute Forgejo, pas
   l'hyperviseur. Le runner n'y tourne jamais (pas de conteneur sur le
   Pi). Quand Forgejo migrera à son tour sur le Lenovo, runner et forge
   partageront un hyperviseur : le runner reste dans une **VM dédiée,
   sur un bridge isolé, derrière le pare-feu Proxmox**.

   | Option | Total /500 |
   | --- | --- |
   | **A. VM dédiée, bridge isolé** | **415** |
   | B. Machine physique à demeure | 355 |
   | C. Conteneur LXC non privilégié | 350 |
   | D. Forgejo reste sur le Pi | 320 |

   Sortie réseau : Internet et la forge seule, aucune autre route vers
   le LAN, la base ou les volumes de Forgejo. Le port 443 du Pi sert
   tous les sites par Caddy, d'où trois verrous :
   - la VM rejoint le tailnet comme nœud tagué ;
   - la politique du tailnet n'autorise ce tag que vers le Pi, port 443,
     et aucune règle `*` ne couvre ce tag ;
   - Caddy refuse l'IP tailnet du runner sur tous les sites sauf
     `git.bb-homelab.local`, dans le bloc `tailnet_only` pour que chaque
     nouveau site en hérite.

   Quand Forgejo migrera sur le Lenovo, ces verrous suivront la forge
   (même tag, même exception Caddy ou son équivalent).

   | Option | Total /500 |
   | --- | --- |
   | **A. Tag, ACL et refus Caddy** | **430** |
   | B. ACL seule, risque consigné | 380 |
   | C. Port Caddy dédié à la forge | 340 |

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

   > Saisie manuelle remplacée le 2026-12-22 : le Pi enregistre le
   > runner à chaque job
   > ([ADR 0017](0017-forgejo-runner-registration-and-job-trust.md)).

## Consequences

**Positive:**

- Un contrôle que personne ne contourne, sauf le propriétaire par la
  procédure de secours : une pull request sans `just check` vert ne
  fusionne pas, quelle que soit la machine.
- Une seule définition des contrôles : les recettes `just`, rejouées
  à l'identique en local et sur la forge.
- Aucun secret de longue durée sur la forge : un workflow malveillant
  ne voit que le jeton du job, valable le temps du run. Le droit
  d'enregistrer un runner reste sur le Pi : la VM ne reçoit qu'un secret à
  usage unique ([ADR 0017](0017-forgejo-runner-registration-and-job-trust.md), 2026-12-22).
- La dérive (liens, vulnérabilités) est vue chaque semaine, avec une
  alerte qui arrive.

**Negative:**

- La faille du contournement local reste ouverte jusqu'à l'installation
  de Proxmox sur le Lenovo.
- Une VM de plus à maintenir, avec son playbook et ses mises à jour.
- Prérequis par dépôt : un `justfile` et un `mise.toml` à la racine
  (#171 pour ce dépôt, à étendre aux recettes `check` et `weekly`).
- Le bloc `tailnet_only` de Caddy porte une exception de plus, l'IP
  tailnet du runner : à mettre à jour si la VM change d'IP.
- Les workflows hérités sous `.github/workflows/` seraient mis en file
  ou exécutés par Forgejo, selon les labels du runner, dès qu'il est
  branché : à nettoyer avant (ADR 0014, #314).
- `FORGEJO__actions__ENABLED` passe à `true` dans
  `services/forgejo/docker-compose.yml` (#272).
- Forgejo Actions ressemble à GitHub Actions sans être compatible.
  Points non testés, à vérifier au premier run : prise en compte de
  `permissions` et de `continue-on-error` au niveau du job,
  `upload-artifact@v4`, sortie SARIF, zizmor sur `.forgejo/workflows/`,
  référence extraite par `checkout` sur une pull request, lecture des
  images du registre Forgejo avec le seul jeton du job (instance qui
  exige une connexion).
- Le timer d'alerte ajoute un service au Pi et un jeton du compte bot,
  en lecture seule, nommé et daté.
- Runner hors service : seul le propriétaire lève la protection de
  branche, fusionne, la rétablit et le consigne dans `PROJECT_LOG.md`.

## Alternatives considered

- **Rester sans runner** (ADR 0011, décision 5) : laisse la faille du
  contournement local.
- **Dérive en local seulement (390)** : dépend du PC allumé ; l'alerte
  du Pi ne verrait plus la dérive.
- **Étapes de dérive dans le YAML (340)** : des contrôles hors recette,
  qui dérivent.
- **Socle seul en pull request (410)** : laisse passer les
  vulnérabilités connues et les workflows dangereux jusqu'à la porte
  locale.
- **Tout en pull request (335)** : runs longs, faux positifs bloquants
  (liens externes, nouvelles vulnérabilités sans rapport avec le
  changement).
- **Documentation, socle seul (400)** : rien ne vérifie le README par
  service ni le format des ADR.
- **Orthographe française bloquante (355)** : faux positifs sur les
  termes techniques.
- **Timer sur le PC (370)** : le PC n'est pas toujours allumé.
- **VM KVM sur le HP ProBook (340)** : hôte déjà en production pour
  l'assistant vocal, 8 Go de RAM partagés, deux installations au lieu
  d'une.
- **Docker de l'hôte du ProBook (320)** : le runner aurait les droits
  root sur une machine en production ; contraire à l'invariant
  d'isolation.
- **Forgejo reste sur le Pi (320)** : runner et forge sur deux machines,
  mais la migration de la forge vers le Lenovo serait abandonnée et le
  Pi resterait chargé.
- **ACL seule (380)** : le runner joindrait tous les sites du Pi en
  HTTPS.
- **Port Caddy dédié à la forge (340)** : un second port et une URL de
  clone différente.
- **Machine physique à demeure (355)** : une machine de plus à
  alimenter et à maintenir.
- **Dérive et hygiène (390)** : TruffleHog sans vérification, jscpd,
  code mort ; ajoutables plus tard, dépôt par dépôt, dans
  `just nightly` en local.
- **Analyses lourdes (335)** : tests de mutation, Checkov, Grype et
  Syft ; coût trop élevé pour un seul utilisateur.
- **Conteneur LXC (350)** : noyau partagé avec l'hôte, option `nesting`
  requise pour Docker.
- **Podman rootless (380)** : meilleure isolation, compatibilité avec
  le runner non testée.
- **Exécution `host` (280)** : aucun cloisonnement entre les jobs.
- **Mailer Forgejo (340)** : pas de serveur de messagerie sur le
  homelab.
- **Outils écartés** : CodeQL et Scorecard (liés à GitHub), MegaLinter
  et Super-Linter (doublons des linters du socle, images lourdes),
  Vale, KICS, Dockle, Dive, detect-secrets (doublons).

## Refs

- Issues #280, #262 (epic), #272 (activation et runner), #288 (hôte du
  runner), #289 (playbook), #171 (`justfile`), #314 (workflows hérités)
- Dépôt privé `benoit/lenovo-st50v2-server` sur la forge : issues 3 à 5
  (Proxmox, durcissement, accès tailnet), issue 11 (migration de
  Forgejo)
- Diagrammes (#282) :
  [déploiement](../architecture/diagrams/forgejo-ci/08-deployment.md),
  [contrôle d'une pull request](../architecture/diagrams/forgejo-ci/02-sequence-pull-request-check.md)
- [ADR 0011](0011-forgejo-git-forge.md) — décision 5 remplacée par cet
  ADR
- [ADR 0017](0017-forgejo-runner-registration-and-job-trust.md) —
  modifie la décision 9
- [ADR 0014](0014-forgejo-role-against-github.md) — rôle de Forgejo
  face à GitHub
- benoit-bremaud/agents-skills#564 — règle du 2026-11-22
- benoit-bremaud/agents-skills#670 — extension de la règle à
  `just weekly`
