# ADR 0016 — Socle de CI durci pour Forgejo

- **Status**: Accepted (gap 1 refined by [ADR 0017](0017-forgejo-runner-registration-and-job-trust.md))
- **Date**: 2026-12-21

## Context

L'[ADR 0013](0013-forgejo-actions-mirror-just-check.md) fixe le miroir
Forgejo Actions de `just check`. Une étude du 2026-12-21, résumée dans
l'issue #349, compare ce cadre et l'existant aux référentiels publics
de sécurité des chaînes CI/CD : OWASP Top 10 CI/CD Security Risks,
OWASP CI/CD Security Cheat Sheet, documentation de sécurité de Forgejo
Actions, SLSA, NIST SP 800-204D, guide CIS Software Supply Chain.

Constat : aucun contrôle n'est appliqué aujourd'hui. Le dépôt n'a ni
`justfile`, ni hooks git, ni `scripts/attest.sh`, et Forgejo Actions
est désactivé. Les workflows hérités sous `.github/workflows/` ne
tournent plus (GitHub Actions désactivé) et la protection de `main` sur
GitHub n'exige plus aucun statut. SonarQube et gitleaks ne tournent que
lors d'une revue locale lancée à la main.

L'étude relève aussi des manques que ni l'ADR 0013 ni les issues
ouvertes ne couvrent. Cet ADR complète l'ADR 0013 sans le remplacer.

Le propriétaire a validé le choix de la décision 2 et ses poids le
2026-12-21. Les matrices MCDA (poids /100, notes 0–5, total /500) sont
résumées par leurs totaux, comme dans l'ADR 0013.

## Decision

1. **Quatre étages, une recette `just` chacun.**

   | Étage | Déclencheur | Contrôles |
   | --- | --- | --- |
   | L0 `just fast` | pre-commit et commit-msg (lefthook) | gitleaks sur les fichiers indexés, shellcheck, yamllint, markdownlint, typos, format du message de commit |
   | L1 `just check` | pre-push, et Forgejo Actions sur chaque pull request (statut requis) | gitleaks `--redact` sur tout l'historique ; garde contre `.env`, clés et gros fichiers ; shellcheck, yamllint, markdownlint, `lychee --offline`, typos ; `docker compose config -q` par service ; épinglage tag et digest des images ; Trivy (config et fichiers) ; actionlint et zizmor ; commitlint et nom de branche ; README par service ; format des ADR ; ansible-lint dès le playbook du runner |
   | L2 `just gate` | local, avant chaque fusion, attesté | L1, SonarQube avec attente du quality gate, Trivy sur les images arm64, note signée et statut `gate` posté sur Forgejo |
   | Hebdo `just weekly` | `schedule` Forgejo sur `main` | liens en ligne, nouvelles vulnérabilités (osv-scanner, Trivy), cspell français, actions et images toujours résolubles ; alerte par Uptime Kuma puis Telegram |

   > Précisé le 2026-12-22 (#329) : `just test-docker` (filtre tailnet de
   > Caddy, demande Docker) tourne au pre-push et dans `just gate`, hors
   > de `just check`, car le job de la forge n'a pas de socket Docker.

   L1 et l'hebdomadaire reprennent l'ADR 0013 (décisions 3 à 6). Cet
   ADR y ajoute :
   - l'étage L0 et ses hooks lefthook ;
   - le déclencheur pre-push de L1 ;
   - le contrôle d'épinglage des images (manque 4) ;
   - la vérification hebdomadaire que les actions et images épinglées
     se résolvent encore.

   `typos` n'a pas de dictionnaire français : sa configuration exclut
   les documents de catégorie A (en français), sinon chaque commit qui
   les touche échoue.

2. **SonarQube reste dans `just gate` ; la forge exige le statut
   `gate`.** Le jeton d'analyse ne quitte pas la machine du
   propriétaire. La protection de `main` sur Forgejo exige le statut
   `gate`, en plus du statut de la CI. Le statut seul est déclaratif :
   tout compte en écriture peut le poster par API. La preuve du scan
   reste la note signée que `just merge` vérifie. Sur Forgejo, ce
   statut et cette vérification attendent le portage de `attest.sh` et
   `just merge` vers l'API Forgejo (#311).

   | Option | Total /500 |
   | --- | --- |
   | **A. Scan dans `just gate`, statut `gate` requis** | **455** |
   | B. Scan local, vérification sans jeton par un job Forgejo | 385 |
   | C. Scan dans Forgejo Actions, jeton en secret de la forge | 265 |

   Critères : sécurité 30, contrôle inévitable 25, simplicité 20,
   cohérence avec l'ADR 0013 15, coût 10. A reste en tête tant que le
   critère « inévitable » pèse moins de 60 environ ; C n'est jamais en
   tête.

3. **Manques à combler**, chacun relié à sa référence.

   | # | Manque | Mesure | Référence |
   | --- | --- | --- | --- |
   | 1 | Runner persistant, configuration implicite | Runner éphémère : enregistré avec `--ephemeral` et lancé par `forgejo-runner one-job`, relancé par un service ; `container.privileged: false`, `container.network: ""`, `container.valid_volumes: []`, `--memory` et `--cpus` dans `container.options`, `runner.capacity: 1`, `runner.timeout` court ; aucune session `docker login` sur l'hôte ; état Docker et cache du runner remis à zéro entre jobs, ou risque consigné | Forgejo (sécurité admin), CICD-SEC-5, exigence d'isolation de SLSA Build L3 |
   | 2 | Forks et création de dépôts non bornés | `repository.ALLOW_FORK_WITHOUT_MAXIMUM_LIMIT=false`, `repository.MAX_CREATION_LIMIT` fixé ; si la limite est un nombre positif, `admin.DISABLE_REGULAR_ORG_CREATION=true` | Forgejo (sécurité admin), CICD-SEC-4 |
   | 3 | Commits non signés acceptés sur `main` | Protection de `main` : commits signés exigés, statuts de la CI et `gate` requis. Prérequis : clé de signature de l'instance (`[repository.signing]`), clé de signature et 2FA pour le compte bot qui fusionne | OWASP Cheat Sheet, CICD-SEC-1 |
   | 4 | Huit services épinglés par tag seul : caddy, forgejo, homepage, jellyfin, n8n et cloudflared, popcorntv, uptime-kuma, vaultwarden | Tag et digest pour chaque image publique, contrôle dans `just check` ; popcorntv, image locale, épinglée par digest à son déploiement | CICD-SEC-3, CICD-SEC-9 |
   | 5 | Pas de veille des failles de la forge, rétention des journaux d'audit et d'accès non fixée | Abonnement à `forgejo/security-announcements` ; rétention longue des journaux d'audit et d'accès, définie et consignée ; les journaux de jobs Actions gardent la rétention courte de l'ADR 0013 | CICD-SEC-7, CICD-SEC-10 |
   | 6 | SonarQube Community Build n'analyserait qu'une branche | À vérifier sur la version installée (#337) ; si confirmé, documenter que le scan d'une branche de pull request remplace l'analyse de `main`, et relancer `just gate` sur `main` après fusion | #337 |

   > Manque 1 précisé le 2026-12-22 : un timer du Pi enregistre et lance
   > chaque runner, le cache est désactivé et la VM est restaurée chaque
   > nuit ([ADR 0017](0017-forgejo-runner-registration-and-job-trust.md)).

   Les autres risques du Top 10 OWASP CI/CD :
   - CICD-SEC-2 : compte bot sans droits d'administration (ADR 0013)
     et 2FA du bot (manque 3) ;
   - CICD-SEC-3 : en plus du manque 4, actions épinglées par SHA (#292)
     et zizmor (ADR 0013) ;
   - CICD-SEC-6 : aucun secret sur la forge (ADR 0013) ;
   - CICD-SEC-8 : jetons des services tiers (Renovate #297, timer
     d'alerte de l'ADR 0013) nommés, datés, aux droits minimaux, gardés
     sur leur hôte seul.

   Le prérequis commun reste le `justfile` (#171) : sans lui, aucun
   étage n'existe.

## Consequences

**Positive:**

- Chaque risque du Top 10 OWASP CI/CD a une mesure, ici, dans
  l'ADR 0013 ou dans une issue.
- SonarQube devient bloquant pour toute fusion qui suit `just merge`,
  sans qu'aucun jeton n'arrive sur la forge.
- Un runner éphémère empêche un jeton de runner volé de récupérer
  d'autres jobs.
- L'épinglage par digest rend chaque image vérifiable et reproductible.

**Negative:**

- Le statut `gate` requis par la forge est déclaratif : un compte en
  écriture, bot compris, peut le poster sans scan. Seule la note signée
  vérifiée par `just merge` le prouve.
- Le statut `gate` sur Forgejo attend #311.
- La protection de `main` exige deux statuts : une fusion attend aussi
  le `just gate` local.
- Les commits signés exigent une clé de signature pour l'instance et
  pour le compte bot, à créer, nommer et dater.
- Le mode éphémère impose `forgejo-runner one-job` relancé par un
  service, au lieu de `daemon` ; à valider dans le playbook (#289).
- Les mises à jour d'images demandent de rafraîchir le digest à chaque
  bump (Renovate, #297).
- Pas de provenance SLSA signée : le dépôt ne construit aucun artefact
  publié, hors l'image locale de PopcornTV. À revoir si un dépôt publie
  des images.

## Alternatives considered

- **Vérification sans jeton par la forge (385)** : ouvre SonarQube en
  lecture anonyme sur le tailnet et élargit l'ACL du runner ; si la
  limite d'une seule branche (manque 6) se confirme, elle casse la
  vérification par SHA.
- **Scan dans Forgejo Actions (265)** : une pull request ouverte depuis
  une branche du dépôt reçoit les secrets et peut afficher le jeton ;
  contraire à l'invariant « aucun secret sur la forge » de l'ADR 0013.
- **Runner persistant (`daemon`)** : plus simple, mais un jeton de
  runner volé récupère des jobs à volonté.

## Refs

- Issue #349
- Diagrammes (#282) :
  [déploiement](../architecture/diagrams/forgejo-ci/08-deployment.md),
  [contrôle d'une pull request](../architecture/diagrams/forgejo-ci/02-sequence-pull-request-check.md)
- [ADR 0013](0013-forgejo-actions-mirror-just-check.md) — miroir
  Forgejo Actions, complété par cet ADR
- [ADR 0011](0011-forgejo-git-forge.md) — Forgejo comme forge
- [ADR 0017](0017-forgejo-runner-registration-and-job-trust.md) —
  précise le manque 1 : réenregistrement du runner, cache désactivé
- Issues #171 (`justfile`), #272 (activation), #287 (protection de
  branche), #289 (playbook du runner), #292 (workflow), #297 (Renovate),
  #311 (attestation et fusion par l'API Forgejo), #337 (SonarQube sur le
  homelab)
- Issues des manques : 1 → #289, 2 → #351, 3 → #287, 4 → #352,
  5 → #353, 6 → #337
- [OWASP Top 10 CI/CD Security Risks](https://owasp.org/www-project-top-10-ci-cd-security-risks/)
- [OWASP CI/CD Security Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/CI_CD_Security_Cheat_Sheet.html)
- [Forgejo v15 — Securing Forgejo Actions Deployments](https://forgejo.org/docs/v15.0/admin/actions/security/)
- [Forgejo v15 — Actions security](https://forgejo.org/docs/v15.0/user/actions/security/)
- [SLSA — Security levels](https://slsa.dev/spec/v1.1/levels)
- [NIST SP 800-204D](https://csrc.nist.gov/pubs/sp/800/204/d/final)
- [CIS Software Supply Chain Security Guide](https://www.cisecurity.org/insights/white-papers/cis-software-supply-chain-security-guide)
