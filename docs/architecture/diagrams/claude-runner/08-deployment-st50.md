# dep — Claude Code Remote Control — VM sur le Lenovo ST50 V2 (cible)

> **Fonctionnalité** : issue #386 — déplacer Remote Control dans une VM
> **ADR liés** : ADR 0018 (VM dédiée), ADR 0015 (durcissement repris)
> **Décisions capturées** : VM sur un pont isolé, pare-feu Proxmox comme
> premier filtre, unité durcie et tinyproxy comme second, VM hors du
> tailnet, administration depuis l'hôte Proxmox

## Contexte

État cible, pas encore déployé. L'état actuel, sur le Pi, est dans
[08-deployment.md](08-deployment.md).

## Diagramme

```mermaid
flowchart TB
  owner["«device» Poste ou téléphone du propriétaire (claude.ai)"]
  api["«node» api.anthropic.com, claude.ai, platform.claude.com :443"]
  lan["«node» Réseau local, Pi, tailnet, autres VM"]
  net["«node» Miroirs Debian, installation, heure, Quad9"]

  subgraph st50 ["«device» Lenovo ST50 V2"]
    admin["«artifact» SSH et interface web de l'hôte"]
    fw["«artifact» pare-feu Proxmox de la VM (Internet seul, sans IPv6)"]
    subgraph vm ["VM Debian 13"]
      subgraph unit ["claude-runner.service"]
        server["«artifact» claude remote-control --capacity 2"]
        session["«artifact» sessions Claude Code (processus fils)"]
      end
      nft["«artifact» table nftables inet claude_runner"]
      proxy["«artifact» tinyproxy 127.0.0.1:8888 (CONNECT 443, liste blanche)"]
      system["«artifact» système de la VM (mises à jour, DNS)"]
      work["«artifact» /srv/claude-runner/work (bac à sable)"]
      creds["«artifact» ~/.claude/.credentials.json (0600)"]
    end
  end

  owner -->|"HTTPS"| api
  server -->|"lance"| session
  server -->|"HTTPS via proxy"| proxy
  session -->|"inférence via proxy"| proxy
  proxy -->|"HTTPS :443"| fw
  fw -->|"HTTPS :443"| api
  system -->|"80, 443, 123, 53"| fw
  fw -->|"80, 443, 123, 53"| net
  session -->|"lecture-écriture"| work
  creds -.->|"lu au démarrage"| server
  nft -.->|"filtre"| unit
  admin -->|"SSH, surveillance"| vm
  fw -.-x|"refusé"| lan
  fw -.-x|"refusé"| admin
```

## Notes

- **Cadres** : le Lenovo tourne sous Proxmox VE. La VM et l'unité sont
  des «executionEnvironment».
- **Dimensions** : VM à 4 vCPU et 6 Gio, sur un pont isolé en NAT ;
  unité plafonnée à 4,5 Gio.
- **Sens des flux** : tout part de la VM. Seul l'hôte Proxmox y entre :
  SSH et contrôle de l'unité pour Uptime Kuma.
- **Deux filtres** : tinyproxy limite les domaines pour les sessions ;
  le pare-feu Proxmox bloque les réseaux privés pour toute la VM.
- **Sauvegarde** : aucune ; la VM se reconstruit, puis la connexion
  claude.ai se refait à la main.
