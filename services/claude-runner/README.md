# Runner Claude Code auto-hébergé

Exécute sur le Pi 5 les sessions Claude Code lancées depuis le web, le
mobile ou le bureau (environnement `bb-homelab`, issue #339). Le choix
d'isolement est dans l'[ADR 0015](../../docs/decisions/0015-claude-code-self-hosted-runner.md),
l'architecture dans le
[diagramme de déploiement](../../docs/architecture/diagrams/claude-runner/08-deployment.md).

Ce service ne tourne pas dans Docker : c'est une unité systemd sous
l'utilisateur dédié `claude-runner`.

## Fichiers

| Fichier | Installé en | Rôle |
| --- | --- | --- |
| [`claude-runner.service`](claude-runner.service) | `/etc/systemd/system/` | Unité durcie du runner |
| [`tinyproxy.conf`](tinyproxy.conf) | `/etc/tinyproxy/tinyproxy.conf` | Proxy de sortie, `127.0.0.1:8888` |
| [`tinyproxy-filter`](tinyproxy-filter) | `/etc/tinyproxy/filter` | Liste blanche des domaines |
| [`install-claude.sh`](install-claude.sh) | lancé depuis le dépôt | Binaire Claude Code épinglé et vérifié |

Hors git, sur le Pi seulement :

- `/etc/claude/environment-secret` : clé d'environnement, `root:root 0600`.
  systemd en donne une copie au seul service (`LoadCredential`).
- `/etc/claude/runner.env` : `SELF_HOSTED_RUNNER_LOCK_TO_ACCOUNT=<compte du
  propriétaire>`, `root:root 0600`.

## Ce que le runner peut et ne peut pas faire

- **Sorties réseau** : `IPAddressDeny=any` sauf `localhost`. Le seul
  chemin est tinyproxy, en `CONNECT` vers le port 443 de
  `api.anthropic.com`. git passe par le proxy git d'Anthropic
  (`--use-anthropic-git-proxy`), en WebSocket vers ce même hôte : aucun
  jeton git sur le Pi.
- **Fichiers** : écriture dans `/srv/claude-runner` seulement ;
  `/home`, `/root`, `/mnt` (données des services), le socket Docker et
  `/etc/claude` sont masqués.
- **Comptes** : verrouillé sur le compte du propriétaire
  (`--lock-to-account`), une session à la fois (`--capacity 1`), session
  tuée après 12 h.
- **Dépôts** : github.com seulement. Aucun dépôt employeur
  (`~/Documents/01_work`) sans l'accord de l'employeur.
- **Forgejo** : non joignable. Les sessions du sélecteur ne clonent que
  depuis GitHub, le proxy git d'Anthropic ne sert pas les autres hôtes,
  et la liste blanche exclut l'IP tailnet et le port 2222. Ouvrir
  Forgejo demanderait une session lancée en terminal avec
  `--git-ssh-rewrite`, sans proxy git, et une clé SSH lisible par les
  sessions : à décider dans une issue dédiée.

## Installation (une fois)

Préconditions :

- Plan Team ou Enterprise, interrupteur **Allow self-hosted
  environments** actif, environnement `bb-homelab` créé et sa clé dans
  le gestionnaire de mots de passe.
- Compte GitHub connecté à claude.ai (le proxy git utilise son jeton
  OAuth).
- `free -h` : au moins 4 Gio disponibles (`MemoryMax=4G`).

Toutes les commandes se lancent sur le Pi, depuis `~/bb-homelab` à jour
sur `main`.

1. Paquets et utilisateur :

   ```bash
   sudo apt install -y tinyproxy git curl gpg jq
   sudo useradd --system --home-dir /srv/claude-runner --create-home --shell /usr/sbin/nologin claude-runner
   sudo install -d -o claude-runner -g claude-runner -m 700 /srv/claude-runner/work
   ```

   `git --version` doit donner 2.32 ou plus (proxy git).

2. Binaire Claude Code, version épinglée :

   ```bash
   sudo services/claude-runner/install-claude.sh stable
   claude self-hosted-runner --help | head -5
   ```

   L'aide doit décrire le runner (2.1.341 ou plus pour
   `--health-host`). Si le script ne trouve pas d'entrée `linux-arm64`
   dans le manifeste, arm64 n'est pas publié : s'arrêter là.

3. Proxy de sortie :

   ```bash
   sudo install -m 644 services/claude-runner/tinyproxy.conf /etc/tinyproxy/tinyproxy.conf
   sudo install -m 644 services/claude-runner/tinyproxy-filter /etc/tinyproxy/filter
   sudo systemctl restart tinyproxy
   curl -sS -o /dev/null -w '%{http_code}\n' -x http://127.0.0.1:8888 https://api.anthropic.com/   # 404 attendu : tunnel ouvert
   curl -sS -o /dev/null -x http://127.0.0.1:8888 https://example.com/ ; echo "exit $?"           # échec attendu : 403 du proxy
   ```

4. Clé et compte, saisis par le propriétaire (coller la valeur, puis
   Ctrl-D ; rien ne s'affiche) :

   ```bash
   sudo install -d -m 700 /etc/claude
   (umask 077; sudo tee /etc/claude/environment-secret >/dev/null)
   (umask 077; echo 'SELF_HOSTED_RUNNER_LOCK_TO_ACCOUNT=<adresse du compte claude.ai>' | sudo tee /etc/claude/runner.env >/dev/null)
   ```

5. Unité :

   ```bash
   sudo install -m 644 services/claude-runner/claude-runner.service /etc/systemd/system/
   sudo systemd-analyze verify /etc/systemd/system/claude-runner.service
   sudo systemctl daemon-reload
   sudo systemctl enable --now claude-runner
   journalctl -u claude-runner -f
   ```

   Attendu : `Registered: runner_id=…` puis la ligne qui donne le temps
   d'arrêt (`This runner needs up to …s`, à garder sous les 90 s de
   `TimeoutStopSec`).

## Vérification

1. `curl -s http://127.0.0.1:8089/healthz | jq` : `status` `ok`,
   `connected` `true`, `last_poll_age_ms` sous 60000.
2. Depuis un autre poste du tailnet, `curl -m 5 http://<IP tailnet>:8089/healthz`
   doit échouer.
3. claude.ai, **Cloud environments** : `bb-homelab` est **Healthy**.
4. Session de test depuis le sélecteur **New session in → bb-homelab**
   sur un dépôt GitHub personnel. Le journal du runner montre
   `Picked up session <id>`. Dans la session :
   - `hostname` renvoie le nom du Pi ;
   - `id -un` renvoie `claude-runner` ;
   - `ls /mnt/appdata /home` échoue ;
   - `curl -m 5 https://example.com` échoue.

## Rotation de la clé (365 jours au plus)

1. claude.ai, environnement `bb-homelab`, onglet **Configuration** :
   **Issue new key** ; ranger la nouvelle clé dans le gestionnaire de
   mots de passe.
2. Sur le Pi, réécrire `/etc/claude/environment-secret` (étape 4 de
   l'installation), puis `sudo systemctl restart claude-runner` et
   vérifier `Registered`.
3. Seulement ensuite, **Revoke** l'ancienne clé sur le même onglet. Un
   runner resté sur l'ancienne clé journalise `poll auth failed` et
   s'arrête.

En cas de fuite : révoquer d'abord, puis suivre la procédure de
rotation de `.claude/rules/security-invariants.md`.

## Mise à jour et retour arrière

```bash
sudo services/claude-runner/install-claude.sh <version>
sudo systemctl restart claude-runner
```

La session en cours est interrompue : redémarrer hors session. Les
versions précédentes restent dans `/usr/local/lib/claude-code/` ;
retour arrière :
`sudo ln -sfn /usr/local/lib/claude-code/<ancienne>/claude /usr/local/bin/claude`
puis redémarrage. Garder les deux dernières versions, supprimer les
autres.

## Surveillance

`/healthz` n'écoute que sur `127.0.0.1:8089` : Uptime Kuma, dans
Docker, ne le joint pas. Un moniteur **Push** `claude-runner`
(intervalle 600 s, notification `BB Infra Alerts`) reçoit un signal
d'une tâche cron de l'utilisateur d'administration, sur le patron de
[DISK-ALERT.md](../../storage/DISK-ALERT.md) :

```cron
*/5 * * * * curl -fsS -m 5 http://127.0.0.1:8089/healthz | jq -e '.last_poll_age_ms != null and .last_poll_age_ms < 60000' >/dev/null && curl -fsS -m 10 "$(cat /home/benoit/.config/bb-homelab/kuma-push-claude-runner)?status=up" >/dev/null
```

Ne pas redémarrer sur un seul `connected: false` : l'alerte vient de
`last_poll_age_ms`.

## Sauvegarde

Rien à sauvegarder sur le Pi : `/srv/claude-runner/work` ne contient
que des clones et l'état des sessions, reconstruits à la demande. Le
travail non poussé est perdu à la reprise d'une session : pousser la
branche. La clé vit dans le gestionnaire de mots de passe, la
configuration dans ce dépôt. `/srv` n'entre pas dans la sauvegarde
nocturne.

## Retrait

1. claude.ai : révoquer la clé, puis supprimer l'environnement si plus
   utilisé.
2. Sur le Pi :

   ```bash
   sudo systemctl disable --now claude-runner tinyproxy
   sudo rm /etc/systemd/system/claude-runner.service /etc/claude/environment-secret /etc/claude/runner.env
   sudo systemctl daemon-reload
   sudo userdel --remove claude-runner
   sudo rm -rf /usr/local/lib/claude-code /usr/local/bin/claude
   sudo apt purge tinyproxy
   ```

## Dépannage

- `error:` au démarrage : options ou clé illisible ; voir
  `journalctl -u claude-runner -b`.
- `SSE connect failed` ou `SSE liveness timeout` : le proxy coupe le
  flux ; vérifier `Timeout 3600` dans tinyproxy.
- `403` dans `journalctl -u tinyproxy` : un domaine manque à la liste
  blanche ; l'ajouter dans `tinyproxy-filter` par PR, jamais en direct.
- `memory is running out` : la session approche `MemoryMax`.
- `claude self-hosted-runner doctor` donne un diagnostic local.
