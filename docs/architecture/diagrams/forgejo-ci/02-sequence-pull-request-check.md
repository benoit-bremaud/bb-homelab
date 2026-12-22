# sd — Forgejo CI — contrôle d'une pull request (prod)

> **Fonctionnalité** : issue #282 — modéliser le runner Forgejo CI
> (epic #262, phase 1)
> **ADR liés** : [ADR 0013](../../../decisions/0013-forgejo-actions-mirror-just-check.md)
> (miroir de `just check`),
> [ADR 0016](../../../decisions/0016-hardened-ci-baseline.md) (socle
> de CI durci)
> **Décisions capturées** : ADR 0013 décisions 1 (un run vert n'autorise
> jamais la fusion seul), 2 (déclencheurs, aucun secret), 3 (contrôles
> bloquants) ; ADR 0016 décision 2 (statut `gate` requis), manques 1
> (runner éphémère) et 3 (commits signés)
> **Voir aussi** : [`08-deployment.md`](08-deployment.md)

## Contexte

Ce diagramme suit une pull request d'un dépôt hébergé sur Forgejo, de la
poussée de la branche à la fusion. C'est la cible : ni le runner ni la
protection de branche décrite ici n'existent au 2026-12-22.

Il ne couvre ni le run hebdomadaire (`just weekly`), ni la procédure de
secours quand le runner est hors service (ADR 0013).

## Diagramme

```mermaid
sequenceDiagram
  title sd — Forgejo CI — contrôle d'une pull request (prod)
  actor DEV as Contributeur (propriétaire ou compte bot)
  participant FJ as Forgejo
  participant RN as forgejo-runner one-job
  participant DK as Démon Docker de la VM
  participant JB as Conteneur du job

  Note over DEV: Hook pre-push : just check en local
  DEV->>FJ: git push de la branche (SSH :2222)
  DEV->>FJ: ouvre ou met à jour la pull request (HTTPS)
  FJ->>FJ: événement pull_request : job en file, statut CI « en attente »

  loop jusqu'à recevoir un job
    RN->>FJ: demande un job (HTTPS sortant)
    FJ-->>RN: aucun job
  end
  RN->>FJ: demande un job
  FJ-->>RN: job et jeton du job

  RN->>DK: crée le conteneur du job (non privilégié, sans socket Docker)
  DK-->>RN: conteneur prêt
  RN->>JB: lance les étapes du workflow
  JB->>FJ: checkout, historique complet (HTTPS, jeton du job)
  FJ-->>JB: sources
  JB->>JB: mise install puis mise x -- just check
  JB-->>RN: code de sortie et journaux
  RN->>DK: supprime le conteneur
  DK-->>RN: conteneur supprimé
  RN->>FJ: résultat et journaux : statut CI « succès » ou « échec »
  Note over FJ,RN: Un seul job : le runner s'arrête, Forgejo le supprime

  alt statut CI « succès » et just gate vert sur la tête de la PR
    DEV->>FJ: note signée et statut gate « succès » (just gate)
    DEV->>FJ: demande la fusion (just merge vérifie la note signée)
    FJ->>FJ: protection de branche : CI, gate et commits signés conformes
    FJ-->>DEV: pull request fusionnée
  else un statut requis manque, attend ou échoue
    DEV->>FJ: demande la fusion
    FJ-->>DEV: refus de la protection de branche
    Note over DEV: Corriger et pousser : nouveau run, nouveau just gate
  end
```

## Notes

- **Deux statuts requis** : celui de la CI et `gate` (ADR 0016,
  décision 2). Le statut `gate` est déclaratif : tout compte en écriture
  peut le poster. La preuve est la note signée que vérifie `just merge`.
- **La forge ne contacte jamais la VM** : le runner sonde, la forge
  répond. Les échanges HTTPS passent par Caddy, omis ici.
- **Historique complet au checkout** : `just check` lance gitleaks sur
  tout l'historique. Un clone superficiel passerait au vert sans presque
  rien analyser.
- **Jeton du job, risque ouvert** : pour une branche du même dépôt, la
  documentation de Forgejo v15 se contredit. La page
  [Basic concepts](https://forgejo.org/docs/v15.0/user/actions/basic-concepts/)
  donne au jeton un droit d'écriture (pousser, fusionner), la page
  [Security](https://forgejo.org/docs/v15.0/user/actions/security/) le
  lui refuse. Supposer l'écriture jusqu'au test : le code d'une pull
  request pourrait alors pousser, voire poster le statut `gate` et
  fusionner sans `just merge` (#283, #292).
- **`pull_request_target` exclu** : il donne toujours au job un jeton en
  écriture et l'accès aux secrets.
- **Runner suivant** : le relancer après la suppression demande un nouvel
  enregistrement, point ouvert décrit dans
  [`08-deployment.md`](08-deployment.md).
- **Runner absent** : le statut CI reste « en attente », donc la fusion
  est refusée.
- **À vérifier au premier run** : la référence extraite par `checkout`
  sur une pull request (ADR 0013), et le blocage effectif de la fusion,
  administrateurs compris, par la protection de branche (#287).
