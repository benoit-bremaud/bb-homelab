# ADR 0017 — Deux sessions Remote Control à la fois sur le Pi

- **Status**: Accepted
- **Date**: 2026-12-22

## Context

L'[ADR 0015](0015-claude-code-remote-control.md) fixait le serveur
Remote Control à une session à la fois (`--capacity 1`, décision 6),
sous un plafond de 2 Gio. Une tâche programmée mensuelle restait en
attente quand cette unique place était occupée. Le propriétaire a porté
la valeur à 2 sur le Pi par un drop-in systemd ; le dépôt doit refléter
ce choix.

## Decision

Le serveur accepte **deux sessions à la fois** (`--capacity 2`) : une
place pour le propriétaire, une pour la tâche programmée mensuelle
(option B, choisie par le propriétaire).

| Critère (poids) | A. Capacité 1 | B. Capacité 2, 2 Gio | C. Capacité 2, 3 Gio |
| --- | --- | --- | --- |
| Disponibilité pour la tâche mensuelle (50) | 1 | 4 | 4 |
| Mémoire laissée au Pi (25) | 5 | 3 | 1 |
| Isolement entre sessions (25) | 5 | 2 | 2 |
| **Total /500** | **300** | **325** | **275** |

Sensibilité : B reste devant A tant que la disponibilité pèse plus
d'environ 45, le reste étant partagé à parts égales.

Les limites de l'unité ne changent pas (`MemoryHigh=1536M`,
`MemoryMax=2G`, `MemorySwapMax=0`, `TasksMax=512`, `CPUQuota=300%`),
ni l'isolement, ni le filtrage des sorties.

Cet ADR remplace la valeur `--capacity 1` de la décision 6 de l'ADR
0015. Le reste de l'ADR 0015 reste en vigueur.

## Consequences

**Positive:**

- La tâche mensuelle a une place même quand le propriétaire travaille.

**Negative:**

- Les limites portent sur toute l'unité : les deux sessions les
  partagent. Au-delà de 1,5 Gio elles sont ralenties ; à 2 Gio, un
  processus de l'une ou de l'autre peut être tué.
- Les deux sessions ont le même UID, le même `HOME` et le même dossier
  de travail : l'une peut modifier les fichiers ou la configuration
  pendant que l'autre travaille. Le risque accepté par l'ADR 0015 pour
  une session à la fois s'étend à ce cas.
- La place n'est pas réservée par le serveur : deux sessions du
  propriétaire font de nouveau attendre la tâche.

## Alternatives considered

- **A. Garder `--capacity 1` (300)** : aucun partage de ressources ni
  d'état, mais la tâche mensuelle reste en attente quand la place est
  occupée.
- **C. `--capacity 2` avec un plafond de 3 Gio (275)** : plus de marge
  pour les sessions, mais le Pi n'avait que 2,2 Gio disponibles (ADR
  0015).

## Refs

- [ADR 0015](0015-claude-code-remote-control.md) — décision 6
- [services/claude-runner/](../../services/claude-runner/README.md)
