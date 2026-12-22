# ADR 0016 — Socle de CI durci pour Forgejo

- **Status**: Accepted
- **Date**: 2026-12-21

## Context

L'[ADR 0013](0013-forgejo-actions-mirror-just-check.md) fixe le miroir
Forgejo Actions de `just check`. Une étude du 2026-12-21 compare ce
cadre et l'existant aux référentiels publics de sécurité des chaînes
CI/CD : OWASP Top 10 CI/CD Security Risks, OWASP CI/CD Security Cheat
Sheet, documentation de sécurité de Forgejo Actions, SLSA, NIST
SP 800-204D, guide CIS Software Supply Chain.

Constat : aucun contrôle n'est appliqué aujourd'hui. Le dépôt n'a ni
`justfile`, ni hooks git, ni `scripts/attest.sh`, et Forgejo Actions
est désactivé. Les workflows hérités sous `.github/workflows/` ne
tournent plus. SonarQube et gitleaks ne tournent que lors d'une revue
locale lancée à la main.

L'étude relève aussi des manques que ni l'ADR 0013 ni les issues
ouvertes ne couvrent. Cet ADR complète l'ADR 0013 sans le remplacer.

## Decision

1. **Quatre étages, une recette `just` chacun.**

   | Étage | Déclencheur | Contrôles |
   | --- | --- | --- |
   | L0 `just fast` | pre-commit (lefthook) | gitleaks sur les fichiers indexés, shellcheck, yamllint, markdownlint, typos, format du message de commit |
   | L1 `just check` | pre-push, et Forgejo Actions sur chaque pull request (statut requis) | gitleaks `--redact` sur tout l'historique ; garde contre `.env`, clés et gros fichiers ; shellcheck, yamllint, markdownlint, `lychee --offline`, typos ; `docker compose config -q` par service ; épinglage tag et digest des images ; Trivy config ; actionlint et zizmor ; commitlint et nom de branche ; README par service ; format des ADR ; ansible-lint dès le playbook du runner |
   | L2 `just gate` | local, avant chaque fusion, attesté | L1, SonarQube avec attente du quality gate, Trivy sur les images arm64, note signée et statut `gate` posté sur Forgejo |
   | Hebdo `just weekly` | `schedule` Forgejo sur `main` | liens en ligne, nouvelles vulnérabilités (osv-scanner, Trivy), cspell français, actions et images toujours résolubles ; alerte par Uptime Kuma puis Telegram |

   Le contenu de L1 et de l'hebdomadaire reprend l'ADR 0013
   (décisions 3 à 5) ; cet ADR y ajoute le contrôle d'épinglage des
   images (manque 4).

2. **SonarQube reste dans `just gate` ; la forge exige le statut
   `gate`.** Le jeton d'analyse ne quitte pas la machine du
   propriétaire. La protection de `main` sur Forgejo exige le statut
   `gate`, en plus du statut de la CI. Le statut seul s'écrit par API ;
   la note signée de `just gate` reste la preuve que `just merge`
   vérifie.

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
   | 1 | Runner persistant, configuration implicite | Runner éphémère (`--ephemeral`, un job puis sortie) ; `container.privileged: false`, `container.network: ""`, `container.valid_volumes: []`, `--memory` et `--cpus` dans `container.options`, `runner.capacity: 1`, `runner.timeout` court ; aucune session `docker login` sur l'hôte | Forgejo (sécurité admin), CICD-SEC-5, SLSA Build L3 (runs isolés entre eux) |
   | 2 | Forks et création de dépôts non bornés | `repository.ALLOW_FORK_WITHOUT_MAXIMUM_LIMIT=false`, `repository.MAX_CREATION_LIMIT` fixé, `admin.DISABLE_REGULAR_ORG_CREATION=true` si la limite n'est ni `0` ni `-1` | Forgejo (sécurité admin), CICD-SEC-4 |
   | 3 | Commits non signés acceptés sur `main` | Protection de `main` : commits signés exigés, statuts de la CI et `gate` requis | OWASP Cheat Sheet, CICD-SEC-1 |
   | 4 | Six services épinglés par tag seul (forgejo, jellyfin, uptime-kuma, homepage, caddy, popcorntv) | Tag et digest pour chaque image publique, contrôle dans `just check` ; popcorntv, image locale, épinglée par digest à son déploiement | CICD-SEC-3, CICD-SEC-9 |
   | 5 | Pas de veille des failles de la forge, rétention des journaux d'audit non fixée | Abonnement à `forgejo/security-announcements` ; durée de rétention des journaux définie et consignée | CICD-SEC-7, CICD-SEC-10 |
   | 6 | SonarQube Community Build n'analyse qu'une branche | À vérifier sur la version installée ; si confirmé, documenter que le scan d'une branche de pull request remplace l'analyse de `main`, et relancer `just gate` sur `main` après fusion | Règle de l'instance partagée |

   Le prérequis commun reste le `justfile` (#171) : sans lui, aucun
   étage n'existe.

## Consequences

**Positive:**

- Chaque risque du Top 10 OWASP CI/CD a une mesure ou une issue.
- SonarQube devient bloquant sans qu'aucun jeton n'arrive sur la forge.
- Un runner éphémère limite la portée d'un job piégé à ce seul job.
- L'épinglage par digest rend chaque image vérifiable et reproductible.

**Negative:**

- La protection de `main` exige deux statuts : une fusion attend aussi
  le `just gate` local.
- Le mode éphémère impose `forgejo-runner one-job` relancé par un
  service, au lieu de `daemon` ; à valider dans le playbook (#289).
- Les mises à jour d'images demandent de rafraîchir le digest à chaque
  bump (Renovate, #297).
- Pas de provenance SLSA signée : le dépôt ne construit aucun artefact
  publié, hors l'image locale de PopcornTV. À revoir si un dépôt publie
  des images.

## Alternatives considered

- **Vérification sans jeton par la forge (385)** : ouvre SonarQube en
  lecture anonyme sur le tailnet et élargit l'ACL du runner ; la limite
  d'une seule branche (manque 6) casse la vérification par SHA.
- **Scan dans Forgejo Actions (265)** : toute branche poussée peut
  afficher le jeton ; contraire à l'invariant « aucun secret sur la
  forge » de l'ADR 0013.
- **Runner persistant (`daemon`)** : plus simple, mais un jeton de
  runner volé récupère des jobs à volonté et un job piégé peut
  contaminer les suivants.

## Refs

- Issue #349
- [ADR 0013](0013-forgejo-actions-mirror-just-check.md) — miroir
  Forgejo Actions, complété par cet ADR
- [ADR 0011](0011-forgejo-git-forge.md) — Forgejo comme forge
- Issues #171 (`justfile`), #272 (activation), #287 (protection de
  branche), #289 (playbook du runner), #292 (workflow), #297 (Renovate),
  #337 (SonarQube sur le homelab)
- Issues des manques : 1 → #289, 2 → #351, 3 → #287, 4 → #352,
  5 → #353, 6 → #337
- [OWASP Top 10 CI/CD Security Risks](https://owasp.org/www-project-top-10-ci-cd-security-risks/)
- [OWASP CI/CD Security Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/CI_CD_Security_Cheat_Sheet.html)
- [Forgejo — Securing Forgejo Actions Deployments](https://forgejo.org/docs/latest/admin/actions/security/)
- [Forgejo — Actions security](https://forgejo.org/docs/latest/user/actions/security/)
- [SLSA — Security levels](https://slsa.dev/spec/v1.1/levels)
- [NIST SP 800-204D](https://csrc.nist.gov/pubs/sp/800/204/d/final)
- [CIS Software Supply Chain Security Guide](https://www.cisecurity.org/insights/white-papers/cis-software-supply-chain-security-guide)
