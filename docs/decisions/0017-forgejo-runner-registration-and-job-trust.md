# ADR 0017 — Enregistrement du runner Forgejo et confiance accordée aux jobs

- **Status**: Accepted
- **Date**: 2026-12-22

## Context

Deux décisions ne tiennent pas ensemble. L'[ADR 0013](0013-forgejo-actions-mirror-just-check.md)
(décision 9) prévoit un jeton d'enregistrement saisi par le
propriétaire. L'[ADR 0016](0016-hardened-ci-baseline.md) (manque 1)
impose un runner éphémère relancé par un service. Or Forgejo supprime
un runner éphémère après son unique job : il faut un nouvel
enregistrement par job, donc un geste du propriétaire à chaque fois.

Le modèle de menaces du runner (#283) a aussi révélé deux points
ouverts : le cache du runner, actif par défaut, et les droits du jeton
de job.

Faits établis le 2026-12-22 sur un Forgejo 15.0.14 et un runner 13.3.0
jetables, détaillés dans le
[modèle de menaces](../security/threat-model-forgejo-runner.md) :

- Un secret de runner éphémère est refusé après son job. Réenregistrer
  le même secret le réactive.
- L'API d'enregistrement exige le propriétaire du dépôt. La commande
  `forgejo-cli actions register`, lancée sur l'hôte de la forge, ne
  demande aucun jeton.
- Le jeton d'un job lancé depuis une branche du même dépôt a le droit
  d'écriture, même avec `permissions: contents: read`. Il pousse des
  branches et des tags et poste de faux statuts, `gate` compris.
- Il ne peut ni pousser sur `main` protégée, ni fusionner. Mais une
  fusion automatique programmée par le propriétaire passe grâce à ces
  faux statuts.
- Sans cache, neuf des dix outils de `mise.toml` s'installent en 5,6 s
  sur le PC.

Le propriétaire a validé les trois choix et leurs poids le 2026-12-22.
Matrices MCDA : poids /100, notes 0–5, total /500.

## Decision

1. **Le Pi enregistre le runner, la VM est restaurée chaque nuit.**

   | Option | Total /500 |
   | --- | --- |
   | **F. Secret neuf par job depuis le Pi, VM restaurée la nuit** | **405** |
   | A. Secret neuf par job depuis le Pi | 400 |
   | B. Proxmox enregistre et restaure la VM avant chaque job | 380 |
   | C. Le Pi réactive toujours le même secret | 365 |

   Critères : droit d'enregistrer hors de portée d'un job 30, dégâts
   après une évasion 20, sans intervention 15, simplicité 15, pas
   d'identifiant puissant 10, accord avec les verrous réseau 10.

   - Un timer systemd du Pi vérifie si un runner attend dans la VM.
     Sinon, il génère un secret, l'enregistre pour le dépôt avec
     `--ephemeral` et le passe par l'entrée standard, jamais en
     argument.
   - Il dépose le secret par SSH, avec une clé limitée à cette seule
     commande (`restrict,command=…`) et la clé d'hôte de la VM épinglée.
     Il ne lit que le code de sortie : la VM n'est pas fiable.
   - La politique du tailnet gagne une règle : Pi vers le tag du runner,
     port 22. Le tag garde sa seule sortie, le port 443 du Pi.
   - Proxmox restaure chaque nuit un instantané propre, hors job en
     cours. Le playbook refait l'instantané après chaque mise à jour de
     la VM, sinon la restauration l'annulerait.

   Cette décision remplace la saisie manuelle du jeton (ADR 0013,
   décision 9). Le runner reste enregistré au niveau du dépôt.

2. **Le cache du runner est désactivé** (`cache.enabled: false`).

   | Option | Total /500 |
   | --- | --- |
   | **A. Désactivé** | **480** |
   | D. Outils intégrés à l'image du job | 460 |
   | B. Cache intégré, réglage par défaut | 340 |
   | C. Serveur de cache externe | 320 |

   Critères : résistance à l'empoisonnement 40, durée d'un run 20,
   simplicité 20, remise à zéro entre jobs 20.

3. **Un job n'est jamais une source de confiance.**

   | Option | Total /500 |
   | --- | --- |
   | **A. Protection renforcée et note signée** | **390** |
   | C. Pull requests depuis un fork | 365 |
   | D. Approbation obligatoire | 340 |
   | B. Note signée seule | 295 |

   Critères : un job ne peut pas provoquer la fusion 35, ni pousser ni
   poster un statut 20, accord avec les ADR 20, simplicité 15,
   vérifiable par un test 10.

   - `main` : push direct interdit, fusion réservée au propriétaire et
     au compte bot, règles appliquées aux administrateurs.
   - Tags de version protégés.
   - **Aucune fusion automatique**, jamais.
   - `just merge` vérifie la note signée, jamais le seul statut `gate`.

## Consequences

**Positive:**

- Le runner redémarre sans geste du propriétaire, et aucun jeton
  capable d'enregistrer un runner n'existe hors de la forge.
- Un secret volé dans la VM ne donne qu'un job, d'un seul dépôt.
- Rien ne passe d'un job à l'autre par le cache.

**Negative:**

- Une clé SSH, un timer et une règle de tailnet de plus.
- Si le Pi ou le timer s'arrête, plus aucun runner n'est livré : les
  pull requests attendent. À surveiller (#303).
- Un intrus dans la VM peut y rester jusqu'à la nuit.
- L'interdiction de la fusion automatique est une règle, pas un verrou
  de la forge : `just merge` devra la refuser (#311).
- #294 prévoit d'activer le cache : à revoir selon la décision 2.

## Alternatives considered

- **Pi seul, sans restauration (400)** : solution de secours, presque à
  égalité et incluse dans le choix retenu. Elle passe devant si le poids
  de la simplicité double (382 contre 369).
- **Proxmox avant chaque job (380)** : la VM la plus propre, mais un
  jeton de propriétaire sur le Lenovo. Passe devant si le poids des
  dégâts double (410 contre 404).
- **Même secret réactivé (365)** : un secret volé resterait utilisable.
- **Identifiant d'enregistrement dans la VM** : éliminé, il serait dans
  la zone non fiable.
- **Saisie manuelle à chaque job** : éliminée, un geste par run.
- **Outils dans l'image du job (460)** : image à refaire à chaque mise à
  jour d'outil. À reprendre si les runs deviennent lents.
- **Cache intégré (340)** : il persiste dans la VM. Le runner sépare
  les écritures des pull requests, mais une faille de cette séparation
  n'a été corrigée que dans la version 13.2.2.
- **Serveur de cache externe (320)** : un service de plus pour quelques
  secondes gagnées.
- **Pull requests depuis un fork (365)** : jeton en lecture seule, mais
  contraire à la limite des forks (ADR 0016, manque 2, #351). Passe
  devant si le poids du deuxième critère dépasse 26 : à reprendre si
  des tiers contribuent.
- **Approbation obligatoire (340, non testée)** : une action du
  propriétaire à chaque pull request.
- **Note signée seule (295)** : laisse les tags sans protection.

## Refs

- Issue #283
- [Modèle de menaces du runner](../security/threat-model-forgejo-runner.md)
- [ADR 0013](0013-forgejo-actions-mirror-just-check.md) — décision 9
  modifiée par cet ADR
- [ADR 0016](0016-hardened-ci-baseline.md) — manque 1 précisé par cet
  ADR
- Issues #287 (protection de `main`), #288 (VM et réseau), #289
  (playbook et timer), #294 (caches), #303 (surveillance), #311
  (`just merge` sur Forgejo)
- [Forgejo v15 — Securing Forgejo Actions Deployments](https://forgejo.org/docs/v15.0/admin/actions/security/)
- [Forgejo v15 — Registering runners](https://forgejo.org/docs/v15.0/admin/actions/registration/)
- [forgejo-runner, pull request 1793](https://code.forgejo.org/forgejo/runner/pulls/1793)
  — séparation des écritures de cache
