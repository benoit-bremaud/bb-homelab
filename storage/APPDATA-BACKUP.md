# Sauvegarde des données Caddy, Uptime Kuma, PopCornTV, Jellyfin, Forgejo et Saint-Thomas

Sauvegarde nocturne de la PKI Caddy, des données Uptime Kuma, de la base
PopCornTV (#240), de la configuration Jellyfin, de tout l'état de
Forgejo (#260) et du dossier de données privées Saint-Thomas (#348),
avec la procédure de restauration (issue #138).

> **Jellyfin : sauvegarde suspendue depuis le 2026-11-05.** Le service est
> arrêté en attendant PopCornTV ; sa ligne cron (`20 3 * * *`, ci-dessous)
> est retirée du crontab du Pi et le moniteur `backup-jellyfin` est en
> pause. La dernière archive date de la nuit du 2026-11-05. Remettre la
> ligne et réactiver le moniteur si le service est relancé. Jellyfin est
> retiré deux semaines après la bascule vers PopCornTV.

## Ce qui est sauvegardé

| Service | Conteneur | Chemin sauvegardé | Contenu | Dossier d'archive |
|---|---|---|---|---|
| `caddy` | `bb-homelab-caddy` | `/data` | CA interne (racine + intermédiaire), certificats émis | `data/` |
| `uptime-kuma` | `bb-homelab-uptime-kuma` | `/app/data` | `kuma.db` (moniteurs, notifications, historique) | `app_data/` |
| `popcorntv` | `bb-homelab-popcorntv` | `/app/data` | base SQLite (comptes, bibliothèques, progression) | `app_data/` |
| `jellyfin` | `bb-homelab-jellyfin` | `/config` | bibliothèques, utilisateurs, réglages | `config/` |
| `forgejo` | `bb-homelab-forgejo` | `/var/lib/gitea` | dépôts git, base SQLite, `app.ini`, clé d'hôte SSH | `var_lib_gitea/` |

Non sauvegardés : `/config` de Caddy (régénéré au démarrage), `/cache` de
Jellyfin et `/app/cache` de PopCornTV (reconstructibles) et les médias
(`/mnt/appdata/media`, ex-`/mnt/appdata/jellyfin/media`).

Perdre la CA Caddy oblige à refaire confiance à la nouvelle racine sur
chaque client ; l'archive `caddy` contient donc la **clé privée de la CA**.
Elle est en `chmod 600` sur le Pi comme sur le PC : ne jamais la copier
ailleurs en clair.

L'archive `forgejo` contient tous les dépôts et `custom/conf/app.ini`
(jetons internes, copie de `FORGEJO_SECRET_KEY`) : même règle.

## Fonctionnement

[`scripts/appdata-backup.sh`](scripts/appdata-backup.sh) met le conteneur en
pause (une à deux secondes), copie les chemins avec `docker cp -a`, relance
le conteneur, puis écrit une archive atomique `~/backups/<service>/<service>-AAAA-MM-JJ_HHMMSS.tar.gz`
et garde les 7 dernières (`KEEP`). La pause rend cohérents la base SQLite
et son WAL. `docker cp` passe par le démon Docker : `benoit` lit les
dossiers appartenant à root sans `sudo`.

Une exécution réussie envoie un ping au moniteur Push Uptime Kuma du service ;
le PC récupère ensuite les archives (voir [OFFPI-COPY.md](OFFPI-COPY.md)).

## Installation sur le Pi (une fois)

1. Dans Uptime Kuma, créer les moniteurs **Push** : `backup-caddy`,
   `backup-uptime-kuma`, `backup-popcorntv`, `backup-jellyfin`,
   `backup-forgejo`, `backup-penpot`, intervalle `93600` s, 0 retry,
   notification `BB Infra Alerts` (même réglage que `backup-n8n`).
2. Enregistrer chaque URL hors de git :

   ```bash
   install -d -m 700 ~/.config/bb-homelab
   (umask 077; printf '%s' '<URL push>' > ~/.config/bb-homelab/kuma-push-caddy)
   ```

   Idem pour `kuma-push-uptime-kuma`, `kuma-push-popcorntv`,
   `kuma-push-jellyfin`, `kuma-push-forgejo` et `kuma-push-penpot`.
3. Ajouter à `crontab -e`, décalé après n8n (03:00) et Vaultwarden (03:05) :

   ```cron
   10 3 * * * mkdir -p /home/benoit/backups/caddy && KUMA_PUSH_URL="$(cat /home/benoit/.config/bb-homelab/kuma-push-caddy)" /home/benoit/bb-homelab/storage/scripts/appdata-backup.sh caddy bb-homelab-caddy /data >> /home/benoit/backups/caddy/backup.log 2>&1
   15 3 * * * mkdir -p /home/benoit/backups/uptime-kuma && KUMA_PUSH_URL="$(cat /home/benoit/.config/bb-homelab/kuma-push-uptime-kuma)" /home/benoit/bb-homelab/storage/scripts/appdata-backup.sh uptime-kuma bb-homelab-uptime-kuma /app/data >> /home/benoit/backups/uptime-kuma/backup.log 2>&1
   20 3 * * * mkdir -p /home/benoit/backups/jellyfin && KUMA_PUSH_URL="$(cat /home/benoit/.config/bb-homelab/kuma-push-jellyfin)" /home/benoit/bb-homelab/storage/scripts/appdata-backup.sh jellyfin bb-homelab-jellyfin /config >> /home/benoit/backups/jellyfin/backup.log 2>&1
   25 3 * * * mkdir -p /home/benoit/backups/popcorntv && KUMA_PUSH_URL="$(cat /home/benoit/.config/bb-homelab/kuma-push-popcorntv)" /home/benoit/bb-homelab/storage/scripts/appdata-backup.sh popcorntv bb-homelab-popcorntv /app/data >> /home/benoit/backups/popcorntv/backup.log 2>&1
   35 3 * * * mkdir -p /home/benoit/backups/forgejo && KUMA_PUSH_URL="$(cat /home/benoit/.config/bb-homelab/kuma-push-forgejo)" /home/benoit/bb-homelab/storage/scripts/appdata-backup.sh forgejo bb-homelab-forgejo /var/lib/gitea >> /home/benoit/backups/forgejo/backup.log 2>&1
   40 3 * * * mkdir -p /home/benoit/backups/penpot && KUMA_PUSH_URL="$(cat /home/benoit/.config/bb-homelab/kuma-push-penpot)" /home/benoit/bb-homelab/services/penpot/scripts/backup.sh >> /home/benoit/backups/penpot/backup.log 2>&1
   ```

   Forgejo passe après Immich (03:30, [BACKUP.md](../services/immich/BACKUP.md)).
   Penpot a son propre script (`pg_dump` plus assets, sans pause) :
   [README Penpot](../services/penpot/README.md#sauvegarde).

   La sauvegarde de Kuma met Kuma en pause : un ping reçu pendant ces
   secondes est retenté par `curl --retry 2`, d'où le décalage de 5 min.

## Vérifier une archive

```bash
A="$(ls -1t ~/backups/uptime-kuma/*.tar.gz | head -n1)"
T="$(mktemp -d)" && tar -xzf "$A" -C "$T"
python3 -c 'import sqlite3, sys; print(sqlite3.connect("file:" + sys.argv[1] + "?mode=ro", uri=True).execute("PRAGMA integrity_check").fetchone()[0])' \
  "$T/app_data/kuma.db"                                     # attendu : ok
rm -rf "$T"
tar -tzf "$(ls -1t ~/backups/caddy/*.tar.gz | head -n1)" | grep 'pki/authorities/local/root.key'
```

`sqlite3` n'est pas installé sur le Pi : la vérification passe par
`python3`, en lecture seule (`mode=ro`), pour qu'une base absente
échoue au lieu de créer un fichier vide qui répondrait `ok`.

Forgejo :

```bash
A="$(ls -1t ~/backups/forgejo/*.tar.gz | head -n1)"
T="$(mktemp -d)" && tar -xzf "$A" -C "$T"
python3 -c 'import sqlite3, sys; print(sqlite3.connect("file:" + sys.argv[1] + "?mode=ro", uri=True).execute("PRAGMA integrity_check").fetchone()[0])' \
  "$T/var_lib_gitea/data/gitea.db"                                   # attendu : ok
ls "$T/var_lib_gitea/git/repositories"                               # un dossier par utilisateur
test -s "$T/var_lib_gitea/custom/conf/app.ini" && echo "app.ini présent"
rm -rf "$T"
```

Pour tester une archive Kuma dans une instance jetable, la lancer avec
`--network none` : sinon elle sonde les services et envoie les alertes
Telegram comme l'instance réelle. Test du 2026-11-02 : `integrity_check`
ok, 10 moniteurs, compte existant (redirection vers `/dashboard`).

## Restauration

Précondition : le disque est monté (`mountpoint -q /mnt/appdata`). Les
compose utilisent `create_host_path: false`.

| Service | Dossier compose | Dossier d'archive | Cible sur l'hôte | Propriétaire |
|---|---|---|---|---|
| `caddy` | `services/caddy` | `data` | `/mnt/appdata/caddy/data` | `0:0` |
| `uptime-kuma` | `services/uptime-kuma` | `app_data` | `/mnt/appdata/uptime-kuma` | `1000:1000` |
| `popcorntv` | `services/popcorntv` | `app_data` | `/mnt/appdata/popcorntv/data` | `1000:1000` |
| `jellyfin` | `services/jellyfin` | `config` | `/mnt/appdata/jellyfin/config` | `0:0` |
| `forgejo` | `services/forgejo` | `var_lib_gitea` | `/mnt/appdata/forgejo` | `1000:1000` |

Exemple pour Uptime Kuma (remplacer les quatre valeurs pour un autre service) :

```bash
cd ~/bb-homelab/services/uptime-kuma
ARCHIVE=~/backups/uptime-kuma/uptime-kuma-2026-11-03_031500.tar.gz
SRC=app_data
DEST=/mnt/appdata/uptime-kuma
OWNER=1000:1000
case "${DEST}" in /mnt/appdata/?*) OK=1 ;; *) OK=0 ;; esac

if [ "${OK}" = 1 ] && mountpoint -q /mnt/appdata && test -d "${DEST}" && test -s "${ARCHIVE}" \
   && tar -tzf "${ARCHIVE}" "./${SRC}" >/dev/null; then
  docker compose down
  sudo find "${DEST}" -mindepth 1 -maxdepth 1 -exec rm -rf -- {} +
  sudo tar -xzf "${ARCHIVE}" -C "${DEST}" --strip-components=2 "./${SRC}"
  sudo chown -R -h "${OWNER}" "${DEST}"
  docker compose up -d
else
  echo "STOP: DEST invalide, disque non monté ou archive absente (${DEST}, ${ARCHIVE})"
fi
```

Le garde-fou refuse, avant d'effacer quoi que ce soit, toute cible hors
de `/mnt/appdata/<service>` et toute archive absente, vide, illisible ou
sans le dossier attendu ; et `chown -h` ne suit pas un lien symbolique
qui se trouverait dans l'archive.

Lancé sans root, `docker cp` écrit les fichiers au nom de `benoit`
(`1000`) : le `chown` remet le propriétaire d'origine.

**Caddy :** `0:0` est obligatoire, sinon Caddy ne démarre pas (voir le
[README Caddy](../services/caddy/README.md#durcissement-du-conteneur-131)).

Pour une archive copiée sur le PC, la renvoyer d'abord sur
le Pi avec `scp`.

**Forgejo :** `.env` doit porter la même `FORGEJO_SECRET_KEY` qu'au
moment de la sauvegarde. Après la restauration, ouvrir un dépôt dans le
navigateur, puis lancer `git ls-remote` en SSH depuis un client : la clé
d'hôte SSH est restaurée, aucun client ne voit d'alerte. Test de
restauration réussi le 2026-11-21 (premier déploiement, #260) ; à
refaire après chaque montée de version majeure, date et résultat dans
`PROJECT_LOG.md`.

Après une restauration Caddy, la CA est identique : aucun client n'a à
refaire confiance. Restaurer Caddy en dernier si plusieurs services sont
concernés, car c'est lui qui expose les autres.

Couper Caddy coupe aussi l'accès aux autres services : prévoir la
restauration depuis une session SSH Tailscale, qui ne passe pas par Caddy.

## Saint-Thomas (données privées, #348)

Le dossier de données privées Saint-Thomas (`/mnt/appdata/saint-thomas/data`,
propriétaire `10001`, modes `0700`/`0600`) a son propre script,
[`scripts/saint-thomas-backup.sh`](scripts/saint-thomas-backup.sh), différent
de `appdata-backup.sh` :

- **Root obligatoire** : `benoit` ne lit pas ce dossier. Le script tourne
  depuis le crontab de root, à partir d'une copie appartenant à root
  (`/usr/local/sbin/saint-thomas-backup`), et écrit dans
  `/var/backups/saint-thomas` (`0750 root:benoit`). `benoit` ne peut
  modifier ni le script ni le dossier : un compte `benoit` compromis ne
  devient pas root par ce biais.
- **Sans pause ni `docker cp`** : c'est un dossier de l'hôte, et l'application
  écrit chaque fichier de façon atomique (fichier temporaire puis
  renommage). Un `tar` du dossier contient des fichiers entiers ; le
  conteneur continue de tourner.
- **Exclus** : `secrets/` (les identifiants sont réémis, jamais archivés) et
  `model/` (retéléchargé). Seul `data/` entre dans l'archive.
- **Archives** : `saint-thomas-AAAA-MM-JJ_HHMMSS.tar.gz`, 7 gardées (`KEEP`,
  rotation par nom), `root:benoit` en `0640` : le PC les récupère
  ([OFFPI-COPY.md](OFFPI-COPY.md)) mais `benoit` ne peut ni les modifier ni
  les supprimer (le groupe `benoit` n'a que lui). Les propriétaires `10001`
  sont gardés en numérique dans l'archive. Le script refuse un dossier
  d'archives modifiable par un autre que root.
- **Alerte** : moniteur Push Uptime Kuma `backup-saint-thomas`, intervalle
  `93600` s (26 h), 0 retry, notification `BB Infra Alerts`. L'URL est lue
  par root dans un fichier de `benoit` : le script refuse une URL qui
  contient autre chose que les caractères d'une URL simple ; l'archive est
  faite quand même, seul le ping saute (Kuma alerte).

### Installation (une fois, sur le Pi)

Après le merge et `git -C ~/bb-homelab pull`, et avant que le PC ne passe
sur ce `main` (sinon sa copie nocturne échoue sur un dossier absent) :

```bash
sudo install -o root -g root -m 0755 /home/benoit/bb-homelab/storage/scripts/saint-thomas-backup.sh /usr/local/sbin/saint-thomas-backup
sudo install -d -o root -g benoit -m 0750 /var/backups/saint-thomas
sudo install -o root -g benoit -m 0640 /dev/null /var/backups/saint-thomas/backup.log
(umask 077; printf '%s' '<URL push>' > ~/.config/bb-homelab/kuma-push-saint-thomas)
```

Puis `sudo crontab -e` et ajouter, après Penpot (03:40) et avant le
traitement Saint-Thomas de 06:00 :

```cron
45 3 * * * KUMA_PUSH_URL="$(cat /home/benoit/.config/bb-homelab/kuma-push-saint-thomas)" /usr/local/sbin/saint-thomas-backup >> /var/backups/saint-thomas/backup.log 2>&1
```

Toute modification du script dans le dépôt demande de refaire le premier
`sudo install`.

### Test de restauration (une fois, à l'installation)

À un moment où l'application ne reçoit rien (sinon `diff` voit l'écart),
en lançant une archive à la main (`sudo` retire `KUMA_PUSH_URL` : pas de
ping) :

```bash
sudo /usr/local/sbin/saint-thomas-backup
A="$(ls -1t /var/backups/saint-thomas/saint-thomas-*.tar.gz | head -n1)"
sudo install -d -m 0700 /root/saint-thomas-restore-test
sudo tar --numeric-owner -xzf "$A" -C /root/saint-thomas-restore-test
sudo diff -r /root/saint-thomas-restore-test/data /mnt/appdata/saint-thomas/data && echo "restore: same files"
sudo find /root/saint-thomas-restore-test -mindepth 1 ! -uid 10001 -print
sudo rm -r /root/saint-thomas-restore-test
```

Attendu : `restore: same files`, et `find` n'affiche rien. Une vraie
restauration suit la procédure du dépôt de l'application (arrêt du
conteneur et du timer, remise en place avec le propriétaire `10001`).

### Risque accepté : SM-21

La copie du PC n'est pas chiffrée au repos : le disque du poste ne l'est
pas. C'est la mesure SM-21 du dépôt de l'application, encore ouverte.
Risque connu et accepté, il ne bloque pas cette sauvegarde.

## Capacité

Mesure du 2026-11-28 (#312), avant la migration des dépôts GitHub vers
Forgejo (#262) :

| Emplacement | Support | Libre | Occupation |
|---|---|---|---|
| `/mnt/appdata` (données Forgejo) | HDD USB 500 Go (458 Gio utiles) | 391 Gio | 11 % ; `forgejo/` 92 Mo |
| `/` (dont `~/backups`) | carte SD 32 Go (29 Gio) | 16 Gio | 44 % ; `backups/forgejo/` 228 Mo |

Après migration, Forgejo pèse environ 1,5 Go (1 148 Mo de dépôts
`benoit-bremaud`, 24 Mo `StudioB22`, plus pièces jointes et releases),
3 Go en doublant pour la croissance.

- Données : le HDD suffit largement.
- Sauvegardes : au pic, 8 archives (la rotation suit l'écriture) plus la
  copie non compressée dans `mktemp -d`, soit environ 13,5 Go aujourd'hui
  et 27 Go avec la marge (les packs git se compressent peu) : ne tient
  pas sur la carte SD, qui en plus réécrirait 3 Go par nuit. Verdict :
  déplacer `~/backups` et la copie temporaire sur le HDD avant la
  migration (#325).
- Copie sur le PC : sans rétention ([OFFPI-COPY.md](OFFPI-COPY.md)), elle
  grossirait d'environ 45 Go par mois ; rétention à ajouter dans #325.

## Limites

- La copie est bornée à 120 secondes (`appdata-backup.sh`). Si les dépôts
  Forgejo grossissent au-delà, la sauvegarde échoue, le conteneur reprend
  et le moniteur Push alerte : passer alors à `forgejo dump` ou à une
  copie par `rsync`. À vérifier sur le premier lot de dépôts migrés
  (#306).
- Le conteneur ne répond pas pendant la pause.
- Si `docker pause` échoue, le script redémarre le conteneur puis sort en
  erreur, sans archive ni ping : le moniteur Push alerte. Un gel du cgroup
  qui dépasse 10 s peut en effet laisser le conteneur figé alors que
  Docker le croit actif ; `docker unpause` est alors refusé. Incident du
  2026-12-16 : Kuma est resté figé cinq jours sans alerte (#344).
  Test : `bash storage/tests/appdata-backup-test.sh`.
