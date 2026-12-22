# dep — Forgejo CI — runner Forgejo Actions (prod)

> **Fonctionnalité** : issue #282 — modéliser le runner Forgejo CI
> (epic #262, phase 1)
> **ADR liés** : ADR 0013 (Forgejo Actions comme miroir des recettes
> `just`), ADR 0011 (Forgejo comme forge git), ADR 0016 (socle CI
> durci)
> **Décisions capturées** : ADR 0013 décisions 2 (invariants de
> sécurité), 7 (VM dédiée sur le Lenovo, bridge isolé, trois verrous de
> sortie), 8 (démon Docker dans la VM), 9 (runner enregistré au niveau
> du dépôt)
> **Voir aussi** :
> [`02-sequence-pull-request-check.md`](02-sequence-pull-request-check.md),
> [`../forgejo/08-deployment.md`](../forgejo/08-deployment.md)

## Contexte

La forge Forgejo tourne sur le Pi. Le runner qui rejouera `just check`
tournera dans une VM dédiée du Lenovo ST50 V2, jamais sur le Pi. C'est
la cible : rien n'est installé côté runner au 2026-12-22.

Ce diagramme montre où tourne chaque pièce, les zones de confiance et
les seuls chemins réseau autorisés. Il ne redessine pas l'intérieur de
la forge (voir [`../forgejo/08-deployment.md`](../forgejo/08-deployment.md))
et ne traite pas des menaces (#283).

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
  subgraph trusted ["Zone de confiance : tailnet"]
    dev["«device» Poste du tailnet (propriétaire, agents)"]
    subgraph pi5 ["«device» Raspberry Pi 5"]
      subgraph dockerpi ["«executionEnvironment» Docker"]
        caddy["«artifact» caddy (bloc tailnet_only)"]
        fj["«artifact» forgejo rootless (Actions activé)"]
      end
      others["Autres sites et ports du Pi"]
      data["«artifact» base et volumes de Forgejo"]
    end
  end

  subgraph lenovo ["«device» Lenovo ST50 V2"]
    subgraph pve ["Proxmox VE «executionEnvironment»"]
      subgraph vm ["«device» VM du runner — zone non fiable"]
        runner["«artifact» forgejo-runner (enregistré par dépôt)"]
        subgraph dockervm ["«executionEnvironment» Docker"]
          job["«artifact» conteneur du job (éphémère)"]
        end
      end
    end
  end

  inet(["Internet (registres d'images, outils)"])
  lan["«device» Autres hôtes du LAN"]

  dev -->|"HTTPS :443 (pull request, fusion)"| caddy
  dev -->|"SSH :2222 (git push)"| fj
  caddy -->|"HTTP :3000 (réseau proxy-forgejo)"| fj
  fj --> data
  runner -->|"HTTPS :443 (sondage des jobs, statut)"| caddy
  runner -->|"socket Docker de la VM"| job
  job -->|"HTTPS :443 (checkout, jeton du job)"| caddy
  dockervm -->|"HTTPS :443 (images, outils)"| inet
  vm -.->|"refusé : ACL du tailnet et refus Caddy"| others
  vm -.->|"refusé : pare-feu Proxmox"| lan
```

Légende : flèche pleine = chemin autorisé, pointillé = chemin refusé.
La VM (`«device»` virtuel) est un nœud tagué du tailnet, sur un bridge
isolé derrière le pare-feu Proxmox. Les flux de la VM vers Caddy visent
le seul site `git.bb-homelab.local`. Le runner n'écoute sur aucun port :
toutes ses connexions sont sortantes.

## Notes

- **Trois verrous de sortie** (ADR 0013, décision 7) : la VM rejoint
  le tailnet comme nœud tagué ; la politique du tailnet n'autorise ce
  tag que vers le Pi, port 443, sans règle `*` qui le couvre ; Caddy
  refuse l'IP tailnet du runner sur tous les sites sauf
  `git.bb-homelab.local`, dans le bloc `tailnet_only` pour que chaque
  nouveau site en hérite.
- **Pas de SSH :2222 pour le runner** : le checkout passe par HTTPS
  avec le jeton du job ; l'ACL du tailnet ne lui ouvre que le port 443.
- **Isolement** : le bridge isolé et le pare-feu Proxmox coupent toute
  route vers le LAN, la base et les volumes de Forgejo. Le socket
  Docker d'un autre hôte n'est jamais monté (décision 8).
- **Secrets** : aucun secret sur la forge ni dans un workflow. Le job
  ne reçoit que le jeton du job, valable le temps du run.
  L'identifiant d'enregistrement du runner reste dans la VM ; le jeton
  d'enregistrement est saisi par le propriétaire, jamais commité
  (décision 9).
- **Accès au site de la forge depuis un job** : le conteneur doit
  résoudre `git.bb-homelab.local` et faire confiance à l'autorité
  interne de Caddy (`tls internal`) ; à régler dans le playbook (#289).
- **Ce qui reste local** : SonarQube, le scan de termes privés, Trivy
  sur les images, le déploiement et l'attestation (`just gate`,
  `just deploy`). Le runner ne fait jamais tourner ces étapes.
- **Prérequis** : Proxmox sur le Lenovo (dépôt privé
  `lenovo-st50v2-server`, issues 3 à 5), VM et playbook (#288, #289),
  `FORGEJO__actions__ENABLED=true` (#272), nettoyage de
  `.github/workflows/` (#314).
- **Évolution prévue** : quand Forgejo migrera sur le Lenovo, forge et
  runner partageront l'hyperviseur. Le runner garde sa VM dédiée sur
  le bridge isolé, et les verrous suivent la forge (même tag, même
  exception Caddy ou son équivalent).
- **Anti-pattern évité** : un runner en conteneur sur le Pi ou en mode
  `host`, qui donnerait aux jobs un accès à la forge, à ses données ou
  aux autres services.
