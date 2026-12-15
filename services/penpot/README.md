# services/penpot

Penpot, l'outil de design auto-hébergé du homelab, sur le tailnet via
`https://penpot.bb-homelab.local` (issue #255). Il sert aux études de
design des projets personnels et professionnels : un seul compte, une
équipe par projet, une clé MCP.

Schéma de déploiement :
[`08-deployment.md`](../../docs/architecture/diagrams/penpot/08-deployment.md).

## Stack

Version Penpot 2.19.3, chaque image épinglée par tag et digest dans le
compose. Tous les conteneurs : `cap_drop: [ALL]`, `no-new-privileges`,
256 pids, mémoire plafonnée sans swap.

| Conteneur | Image | Utilisateur | Mémoire | Rôle |
| --- | --- | --- | --- | --- |
| `bb-homelab-penpot-frontend` | `penpotapp/frontend` | `penpot` (1001) | 256 Mo, 2 CPU | application web, proxy vers `/api`, `/ws`, `/mcp/` |
| `bb-homelab-penpot-backend` | `penpotapp/backend` | `penpot` (1001) | 1,5 Go | API (JVM, tas à 60 % du plafond) |
| `bb-homelab-penpot-exporter` | `penpotapp/exporter` | `penpot` (1001) | 1,5 Go | exports PNG, SVG, PDF (Chromium), attente de rendu allongée ([Polices Google](#polices-google-dans-les-exports)) |
| `bb-homelab-penpot-mcp` | `penpotapp/mcp` | `node` | 256 Mo | serveur MCP multi-utilisateur |
| `bb-homelab-penpot-postgres` | `postgres:15.20` | 999 | 512 Mo | base de données |
| `bb-homelab-penpot-valkey` | `valkey/valkey:8.1.11` | 999 | 128 Mo | cache, sans persistance |
| `bb-homelab-penpot-mailpit` | `axllent/mailpit:v1.34` | 65534 | 64 Mo | boîte de réception des courriels |

- Mesuré au repos lors de l'essai local : ~1,5 Go au total.
- Le frontend n'est pas en lecture seule : son entrypoint réécrit sa
  configuration à chaque démarrage. Le quota de 2 CPU fixe le nombre de
  workers nginx ; sans lui, un worker par CPU de l'hôte dépasse 256 Mo.
- Pas d'admin-console (`disable-admin-console`).
- Données (bind-mount HDD, Pattern Y, `create_host_path: false`) :

  | Hôte | Conteneur | Contenu |
  | --- | --- | --- |
  | `/mnt/appdata/penpot/postgres` | `/var/lib/postgresql/data` | base PostgreSQL |
  | `/mnt/appdata/penpot/assets` | `/opt/data/assets` | images et fichiers importés |

- Réseaux :
  - `default`, **interne** : aucun accès Internet pour le backend,
    l'exporter, la base, le cache ni le serveur MCP ;
  - `bb-homelab-proxy-penpot`, partagé avec Caddy seul (ADR 0009) : le
    frontend (`penpot-frontend:8080`) et Mailpit (`penpot-mailpit:8025`).
    Aucun port publié.
- Instance fermée. Drapeaux (`PENPOT_FLAGS`) :

  | Drapeau | Effet |
  | --- | --- |
  | `disable-registration` | pas d'inscription libre ; entrée sur invitation (acceptation non testée) |
  | `enable-login-with-password`, `disable-login-with-oidc` | connexion par mot de passe seulement |
  | `enable-smtp` | courriels envoyés à Mailpit |
  | `enable-mcp` | le frontend sert `/mcp/` |
  | `enable-access-tokens` | le compte crée sa clé MCP |
  | `enable-prepl-server` | nécessaire à `manage.py` |
  | `disable-admin-console` | pas de console d'administration |

  La vérification des courriels et les cookies sécurisés restent actifs.
  Ne jamais ajouter `disable-email-verification` ni
  `disable-secure-session-cookies` : ils ne valent que pour une instance
  sur `localhost`.

### Courriels : Mailpit

Les invitations dans une équipe et les réinitialisations de mot de passe
partent par courriel. Mailpit les reçoit tous ; aucun ne quitte le Pi. Ils
se lisent sur `https://penpot.bb-homelab.local/mailpit/`, depuis le PC
d'administration seulement (`vev-xps-15-9530`, comme le `/admin` de
Vaultwarden) ; les autres appareils du tailnet reçoivent une 404. Ils
sont perdus au redémarrage de Mailpit (stockage en `/tmp`). Choix fait par MCDA dans l'issue #255 : Mailpit 410/500, pas de
SMTP 400/500, relais SMTP externe 295/500.

## Bootstrap

Sur le Pi (`ssh benoit@bb-homelab`), le disque appdata monté :

```bash
mountpoint -q /mnt/appdata || { echo "ERREUR : /mnt/appdata non monté"; exit 1; }

# 1. Dossiers de données, aux propriétaires des conteneurs, et dossier
#    des archives, attendu par la copie nocturne vers le PC.
sudo install -d -o 999 -g 999 -m 700 /mnt/appdata/penpot/postgres
sudo install -d -o 1001 -g 1001 -m 750 /mnt/appdata/penpot/assets
install -d -m 700 ~/backups/penpot

# 2. Réseau partagé avec Caddy (une fois)
docker network inspect bb-homelab-proxy-penpot >/dev/null 2>&1 \
  || docker network create bb-homelab-proxy-penpot

# 3. Configuration. Les secrets sont écrits dans .env sans jamais
#    s'afficher. Un .env existant n'est pas touché. La dernière ligne
#    doit répondre 2.
cd ~/bb-homelab/services/penpot
if [ -e .env ]; then
  echo ".env existe déjà : étape 3 ignorée"
else
  (umask 077; cp .env.example .env)
  sed -i '/^PENPOT_SECRET_KEY=/d; /^PENPOT_DB_PASSWORD=/d' .env
  printf 'PENPOT_SECRET_KEY=%s\nPENPOT_DB_PASSWORD=%s\n' \
    "$(openssl rand -hex 32)" "$(openssl rand -hex 24)" >> .env
fi
grep -cE '^(PENPOT_SECRET_KEY|PENPOT_DB_PASSWORD)=[0-9a-f]{48,}$' .env

# 4. Démarrage (le backend met jusqu'à 3 minutes à être prêt)
docker compose up -d
docker compose ps        # attendu : 7 conteneurs healthy
```

Copier `PENPOT_SECRET_KEY` et `PENPOT_DB_PASSWORD` dans le gestionnaire de
mots de passe. Changer `PENPOT_SECRET_KEY` déconnecte tout le monde et
invalide toutes les clés MCP.

Puis recréer Caddy (`services/caddy`, `docker compose up -d`) : il rejoint
le réseau et sert le site. Toutes les sondes Kuma tombent le temps du
redémarrage.

### Clients

Sur chaque client, ajouter à `/etc/hosts` :

```text
100.121.134.61  penpot.bb-homelab.local
```

La CA interne de Caddy doit être de confiance, comme pour les autres sites
([README Caddy](../caddy/README.md)).

## Comptes

Un seul compte, celui du propriétaire. Chaque projet consommateur a son
équipe dans ce compte, avec un ou plusieurs projets Penpot. Nouveau
projet : créer l'équipe, puis importer ses fichiers `.penpot` depuis le
tableau de bord.

Le premier compte se crée en CLI (sans `-p`, la commande demande le mot
de passe sans l'afficher ; l'enregistrer dans le gestionnaire de mots de
passe) :

```bash
docker exec -it bb-homelab-penpot-backend python3 manage.py create-profile \
  --skip-tutorial --skip-walkthrough -n <nom> -e <courriel>
```

Collaborateur : l'inviter dans l'équipe (Équipe → Membres → Inviter),
copier le lien reçu dans
[Mailpit](https://penpot.bb-homelab.local/mailpit/) et le lui envoyer. Il
doit être sur le tailnet, ce qui lui ouvre aussi tous les autres sites
réservés au tailnet (n8n, Kuma, Forgejo…) : à décider avant la première
invitation.

## Serveur MCP

Mode multi-utilisateur : chaque appel est routé par la clé du compte,
passée dans l'URL.

1. Votre compte → Intégrations → Serveur MCP → générer la clé MCP (expiration 180 jours). Pas un jeton
   d'accès d'API : seule la clé MCP relie le client au plugin ouvert.
   La clé est rangée hors dépôt, en mode 600, et exportée dans la
   variable `PENPOT_MCP_KEY_HOMELAB`.
2. URL dans le `.mcp.json` de chaque projet :
   `https://penpot.bb-homelab.local/mcp/stream?userToken=${PENPOT_MCP_KEY_HOMELAB}`.
   La clé n'y est jamais en clair.
3. Ouvrir le fichier Penpot et lancer le plugin MCP. Une seule clé, donc un
   seul onglet connecté à la fois : le fichier ouvert est celui que voit
   l'agent.

La clé voyage dans l'URL : le site Caddy n'a pas de journal d'accès, et
le journal du frontend nginx la contient. Ne jamais le lire sans filtre :

```bash
docker logs bb-homelab-penpot-frontend 2>&1 | sed 's/userToken=[^ &"]*/userToken=REDACTED/g'
```

## Supervision

- Uptime Kuma : moniteur HTTP sur
  `https://penpot.bb-homelab.local/readyz` (réponse `OK`), au moins deux
  essais.
- Sauvegarde : moniteur Push `backup-penpot`, voir [Sauvegarde](#sauvegarde).

## Sauvegarde

[`scripts/backup.sh`](scripts/backup.sh), chaque nuit à 03:40 :

- `pg_dump` de la base à chaud (format custom, instantané cohérent) ;
- copie de `/opt/data/assets` ;
- archive `~/backups/penpot/penpot-<date>.tar.gz`, 7 gardées, puis copie
  sur le PC ([OFFPI-COPY.md](../../storage/OFFPI-COPY.md)).

Les archives et la copie temporaire des assets sont sur la carte SD,
comme toutes celles de `~/backups` (capacité : #325).

Ligne cron et moniteur Push :
[APPDATA-BACKUP.md](../../storage/APPDATA-BACKUP.md). Les secrets de
`.env` ne sont pas dans l'archive : ils sont dans le gestionnaire de mots
de passe.

## Restauration

Essayée sur une stack locale le 2026-12-08 (un compte créé après la
sauvegarde disparaît, celui d'avant revient). Sur le Pi, depuis
`~/bb-homelab/services/penpot`, avec `.env` en place (mêmes secrets) :

```bash
A=~/backups/penpot/penpot-<date>.tar.gz

# 0. Gardes : rien n'est effacé avant elles. Chacune doit répondre OK.
mountpoint -q /mnt/appdata && echo "OK appdata" || echo "STOP : /mnt/appdata non monté"
test -f "$A" && tar -tzf "$A" penpot.dump >/dev/null && echo "OK archive" || echo "STOP : archive"

# 1. Extraire le dump (lisible par benoit seul) et le valider.
rm -f /tmp/penpot.dump
(umask 077; tar -xzOf "$A" penpot.dump > /tmp/penpot.dump)
docker exec -i bb-homelab-penpot-postgres pg_restore -l < /tmp/penpot.dump >/dev/null \
  && echo "OK dump" || echo "STOP : dump illisible"
```

Ne continuer que si les trois lignes répondent `OK`.

```bash
# 2. Arrêter ce qui écrit ; la base reste démarrée.
docker compose stop penpot-frontend penpot-exporter penpot-backend

# 3. Assets : remplacés par ceux de l'archive, au propriétaire 1001.
#    --mount échoue si l'archive manque, au lieu de créer un dossier.
docker run --rm -v /mnt/appdata/penpot:/d \
  --mount type=bind,src="$A",dst=/a.tgz,readonly alpine:3.22 sh -c '
  set -e; mkdir /r; tar -xzf /a.tgz -C /r assets
  find /d/assets -mindepth 1 -delete
  cp -a /r/assets/. /d/assets/; chown -R 1001:1001 /d/assets'

# 4. Base : recréée vide, puis restaurée.
docker exec bb-homelab-penpot-postgres dropdb -U penpot --maintenance-db=postgres penpot
docker exec bb-homelab-penpot-postgres createdb -U penpot --maintenance-db=postgres -O penpot penpot
docker exec -i bb-homelab-penpot-postgres pg_restore -U penpot -d penpot --no-owner --exit-on-error < /tmp/penpot.dump
rm /tmp/penpot.dump

# 5. Redémarrer
docker compose start penpot-backend penpot-exporter penpot-frontend
docker compose ps        # attendu : healthy
```

Base perdue avec son dossier : supprimer `/mnt/appdata/penpot/postgres`,
le recréer (Bootstrap, étape 1), `docker compose up -d penpot-postgres`,
puis reprendre à l'étape 0.

## Mise à jour

1. Lire les notes de version (changements cassants, migrations).
2. Lancer la sauvegarde à la main et vérifier l'archive.
3. Changer les tags et digests des quatre images `penpotapp/*` ensemble
   (même version), puis `docker compose up -d` : les migrations tournent
   au démarrage du backend.
4. Vérifier que l'exporter démarre : son script de démarrage refuse un
   code amont changé ([Polices Google](#polices-google-dans-les-exports)).
   S'il boucle (`docker logs bb-homelab-penpot-exporter` montre
   `exporter-start: expected 2 render waits`), retirer `command:` et
   `volumes:` du service `penpot-exporter`, relancer
   `docker compose up -d` (exports en police de secours en attendant),
   puis adapter le script au nouveau code. Une fois le script adapté :
   `git checkout -- docker-compose.yml`, `git pull`, `docker compose up -d`.

Retour arrière : une base migrée ne redescend pas. Remettre les anciennes
images et restaurer l'archive de l'étape 2 ([Restauration](#restauration)).

PostgreSQL ne change jamais de version majeure par un simple tag : passer
de 15 à une version plus récente demande un dump puis une restauration.

## Essais du premier déploiement

Résultats dans `PROJECT_LOG.md` :

- fait le 2026-12-08, en local : les 7 conteneurs healthy, `/readyz`,
  `/mailpit/` et `/mcp/stream` joignables par le réseau proxy, création de
  compte en CLI, sauvegarde puis restauration ;
- fait le 2026-12-14, sur le Pi : site joignable depuis le tailnet et
  refusé hors tailnet, connexion, export PNG, appel MCP, import de
  fichiers `.penpot`, invitation reçue dans Mailpit, sauvegarde
  nocturne et moniteur Push.

Export (PNG, SVG, PDF) sur le Pi : un démarrage à froid de Chromium
dépasse le délai fixe de 10 s du pool de navigateurs de l'exporter. Le pool
garde donc un navigateur prêt (`PENPOT_BROWSER_POOL_MIN=1`, deux au plus) ;
Penpot le recycle toutes les 15 s environ, pour un coût mesuré quasi nul.
Un export qui tombe juste après un redémarrage de l'exporter, ou pendant
un recyclage, peut encore échouer : relancer une fois. Un rendu dure
environ 8 s ([Polices Google](#polices-google-dans-les-exports)) et le
pool en mène deux à la fois : un export qui mêle plus de deux échelles ou
formats peut dépasser le délai de 10 s ; exporter alors chaque format
séparément.

## Polices Google dans les exports

Les rendus PNG et SVG de l'exporter ouvrent la page de rendu, attendent
1 s fixe, attendent les polices déjà déclarées, puis capturent. Sur le
Pi, la page met environ 3 s à exécuter ses scripts : l'attente des
polices passait avant que Lato soit seulement demandée, et chaque export
sortait en police de secours (#332). Le réseau n'y est pour rien :
l'exporter charge les polices Google par le proxy du frontend
(`/internal/gfonts/`), sans accès Internet. Le rendu PDF attend d'abord
l'élément à capturer, puis 2 s : il n'est pas modifié, et pas testé.

[`scripts/exporter-start.sh`](scripts/exporter-start.sh), monté en
lecture seule et lancé comme commande de l'exporter, porte cette attente
à 6 s dans `app.js` avant de démarrer : un rendu passe d'environ 3 s à
8 s. Le conteneur refuse de démarrer si la cible n'est plus trouvée.
Comme le frontend attend un exporter sain, Penpot reste alors hors
service : voir [Mise à jour](#mise-à-jour), étape 4.

Signalement amont à faire : #333. Retirer le script quand une version de
Penpot corrige l'attente (`exporter/src/app/renderer/bitmap.cljs` et
`svg.cljs`).

Contrôle : `docker logs bb-homelab-penpot-exporter` ne montre aucune
erreur `exporter-start`, et un export d'un texte en Lato sort en Lato.

## Notes de sécurité

- La clé MCP agit avec les droits du compte, donc sur toutes les
  équipes. Toujours lui donner une expiration ; la régénérer révoque
  l'ancienne.
- La base n'est joignable que par le réseau interne de la stack.
- Mailpit n'a pas de connexion et montre les liens de réinitialisation de
  mot de passe : qui le lit peut prendre n'importe quel compte. Caddy le
  réserve au PC d'administration (`100.67.85.126`) ; mettre l'IP à jour
  si cet appareil est réinscrit sur le tailnet.

## Refs

- Issue #255.
- [ADR 0009](../../docs/decisions/0009-per-backend-proxy-networks.md) —
  un réseau proxy par service.
- Documentation Penpot auto-hébergé :
  <https://help.penpot.app/technical-guide/getting-started/>.
