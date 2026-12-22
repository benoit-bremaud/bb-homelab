# Claude Code Remote Control sur le Pi

Exécute sur le Pi 5 les sessions Claude Code pilotées depuis le web, le
mobile ou le bureau (`claude remote-control`, machine `bb-homelab`,
issue #339). Les choix sont dans
l'[ADR 0015](../../docs/decisions/0015-claude-code-remote-control.md)
et l'[ADR 0017](../../docs/decisions/0017-claude-runner-two-sessions.md),
l'architecture dans le
[diagramme de déploiement](../../docs/architecture/diagrams/claude-runner/08-deployment.md).

Ce service ne tourne pas dans Docker : c'est une unité systemd sous
l'utilisateur dédié `claude-runner`.

## Fichiers

| Fichier | Installé en | Rôle |
| --- | --- | --- |
| [`claude-runner.service`](claude-runner.service) | `/etc/systemd/system/` | Unité durcie de Remote Control |
| [`tinyproxy.conf`](tinyproxy.conf) | `/etc/tinyproxy/tinyproxy.conf` | Proxy de sortie, `127.0.0.1:8888` |
| [`tinyproxy-filter`](tinyproxy-filter) | `/etc/tinyproxy/filter` | Liste blanche des domaines |
| [`claude-runner-firewall.nft`](claude-runner-firewall.nft) | `/etc/claude-runner/firewall.nft` | Boucle locale limitée à tinyproxy pour l'UID du service |
| [`claude-runner-firewall.service`](claude-runner-firewall.service) | `/etc/systemd/system/` | Charge la règle avant le service |
| [`install-claude.sh`](install-claude.sh) | lancé depuis le dépôt | Binaire Claude Code épinglé et vérifié |

Hors git, sur le Pi seulement : la connexion claude.ai du propriétaire,
dans `/srv/claude-runner/.claude/.credentials.json` (`0600`, propriété
de `claude-runner`), créée une fois à la main (étape 4).

## Ce que le service peut et ne peut pas faire

- **Sorties réseau** : `IPAddressDeny=any` sauf `localhost`, et une
  règle nftables sur l'UID du service qui ne laisse sur la boucle locale
  que le port 8888 (n8n, Home Assistant, Caddy… restent fermés). Le seul
  chemin est tinyproxy, en `CONNECT` vers le port 443 de
  `api.anthropic.com`, `claude.ai` et `platform.claude.com`.
- **Fichiers** : écriture dans `/srv/claude-runner` seulement ; `/home`,
  `/root`, le reste de `/srv`, `/mnt` (données des services), Docker et
  Tailscale sont masqués ; les processus des autres utilisateurs sont
  invisibles (`ProtectProc=invisible`).
- **Sessions** : dans `/srv/claude-runner/work` seulement, deux à la
  fois au plus (`--capacity 2` : une pour le propriétaire, une pour la
  tâche programmée mensuelle), visibles dans le seul compte du
  propriétaire.
- **Dépôts** : aucun pour l'instant, ni jeton git ni accès GitHub ou
  Forgejo. Ajouter un dépôt est une étape séparée (issue dédiée).
- **Aucun dépôt employeur** (`~/Documents/01_work`) sans l'accord de
  l'employeur.

## Installation (une fois)

Préconditions :

- Abonnement claude.ai Pro, Max, Ultra, Team ou Enterprise (pas de clé
  d'API).
- `free -h` : au moins 2 Gio disponibles (`MemoryMax=2G`, au lieu des
  4 Gio de la documentation : les gros builds peuvent échouer).

Toutes les commandes se lancent sur le Pi, une à la fois, depuis
`~/bb-homelab` à jour sur `main`.

1. Paquets :

   ```bash
   sudo apt install -y tinyproxy git curl gpg jq nftables
   ```

   Laisser `nftables.service` désactivé : son `/etc/nftables.conf`
   commence par `flush ruleset`, qui effacerait la règle du service sans
   l'arrêter.

2. Utilisateur et dossier de travail :

   ```bash
   sudo useradd --system --home-dir /srv/claude-runner --create-home --shell /usr/sbin/nologin claude-runner
   ```

   ```bash
   sudo install -d -o claude-runner -g claude-runner -m 700 /srv/claude-runner/work
   ```

3. Binaire Claude Code, version épinglée :

   ```bash
   sudo services/claude-runner/install-claude.sh stable
   ```

   Le script refuse une version sous 2.1.345 (testée sur le Pi). S'il ne trouve pas
   d'entrée `linux-arm64` dans le manifeste, s'arrêter là.

4. Connexion claude.ai et confiance dans le dossier, à la main :

   ```bash
   sudo -u claude-runner -H env DISABLE_AUTOUPDATER=1 bash -c 'cd /srv/claude-runner/work && claude'
   ```

   Choisir **Claude account with subscription**, ouvrir l'URL sur le PC,
   coller le code dans le terminal du Pi (jamais dans un chat), répondre
   **Yes** à la confiance dans le dossier, puis `/exit`.

5. Premier lancement, à la main, pour répondre `y` à **Enable Remote
   Control?** :

   ```bash
   sudo -u claude-runner -H env DISABLE_AUTOUPDATER=1 bash -c 'cd /srv/claude-runner/work && claude remote-control --name bb-homelab --capacity 2'
   ```

   Ne lancer aucune session pendant cette étape (ni proxy ni filtre
   actifs) : Ctrl+C dès que `bb-homelab · work` s'affiche.

6. Proxy de sortie :

   ```bash
   sudo install -m 644 services/claude-runner/tinyproxy.conf /etc/tinyproxy/tinyproxy.conf
   ```

   ```bash
   sudo install -m 644 services/claude-runner/tinyproxy-filter /etc/tinyproxy/filter
   ```

   ```bash
   sudo systemctl restart tinyproxy
   ```

   ```bash
   curl -sS -o /dev/null -w '%{http_code}\n' -x http://127.0.0.1:8888 https://api.anthropic.com/
   ```

   Attendu : un code HTTP (404). Puis `https://example.com/` par le
   même proxy doit échouer (`CONNECT tunnel failed, response 403`).

7. Règle de boucle locale et unités :

   ```bash
   sudo install -d -m 755 /etc/claude-runner
   ```

   ```bash
   sudo install -m 644 services/claude-runner/claude-runner-firewall.nft /etc/claude-runner/firewall.nft
   ```

   ```bash
   sudo install -m 644 services/claude-runner/claude-runner-firewall.service services/claude-runner/claude-runner.service /etc/systemd/system/
   ```

   ```bash
   sudo systemctl daemon-reload
   ```

   ```bash
   sudo systemctl enable --now claude-runner-firewall claude-runner
   ```

   ```bash
   journalctl -u claude-runner -f
   ```

   Attendu : `bb-homelab · work`, sans erreur. Si le service s'arrête
   faute de terminal, voir Dépannage. Aucun avertissement BPF ou
   pare-feu : `journalctl -u claude-runner -b | grep -i 'bpf\|firewall'`
   doit être vide, sinon `IPAddressDeny` ne s'applique pas.

## Vérification

1. claude.ai/code, **Cloud ▾ → Other machines** : `bb-homelab` est
   listé.
2. Session de test dans `bb-homelab`. Dans la session :
   - `hostname` renvoie le nom du Pi ;
   - `id -un` renvoie `claude-runner` ;
   - `pwd` renvoie `/srv/claude-runner/work` ;
   - `ls /mnt/appdata /home` échoue ;
   - `ls /srv` ne montre que `claude-runner` ;
   - `curl -m 5 https://example.com` échoue (403 du proxy) ;
   - `curl --noproxy '*' -m 5 https://1.1.1.1` échoue à la connexion
     (`IPAddressDeny`) ;
   - `curl -m 3 http://127.0.0.1:5678/` échoue (règle nftables, n8n).

## Connexion claude.ai

- Le jeton de connexion vit dans `~/.claude/.credentials.json` de
  `claude-runner` ; les sessions peuvent le lire (même UID).
- Ce jeton donne accès au compte entier, y compris aux autres machines
  Remote Control du propriétaire : ne pas activer Remote Control sur une
  machine qui porte des dépôts employeur tant que ce jeton vit sur le Pi.
- En cas de doute : sur claude.ai, se déconnecter de tous les appareils
  et changer l'accès au compte (chemin de révocation du jeton non
  documenté, à vérifier), puis refaire l'étape 4 et
  `sudo systemctl restart claude-runner`.
- Si le service journalise une erreur de connexion, refaire l'étape 4.

## Mise à jour et retour arrière

```bash
sudo services/claude-runner/install-claude.sh <version>
```

```bash
sudo systemctl restart claude-runner
```

La session en cours est interrompue : redémarrer hors session. Les
versions précédentes restent dans `/usr/local/lib/claude-code/` ;
retour arrière :
`sudo ln -sfn /usr/local/lib/claude-code/<ancienne>/claude /usr/local/bin/claude`
puis redémarrage. Garder les deux dernières versions, supprimer les
autres. `DISABLE_AUTOUPDATER=1` empêche toute mise à jour automatique ;
supprimer toute copie installée par erreur sous
`/srv/claude-runner/.local`.

## Surveillance

Un moniteur **Push** Uptime Kuma `claude-runner` (intervalle 600 s,
notification `BB Infra Alerts`) reçoit un signal d'une tâche cron de
l'utilisateur d'administration, sur le patron de
[DISK-ALERT.md](../../storage/DISK-ALERT.md). Le signal ne part que si
l'unité est active **et** n'a pas redémarré depuis la dernière
vérification manuelle : un serveur bloqué hors ligne sort au bout de
10 min et redémarre, ce qui coupe le signal.

```cron
*/5 * * * * n=$(systemctl show -p NRestarts --value claude-runner); f=/home/benoit/.cache/claude-runner-nrestarts; { [ -f "$f" ] && [ "$n" -ge "$(cat "$f")" ]; } || echo "$n" > "$f"; [ "$n" = "$(cat "$f")" ] && systemctl is-active --quiet claude-runner && curl -fsS -m 10 "$(cat /home/benoit/.config/bb-homelab/kuma-push-claude-runner)?status=up" >/dev/null
```

Après une alerte : lire `journalctl -u claude-runner`, corriger, puis
réarmer avec `rm /home/benoit/.cache/claude-runner-nrestarts`. Un
redémarrage du Pi ou du service remet le compteur à zéro : la tâche
reprend alors ce zéro comme référence.

## Sauvegarde

Rien à sauvegarder sur le Pi : `/srv/claude-runner/work` est un bac à
sable, et la connexion se refait à l'étape 4. La configuration vit dans
ce dépôt. `/srv` n'entre pas dans la sauvegarde nocturne.

## Retrait

1. claude.ai → **Settings** : fermer les sessions actives du compte.
2. Sur le Pi :

   ```bash
   sudo systemctl disable --now claude-runner claude-runner-firewall tinyproxy
   sudo rm /etc/systemd/system/claude-runner.service /etc/systemd/system/claude-runner-firewall.service
   sudo rm -rf /etc/claude-runner
   sudo systemctl daemon-reload
   sudo userdel --remove claude-runner
   sudo rm -rf /usr/local/lib/claude-code /usr/local/bin/claude
   sudo apt purge tinyproxy
   sudo rm -rf /etc/tinyproxy
   ```

## Dépannage

- `Workspace not trusted` : refaire l'étape 4.
- Le service s'arrête sans terminal : la documentation ne garantit pas
  le fonctionnement sans TTY (vérifié en 2.1.345) ; revenir à la version
  précédente et ouvrir une issue.
- `Proxy refused to open a tunnel: 403 Filtered` sur un connecteur
  claude.ai : normal, les connecteurs sont hors liste blanche.
- Le service s'arrête après une coupure réseau d'environ 10 min :
  normal, `Restart=always` le relance au bout de 30 s.
- `403` dans `journalctl -u tinyproxy` : un domaine manque à la liste
  blanche ; l'ajouter dans `tinyproxy-filter` par PR, jamais en direct.
- `memory is running out` : les sessions approchent `MemoryMax`. Lenteur
  au-delà de 1,5 Gio (`MemoryHigh`, sans swap), processus tué à 2 Gio.
