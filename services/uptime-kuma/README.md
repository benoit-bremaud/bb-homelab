# services/uptime-kuma

Supervision « service up/down » du homelab : sondes HTTP/TCP/ping,
historique de disponibilité, et notifications (Telegram, etc.). Premier
composant de la Stack B monitoring (issue #44 ; Beszel — métriques
système — suivra).

## Stack

- Image : `louislam/uptime-kuma:2.5.9-slim` (variante sans Chromium ni
  MariaDB intégré : aucune sonde « real browser », base SQLite ; épinglée —
  bump délibéré via `.env`). Retour arrière : tag sans `-slim` (requis si
  une sonde « real browser » est ajoutée).
- Données persistantes : bind-mount `/mnt/appdata/uptime-kuma/` (HDD,
  Pattern Y) → `/app/data` dans le conteneur (SQLite + config).
- Réseau : `bb-homelab-proxy-uptime-kuma` (partagé avec Caddy seul,
  ADR 0009) + `default`. Kuma fait confiance à la CA interne de Caddy
  (`root.crt` seul, monté en lecture seule).
- URL interne : `https://status.bb-homelab.local` (via Caddy).

## Bootstrap

Prérequis : Caddy a démarré au moins une fois (il génère `root.crt`,
que Kuma monte en lecture seule ; ses dossiers sont réservés à root,
d'où le `sudo` du contrôle) et le réseau
`bb-homelab-proxy-uptime-kuma` existe (voir `services/caddy/README.md`).

```bash
cd services/uptime-kuma
sudo test -f /mnt/appdata/caddy/data/caddy/pki/authorities/local/root.crt \
  || { echo "ERREUR : root.crt absent, démarrer Caddy d'abord"; exit 1; }
cp .env.example .env
# Éditer .env si besoin (TZ, tag d'image)
# Créer la cible bind-mount sur le HDD (le disque doit être monté) :
mountpoint -q /mnt/appdata || { echo "ERREUR : /mnt/appdata non monté"; exit 1; }
sudo mkdir -p /mnt/appdata/uptime-kuma
docker compose up -d
docker compose logs -f uptime-kuma
```

Puis, sur chaque poste client, router le hostname vers l'IP Tailscale
du Pi (cf. `services/caddy/README.md`) :

```text
100.121.134.61  status.bb-homelab.local
```

Sur le Pi lui-même, les pushes (sauvegardes, Home Assistant) passent
par Caddy en loopback, sans dépendre de Tailscale :

```text
127.0.0.1  status.bb-homelab.local
```

`bootstrap/bootstrap.sh` (étape hostname) pose cette ligne dans
`/etc/hosts` **et** dans `/etc/cloud/templates/hosts.debian.tmpl` :
cloud-init (`manage_etc_hosts: true`) réécrit `/etc/hosts` depuis ce
template à chaque boot, une ligne ajoutée à la main est donc perdue au
redémarrage (incident #161). Après un changement de `/etc/hosts`,
redémarrer les conteneurs qui en gardent une copie (ex.
`homeassistant`).

## Configuration (post-démarrage, via l'UI)

À la première ouverture de `https://status.bb-homelab.local` :

1. Créer le compte administrateur (login + mot de passe → gestionnaire
   de mots de passe). Aucun secret n'est stocké dans `.env`.
2. Ajouter une sonde par service interne, **via Caddy en HTTPS**
   (ADR 0009) : Kuma n'a plus accès direct aux autres backends. Seul
   le chemin de santé exact de chaque site est ouvert hors tailnet ;
   régler chaque sonde à au moins deux essais (une recréation de Caddy
   les fait toutes tomber ensemble). Ex. :
   - n8n : `https://n8n.bb-homelab.local/healthz`
   - PopCornTV : `https://popcorntv.bb-homelab.local/api/health`
   - Vaultwarden : `https://vaultwarden.bb-homelab.local/alive`
   - Homepage : `https://home.bb-homelab.local/api/healthcheck`
   - Immich : `https://immich.bb-homelab.local/api/server/ping` (une fois Immich déployé, ADR 0010)
   - Forgejo : `https://git.bb-homelab.local/api/healthz` (moniteur `Forgejo`, ADR 0011)
   - Penpot : `https://penpot.bb-homelab.local/readyz` (moniteur `Penpot`, #255)
3. Brancher le canal de notification Telegram (token bot + chat ID
   depuis le gestionnaire de mots de passe). Le bot utilisé est
   `@bb_infra_alerts_bot`, voir [Bots Telegram](../../docs/telegram-bots.md).
   Activer « Use custom message template », format « Plain Text », avec
   ce modèle (panne ou rétablissement, phrase adaptée aux moniteurs Push ;
   la dernière branche couvre le bouton Test et l'expiration de
   certificat) :

   ```liquid
   {% if heartbeatJSON %}{% if heartbeatJSON.status == 1 %}✅ RÉTABLI — {{ name }}
   {% if monitorJSON.type == "push" %}Le job envoie de nouveau son signal.{% else %}Le service répond de nouveau.{% endif %}{% else %}🔴 PANNE — {{ name }}
   {% if monitorJSON.type == "push" %}Le job n'a pas envoyé son signal à temps (script en échec ou Pi arrêté).{% else %}Le service ne répond pas.{% endif %}
   Détail : {{ heartbeatJSON.msg }}{% endif %}{% else %}ℹ️ {{ msg }}{% endif %}
   ```

   Le 2026-12-22, après l'incident `stat_hourly` (#362), aucun
   rétablissement n'a été envoyé au redémarrage de Kuma : les pannes de
   cet épisode n'avaient pas été enregistrées. Vérifier l'état dans
   l'interface après un tel incident.

## Opérations

- Logs : `docker compose logs -f uptime-kuma`.
- Backup : les données vivent dans `/mnt/appdata/uptime-kuma/`
  (sauvegardées avec le reste du HDD). `kuma.db` est une base SQLite.
- Mise à jour : bumper `UPTIME_KUMA_IMAGE_TAG` dans `.env`, puis
  `docker compose pull && docker compose up -d`.

## Sauvegarde

Sauvegarde nocturne et restauration : voir
[storage/APPDATA-BACKUP.md](../../storage/APPDATA-BACKUP.md).

## Surveillance de Kuma lui-même (#344)

Kuma ne peut pas alerter sur sa propre panne. Il envoie donc lui-même un
ping à un check Healthchecks.io (couche 2 de
[l'ADR 0004](../../docs/decisions/0004-monitoring-architecture.md)) : si
Kuma se fige ou s'arrête, les pings cessent et Healthchecks.io alerte
depuis l'extérieur.

Mise en place (une fois) :

1. Dans Healthchecks.io, créer le check `bb-homelab/uptime-kuma-alive` :
   période 5 min, grâce 10 min, intégration webhook `BB Infra Alerts`
   seule (panne uniquement, comme les checks de `home-infra-watchdog`).
   Healthchecks.io coche par défaut toutes les intégrations sur un
   nouveau check : décocher l'e-mail et le Telegram natif dans la liste
   des checks (le Telegram natif envoie aussi les rétablissements).
   Corps de la requête « down » de ce webhook (seul le texte après
   `text=` se modifie ; `%0A` est le saut de ligne) :
   `chat_id=<id>&text=🔴 PANNE — $NAME%0APlus aucun signe de vie dans le délai prévu : service figé, arrêté ou Pi injoignable.`
   Les noms de check ne doivent contenir ni `&`, ni `+`, ni `%`, qui
   casseraient ce corps de requête.
2. Dans Kuma, créer un moniteur **HTTP(s)** `healthchecks-uptime-kuma-alive`
   vers l'URL de ping du check (`https://hc-ping.com/<uuid>`),
   intervalle 300 s, 2 essais, **sans notification** (décocher toute notification cochée par défaut) : une panne de
   Healthchecks.io ou du WAN ne doit pas envoyer d'alerte en double (le
   WAN est déjà couvert par `wan-monitor`).

L'URL de ping est un secret (elle permet de simuler des pings) : elle
vit seulement dans la base Kuma et dans le gestionnaire de mots de
passe, jamais dans git.

Test : `docker pause bb-homelab-uptime-kuma`, attendre l'alerte Telegram
(environ 15 min), puis **`docker restart bb-homelab-uptime-kuma`** (pas
`docker unpause`, voir le runbook). Pendant le gel, les jobs Push ne
peuvent pas joindre Kuma : quelques fausses pannes Push arrivent juste
après, c'est attendu.

## Runbook : Kuma figé

Symptômes : `status.bb-homelab.local` répond 502, `docker ps` montre
`(unhealthy)` ou `(Paused)`, `docker logs` ne bouge plus.

```bash
docker inspect --format '{{.State.Status}} paused={{.State.Paused}} health={{.State.Health.Status}}' bb-homelab-uptime-kuma
docker inspect --format '{{range .State.Health.Log}}{{println .End .Output}}{{end}}' bb-homelab-uptime-kuma | grep -v '^$' | tail -n 3
docker restart bb-homelab-uptime-kuma
```

`cannot exec in a paused container` dans le bilan de santé, alors que
`paused=false`, signe un gel de cgroup resté en place après un
`docker pause` en échec : `docker unpause` est refusé, seul
`docker restart` débloque. Vérifier ensuite que l'interface répond et que
les moniteurs Push repassent au vert, puis noter l'incident dans
`PROJECT_LOG.md`.

Après un gel long, toujours redémarrer plutôt que `docker unpause` :
Kuma 2.5.9 garde alors en mémoire des statistiques horaires désynchronisées
de sa base, et chaque push échoue en 404 avec
`SQLITE_CONSTRAINT: UNIQUE constraint failed: stat_hourly.monitor_id, stat_hourly.timestamp`
(constaté le 2026-12-22 après 25 min de pause, suivi dans #362). Signe : pannes Push en
série alors que les jobs tournent, et `curl: (22) … error: 404` dans
leurs journaux.
