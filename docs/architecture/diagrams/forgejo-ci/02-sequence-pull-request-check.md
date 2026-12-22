# sd — Forgejo CI — contrôle d'une pull request (prod)

> **Fonctionnalité** : issue #282 — modéliser le runner Forgejo CI
> (epic #262, phase 1)
> **ADR liés** : ADR 0013 (Forgejo Actions comme miroir des recettes
> `just`), ADR 0016 (socle CI durci)
> **Décisions capturées** : ADR 0013 décisions 1 (une recette par
> déclencheur, un run vert n'autorise jamais la fusion seul),
> 2 (déclencheurs, aucun secret), 3 (contrôles bloquants en pull
> request)
> **Voir aussi** : [`08-deployment.md`](08-deployment.md)

## Contexte

Ce diagramme suit une pull request d'un dépôt hébergé sur Forgejo, de
la poussée de la branche à la fusion : le run de `just check` sur le
runner, son statut et la protection de branche qui bloque la fusion
tant qu'il n'est pas vert.

Le run hebdomadaire (`just weekly`, alerte par le timer du Pi) et la
procédure de secours quand le runner est hors service ne sont pas
couverts ; voir les notes.

## Diagramme

```mermaid
sequenceDiagram
  title sd — Forgejo CI — contrôle d'une pull request (prod)
  actor DEV as Contributeur (propriétaire ou compte bot)
  participant FJ as Forgejo
  participant RN as forgejo-runner
  participant DK as Démon Docker de la VM
  participant JB as Conteneur du job

  Note over DEV: Hook pre-push : just check local
  DEV->>FJ: git push de la branche (SSH :2222)
  DEV->>FJ: ouvre ou met à jour la pull request (HTTPS)
  FJ->>FJ: événement pull_request → job en file, contrôle requis « en attente »

  loop sondage HTTPS sortant, tant que le runner tourne
    RN->>FJ: demande un job (étiquettes du runner)
    FJ-->>RN: job, jeton du job (durée du run)
  end

  RN->>FJ: statut « en cours »
  RN->>DK: crée le conteneur du job (image épinglée)
  DK-->>RN: conteneur prêt
  RN->>JB: lance les étapes du workflow
  JB->>FJ: checkout de la référence de la PR (HTTPS, jeton du job)
  FJ-->>JB: sources
  JB->>JB: mise install puis mise x -- just check
  JB-->>RN: code de sortie et journaux (gitleaks --redact)
  RN->>DK: supprime le conteneur
  DK-->>RN: conteneur supprimé
  RN->>FJ: résultat du job et journaux
  Note over FJ: Le jeton du job expire avec le run

  alt just check sort en 0
    FJ->>FJ: contrôle requis « succès »
    Note over DEV: Porte locale : just gate attesté sur la tête de la PR
    DEV->>FJ: demande la fusion (just merge)
    FJ->>FJ: protection de branche : contrôle requis vert → fusion
    FJ-->>DEV: pull request fusionnée
  else just check échoue ou le job dépasse son délai
    FJ->>FJ: contrôle requis « échec »
    DEV->>FJ: demande la fusion
    FJ-->>DEV: refus : contrôle requis non vert
    Note over DEV: Corriger, pousser à nouveau : nouveau run
  end
```

## Notes

- **Un run vert ne suffit pas** : la fusion exige aussi `just gate`
  attesté en local sur la tête de la PR (ADR 0013, décision 1). La
  protection de branche de la forge ne voit que le contrôle requis ;
  l'attestation est vérifiée par `just merge` côté poste.
- **Déclencheurs** : `pull_request` sans filtre `paths`. Pas de `push`
  sur toutes les branches, pas de `pull_request_target`, qui
  exécuterait le workflow dans le contexte de la branche cible.
- **Secrets** : aucun `secrets.*` dans le workflow. Le seul jeton est
  celui du job, fourni par Forgejo avec le job et valable le temps du
  run.
- **Le runner initie tout** : il sonde la forge en HTTPS et n'écoute
  sur aucun port. La forge ne contacte jamais la VM. Tous les échanges
  HTTPS passent par Caddy, omis ici (voir
  [`08-deployment.md`](08-deployment.md)).
- **Une recette, rien d'autre** : le job lance `mise install` puis
  `mise x -- just check`. Un contrôle absent de la recette n'existe
  pas en CI ; on modifie la recette, pas le workflow.
- **Hors périmètre** :
  - le run hebdomadaire `just weekly` (dérive, non bloquant) et son
    alerte (timer systemd du Pi → API Forgejo → Uptime Kuma →
    Telegram, décision 6) ;
  - runner hors service : le contrôle requis reste « en attente » et la
    fusion est refusée. Seul le propriétaire lève la protection de
    branche, fusionne, la rétablit et le consigne dans
    `PROJECT_LOG.md`.
- **À vérifier au premier run** (ADR 0013, conséquences) : la
  référence extraite par `checkout` sur une pull request, et la
  lecture des images du registre Forgejo avec le seul jeton du job.
