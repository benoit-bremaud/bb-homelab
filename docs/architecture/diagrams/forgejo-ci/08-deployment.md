# dep — Forgejo CI — runner Forgejo Actions (prod)

> **Fonctionnalité** : issue #282 — modéliser le runner Forgejo CI
> (epic #262, phase 1)
> **ADR liés** : [ADR 0013](../../../decisions/0013-forgejo-actions-mirror-just-check.md)
> (miroir de `just check`),
> [ADR 0016](../../../decisions/0016-hardened-ci-baseline.md) (socle
> de CI durci),
> [ADR 0017](../../../decisions/0017-forgejo-runner-registration-and-job-trust.md)
> (enregistrement du runner, confiance accordée aux jobs)
> **Décisions capturées** : ADR 0013 décisions 2 (invariants de
> sécurité), 7 (VM dédiée, trois verrous de sortie), 8 (démon Docker
> dans la VM), 9 (runner enregistré par dépôt) ; ADR 0016 manque 1
> (runner éphémère) ; ADR 0017 décisions 1 (enregistrement par le Pi,
> VM restaurée la nuit) et 2 (cache désactivé)
> **Voir aussi** :
> [`02-sequence-pull-request-check.md`](02-sequence-pull-request-check.md),
> [`../forgejo/08-deployment.md`](../forgejo/08-deployment.md)

## Contexte

La forge tourne sur le Pi. Le runner qui rejouera `just check` tournera
dans une VM dédiée du Lenovo ST50 V2. C'est la cible : côté runner, rien
n'est installé au 2026-12-22.

Ce diagramme montre où tourne chaque pièce du runner, les zones de
confiance et les chemins réseau autorisés. Il omet l'intérieur de la
forge (voir [`../forgejo/08-deployment.md`](../forgejo/08-deployment.md)),
l'alerte hebdomadaire (ADR 0013, décision 6) et les menaces (voir le
[modèle de menaces](../../../security/threat-model-forgejo-runner.md)).

## Diagramme

```mermaid
---
title: dep — Forgejo CI (prod)
config:
  flowchart:
    wrappingWidth: 420
    subGraphTitleMargin:
      top: 4
      bottom: 28
---
flowchart TB
  subgraph trusted ["Zone de confiance"]
    dev["«device» PC de développement (propriétaire, agents)"]
    subgraph pi5 ["«device» Raspberry Pi 5"]
      subgraph dockerpi ["«executionEnvironment» Docker"]
        caddy["«artifact» caddy (bloc tailnet_only)"]
        fj["«artifact» forgejo rootless (Actions activé)"]
        others["«artifact» autres services du Pi"]
      end
      data["«artifact» base et volumes de Forgejo"]
      timer["«artifact» timer d'enregistrement du runner"]
    end
  end

  subgraph lenovo ["«device» Lenovo ST50 V2"]
    subgraph pve ["Proxmox VE (pare-feu)"]
      subgraph vm ["VM du runner : zone non fiable"]
        runner["«artifact» forgejo-runner one-job (éphémère, par dépôt)"]
        subgraph dockervm ["«executionEnvironment» Docker"]
          job["«artifact» conteneur du job (éphémère)"]
        end
      end
    end
  end

  inet(["Internet (images, outils, actions)"])
  lan["«device» Autres hôtes du LAN"]

  dev -->|"HTTPS :443 (pull request, fusion)"| caddy
  dev -->|"SSH :2222 (git push)"| fj
  caddy -->|"HTTP :3000 (réseau proxy-forgejo)"| fj
  fj -->|"montage bind"| data
  timer -->|"docker exec : enregistre un runner éphémère"| fj
  timer -->|"SSH :22 (dépôt du secret, commande imposée)"| runner
  runner --->|"socket unix"| dockervm
  vm -->|"HTTPS :443 (forge)"| caddy
  vm -->|"HTTPS :443"| inet
  vm -..->|"refusé"| others
  vm -.->|"refusé : pare-feu Proxmox"| lan
  dev -->|"administration (chemin à choisir, #288)"| runner
```

Légende :

- flèche pleine = chemin autorisé, pointillé = chemin refusé ;
- la VM ne joint les autres services du Pi ni par l'ACL du tailnet, ni
  par Caddy, qui ne lui ouvre que le site de la forge ;
- la flèche d'administration vise la VM entière, pas le seul runner ;
- Proxmox VE et la VM sont des `«executionEnvironment»` ; leur
  stéréotype est ici, car Mermaid masque la seconde ligne du titre d'un
  cadre imbriqué ;
- la VM est elle aussi un nœud du tailnet : ce qui la sépare de la zone
  de confiance est son tag, pas l'appartenance au tailnet ;
- la flèche de la VM vers Caddy porte trois flux, tous vers
  `git.bb-homelab.local` : sondage et résultat (runner), checkout avec
  le jeton du job (conteneur), images du registre Forgejo (démon
  Docker) ;
- le socket unix du démon Docker n'est jamais monté dans un job ;
- l'hôte Proxmox est de confiance lui aussi : son pare-feu bloque
  la VM vers ses propres ports d'administration.

## Notes

- **Trois verrous de sortie** : tag du tailnet, ACL limitée au Pi sur
  le port 443, refus Caddy sur tous les sites sauf la forge (ADR 0013,
  décision 7). L'ACL seule ne suffit pas : le port 443 sert tous les
  sites. Le port SSH :2222 reste fermé au runner, qui clone en HTTPS.
- **Refus Caddy** : à ajouter dans le bloc `tailnet_only`, pour que
  chaque nouveau site en hérite, mais avec sa propre condition et sans
  exception de chemin ; seul le site de la forge accepte le runner
  (#288). L'option globale `order respond before redir` du Caddyfile le
  fait passer avant les blocs `handle` d'un site (#329). Règle testée : [modèle de menaces](../../../security/threat-model-forgejo-runner.md).
- **Nom et certificat de la forge** : le runner, le démon Docker et le
  conteneur du job doivent résoudre `git.bb-homelab.local` et faire
  confiance à l'autorité interne de Caddy (#289).
- **Administration de la VM** : le playbook y entre depuis le PC, par un
  chemin distinct de la clé du Pi, à choisir dans #288.
- **Un seul port joignable par le tailnet** : SSH, depuis le Pi seul. Les
  conteneurs de job ne joignent aucun port de la VM. Le serveur de cache
  du runner, actif par défaut, est désactivé (ADR 0017, décision 2).
- **Identifiants présents dans la VM** : celui du runner et le jeton du
  job, valable le temps du run. Aucun secret de la forge, aucune session
  `docker login`.
- **Réenregistrement du runner** : Forgejo supprime un runner éphémère
  après son unique job. Un timer du Pi en enregistre un nouveau, avec un
  secret neuf qu'il dépose dans la VM. Le droit d'enregistrer ne quitte
  pas le Pi (ADR 0017, décision 1).
- **Remise à zéro** : l'état Docker est purgé entre les jobs (ADR 0016,
  manque 1). Proxmox restaure la VM chaque nuit à heure fixe, même
  pendant un job (ADR 0017, décision 1).
- **Évolution prévue** : quand Forgejo migrera sur le Lenovo, le runner
  gardera sa VM dédiée et les verrous suivront la forge (ADR 0013,
  décision 7).
