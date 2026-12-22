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

Le Pi sert aujourd'hui deux sessions à la fois : une pour le
propriétaire, une pour une tâche programmée mensuelle. Ce réglage
(`--capacity 2`) est posé à la main par un drop-in ; la PR #358, encore
ouverte, l'inscrit dans le dépôt.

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
   autres poids gardant leurs proportions, ou le délai plus d'environ
   57. C passe devant B si la capacité pèse plus de trois fois le délai.

2. **VM** : Debian 13, 4 vCPU en priorité basse, 6 Gio de mémoire fixe,
   disque de 64 Go sur le stockage local des VM.

3. **Réseau, premier niveau : le pare-feu Proxmox**, hors de portée des
   sessions.

   - **Pont isolé**, sans port physique, distinct de celui du runner
     (#288) : l'hôte route et traduit les adresses (NAT).
   - **Sorties permises** : Internet en IPv4, ports 80 et 443 (mises à
     jour, installation, Anthropic), 123 (heure) et 53 vers le résolveur
     public Quad9 (`9.9.9.9`), car celui de la box est bloqué.
   - **Sorties refusées** : réseau local, hôte Proxmox, Pi, tailnet,
     autres VM, IPv6.
   - **Entrée** : SSH depuis l'hôte Proxmox seulement. La VM ne rejoint
     pas le tailnet.
   - Les règles sont actives avant le premier démarrage.

4. **Réseau, second niveau et service : repris de l'ADR 0015**.
   Utilisateur `claude-runner`, unité durcie, tinyproxy limité à
   `api.anthropic.com`, `claude.ai` et `platform.claude.com`, règle
   nftables sur la boucle locale, binaire signé et épinglé. Dans
   l'unité, seuls changent le nom de machine, le nombre de sessions et
   les plafonds.

5. **Sessions** : deux à la fois au plus (`--capacity 2`), comme sur le
   Pi, sous un plafond commun de 4,5 Gio (`MemoryMax`).

6. **Sauvegarde : aucune.** La VM se reconstruit depuis ce dépôt, sauf
   la connexion claude.ai et l'approbation du dossier, refaites à la
   main. Une sauvegarde copierait le jeton, qui ouvre le compte entier.

7. **Accès fermés au départ** : dépôts git, registre npm et connecteurs
   claude.ai. Chaque ouverture est une décision séparée (#345 pour le
   premier dépôt).

8. **Surveillance** : la VM ne peut pas joindre Uptime Kuma. Une tâche
   de l'hôte Proxmox vérifie l'unité et pousse vers un moniteur dédié,
   avec les mêmes conditions que sur le Pi (active, sans redémarrage).
   Le chemin du Lenovo vers le Pi n'est pas ouvert à ce jour : il est à
   choisir, à ouvrir et à tester avant la bascule.

9. **Bascule** : le Pi reste en service jusqu'à 7 jours sans alerte de
   ce moniteur. Ensuite, le service, son jeton et son moniteur sont
   retirés du Pi.

Une fois la bascule faite, cet ADR remplace l'hébergement sur le Pi et
la décision 6 (mémoire, sessions) de l'ADR 0015. Ses décisions 1 à 5
restent en vigueur, dans la VM.

## Consequences

**Positive:**

- Une session qui échappe à son utilisateur reste dans la VM, sauf
  faille de l'hyperviseur : les secrets des autres services n'y sont
  pas.
- Le premier filtre réseau tient même si la VM est compromise.
- Le plafond mémoire passe de 2 à 4,5 Gio, et le Pi récupère la sienne.

**Negative:**

- Un système de plus à mettre à jour.
- Budget du Lenovo : hôte 3, cette VM 6 et le runner 4 font 13 Gio sur
  15 utilisables. Penpot (3) et SonarQube (4) attendent l'ajout de
  mémoire (ordre choisi par le propriétaire le 2026-12-23, #288).
- Deux sessions actives se partagent 4,5 Gio, le même UID, le même
  dossier et le même `HOME` : l'une peut gêner l'autre ou lui laisser
  une configuration piégée (hooks, serveurs MCP). L'ADR 0015 acceptait
  ce risque pour une session à la fois ; il s'étend ici à deux.
- Le premier niveau filtre des adresses et des ports, pas des domaines.
  Un processus root dans la VM pourrait joindre tout Internet sur les
  ports permis.
- Le NAT et le pare-feu du pont s'ajoutent à la configuration de l'hôte ;
  leur bon fonctionnement ensemble reste à tester.
- Le jeton claude.ai reste lisible par les sessions et peut sortir par
  les domaines permis. La règle de l'ADR 0015 s'étend à la VM : pas de
  Remote Control sur une machine qui porte des dépôts employeur.
- Pendant la bascule, deux jetons existent, un sur chaque machine.
  Supprimer celui du Pi ne le révoque pas : la révocation n'est pas
  documentée.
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
