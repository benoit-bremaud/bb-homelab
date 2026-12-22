# dep — Forgejo CI — runner Forgejo Actions (prod)

> **Fonctionnalité** : issue #282 — modéliser le runner Forgejo CI
> (epic #262, phase 1)
> **ADR liés** : [ADR 0013](../../../decisions/0013-forgejo-actions-mirror-just-check.md)
> (miroir de `just check`),
> [ADR 0016](../../../decisions/0016-hardened-ci-baseline.md) (socle
> de CI durci)
> **Décisions capturées** : ADR 0013 décisions 2 (invariants de
> sécurité), 7 (VM dédiée, trois verrous de sortie), 8 (démon Docker
> dans la VM), 9 (runner enregistré par dépôt) ; ADR 0016 manque 1
> (runner éphémère)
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
l'alerte hebdomadaire (ADR 0013, décision 6) et les menaces (#283).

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
  subgraph trusted ["Zone de confiance : PC et Pi"]
    dev["«device» PC de développement (propriétaire, agents)"]
    subgraph pi5 ["«device» Raspberry Pi 5"]
      subgraph dockerpi ["«executionEnvironment» Docker"]
        caddy["«artifact» caddy (bloc tailnet_only)"]
        fj["«artifact» forgejo rootless (Actions activé)"]
        others["«artifact» autres services du Pi"]
      end
      data["«artifact» base et volumes de Forgejo"]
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
  runner --->|"socket unix"| dockervm
  vm -->|"HTTPS :443 (site de la forge seul)"| caddy
  vm -->|"HTTPS :443"| inet
  vm -.->|"refusé : ACL du tailnet et refus Caddy"| others
  vm -.->|"refusé : pare-feu Proxmox"| lan
```

Légende :

- flèche pleine = chemin autorisé, pointillé = chemin refusé ;
- Proxmox VE et la VM sont des `«executionEnvironment»` ; leur
  stéréotype est ici, car Mermaid masque la seconde ligne du titre d'un
  cadre imbriqué ;
- la VM est elle aussi un nœud du tailnet : ce qui la sépare de la zone
  de confiance est son tag, pas l'appartenance au tailnet ;
- la flèche de la VM vers Caddy porte trois flux, tous vers
  `git.bb-homelab.local` : sondage et résultat (runner), checkout avec
  le jeton du job (conteneur), images du registre Forgejo (démon
  Docker) ;
- le socket unix du démon Docker n'est jamais monté dans un job.

## Notes

- **Trois verrous de sortie** : tag du tailnet, ACL limitée au Pi sur
  le port 443, refus Caddy sur tous les sites sauf la forge (ADR 0013,
  décision 7). L'ACL seule ne suffit pas : le port 443 sert tous les
  sites. Le port SSH :2222 reste fermé au runner, qui clone en HTTPS.
- **Refus Caddy** : à ajouter dans le bloc `tailnet_only`, pour que
  chaque nouveau site en hérite, mais avec sa propre condition. Le
  filtre actuel laisse passer tout le tailnet et ouvre les chemins de
  santé. Aucune exception de chemin pour le runner ; seul le site de la
  forge l'accepte (#288).
- **Nom et certificat de la forge** : le runner, le démon Docker et le
  conteneur du job doivent résoudre `git.bb-homelab.local` et faire
  confiance à l'autorité interne de Caddy (#289).
- **Aucun port joignable hors de la VM** : le runner ouvre par défaut un
  serveur de cache, sur un port aléatoire accessible aux jobs. À
  désactiver ou à cloisonner, à cause du risque d'empoisonnement du
  cache (#283, #289).
- **Identifiants présents dans la VM** : celui du runner et le jeton du
  job, valable le temps du run. Aucun secret de la forge, aucune session
  `docker login`.
- **Point ouvert : réenregistrement du runner.** Forgejo supprime un
  runner éphémère après son unique job : le relancer exige un nouvel
  enregistrement. L'ADR 0013 (décision 9) prévoit un jeton saisi à la
  main, l'ADR 0016 (manque 1) un simple relancement par un service.
  L'identifiant qui permettrait de l'automatiser ne doit pas être
  lisible par un job. À trancher dans #283, avant le playbook (#289).
- **Remise à zéro entre jobs** : un runner éphémère ne nettoie ni l'état
  Docker ni le cache de la VM (ADR 0016, manque 1).
- **Évolution prévue** : quand Forgejo migrera sur le Lenovo, le runner
  gardera sa VM dédiée et les verrous suivront la forge (ADR 0013,
  décision 7).
