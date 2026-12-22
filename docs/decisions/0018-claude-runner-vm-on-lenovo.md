# ADR 0018 — Claude Code Remote Control dans une VM du Lenovo ST50 V2

- **Status**: Accepted
- **Date**: 2026-12-23

## Context

L'[ADR 0015](0015-claude-code-remote-control.md) fait tourner Remote
Control sur le Pi 5, sous un utilisateur systemd dédié. Deux limites
sont apparues :

- les sessions partagent le noyau et le système de fichiers du Pi avec
  tous les autres services ;
- elles sont plafonnées à 2 Gio, contre 4 Gio demandés par la
  documentation. Le Pi n'a pas la place d'en donner plus.

Le Lenovo ST50 V2 sous Proxmox est disponible. Relevé le 2026-12-23 :
4 cœurs, 15 Gio de mémoire dont 12 libres, 1,75 Tio libres sur le pool
des VM, aucune VM ni aucun conteneur.

Le Pi sert aujourd'hui deux sessions à la fois (`--capacity 2`, posé par
un drop-in, PR #358) : une pour le propriétaire, une pour une tâche
programmée mensuelle.

## Decision

1. **Hébergement : une VM dédiée sur le Lenovo, sans attendre l'ajout de
   mémoire** (option B, validée par le propriétaire le 2026-12-23).

   | Critère (poids) | A. Rester sur le Pi | B. VM de 6 Gio maintenant | C. VM après l'ajout de mémoire |
   | --- | --- | --- | --- |
   | Isolement (35) | 2 | 4 | 4 |
   | Capacité (25) | 1 | 4 | 5 |
   | Effort (20) | 5 | 3 | 3 |
   | Délai et coût (20) | 5 | 4 | 1 |
   | **Total /500** | **295** | **380** | **345** |

   Sensibilité : A passe devant si l'effort pèse plus d'environ 44, les
   autres poids gardant leurs proportions. C passe devant B si la
   capacité pèse plus de trois fois le délai.

2. **VM** : Debian 13, 4 vCPU en priorité basse, 6 Gio de mémoire fixe,
   disque de 64 Go sur le stockage local des VM.

3. **Réseau, premier niveau : le pare-feu Proxmox**, hors de portée des
   sessions. La VM est sur un pont isolé, comme le prévoit #288 pour le
   runner. Elle sort vers Internet seulement : ni réseau local, ni hôte
   Proxmox, ni Pi, ni tailnet, ni IPv6. Les règles sont actives avant
   le premier démarrage. La VM ne rejoint pas le tailnet ;
   l'administration passe en SSH depuis l'hôte Proxmox.

4. **Réseau, second niveau et service : repris de l'ADR 0015**.
   Utilisateur `claude-runner`, unité durcie, tinyproxy limité à
   `api.anthropic.com`, `claude.ai` et `platform.claude.com`, règle
   nftables sur la boucle locale, binaire signé et épinglé. Seuls
   changent le nom de machine et les plafonds.

5. **Sessions** : deux à la fois au plus (`--capacity 2`), comme sur le
   Pi, sous un plafond commun de 4,5 Gio (`MemoryMax`).

6. **Sauvegarde : aucune.** La VM se reconstruit depuis ce dépôt. Une
   sauvegarde copierait le jeton claude.ai, qui ouvre le compte entier.

7. **Accès fermés au départ** : dépôts git, registre npm et connecteurs
   claude.ai. Chaque ouverture est une décision séparée (#345 pour le
   premier dépôt).

8. **Bascule** : le Pi reste en service jusqu'à 7 jours stables sur la
   VM. Ensuite, le service, son jeton et son moniteur sont retirés du
   Pi.

Une fois la bascule faite, cet ADR remplace les décisions 1
(hébergement) et 6 (mémoire) de l'ADR 0015. Les autres restent en
vigueur.

## Consequences

**Positive:**

- Une session qui échappe à son utilisateur reste dans la VM, loin des
  secrets des autres services.
- Le premier filtre réseau tient même si la VM est compromise.
- Le plafond mémoire passe de 2 à 4,5 Gio, et le Pi récupère la sienne.

**Negative:**

- Un système de plus à mettre à jour.
- Budget du Lenovo : hôte 3, cette VM 6 et Penpot 3 font 12 Gio sur 16.
  Le runner (4) et SonarQube (4) attendent l'ajout de mémoire.
- Deux sessions actives se partagent 4,5 Gio, le même UID et le même
  dossier : l'une peut gêner l'autre.
- Le premier niveau filtre des adresses et des ports, pas des domaines.
  Un processus root dans la VM pourrait joindre tout Internet.
- Le jeton claude.ai reste lisible par les sessions. La règle de l'ADR
  0015 s'étend à la VM : pas de Remote Control sur une machine qui porte
  des dépôts employeur.
- Pendant la bascule, deux jetons existent, un sur chaque machine.
- Le lancement sans terminal n'est pas documenté ; il est vérifié sur le
  Pi en 2.1.345, pas encore dans la VM.

## Alternatives considered

- **A. Rester sur le Pi (295)** : rien à faire, mais noyau partagé et
  2 Gio.
- **C. VM après l'ajout de mémoire (345)** : plus de marge, mais dépend
  d'un achat sans date.

## Refs

- Issue #386
- [ADR 0015](0015-claude-code-remote-control.md) — service d'origine
- [Diagramme de déploiement cible](../architecture/diagrams/claude-runner/08-deployment-st50.md)
- [services/claude-runner/](../../services/claude-runner/README.md)
- #345 — premier dépôt ; #288 — VM du runner sur le même hôte
