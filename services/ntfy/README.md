# services/ntfy

ntfy, le serveur de notifications push auto-hébergé du homelab : les
scripts publient sur un sujet, le téléphone Android reçoit la
notification sans Firebase. Remplace Telegram (issue #338).

## Stack

- Image : `binwiederhier/ntfy`, épinglée par tag et digest dans le compose.
- Un seul conteneur, `bb-homelab-ntfy` : utilisateur `1000:1000`
  (`NTFY_UID` / `NTFY_GID`, le `benoit` du Pi), `cap_drop: [ALL]`,
  `no-new-privileges`, racine en lecture seule, 128 Mo sans swap,
  64 pids.
- Configuration : [`server.yml`](server.yml), monté en lecture seule. Il
  ne contient aucun secret.
- Données (bind-mount HDD, Pattern Y, `create_host_path: false`) :

  | Hôte | Conteneur | Contenu |
  | --- | --- | --- |
  | `/mnt/appdata/ntfy` | `/var/lib/ntfy` | `user.db` (comptes, droits, jetons), `cache.db` (messages des 7 derniers jours) |

- Réseau :
  - téléphone et scripts : port `2586` publié sur `127.0.0.1` et
    `100.121.134.61` seulement (ADR 0007), soit
    `http://bb-homelab:2586` depuis le tailnet. Le trafic est chiffré par
    WireGuard. Ne jamais lier le port à `0.0.0.0` : Docker contourne UFW ;
  - web sur le PC : `https://ntfy.bb-homelab.local`, via Caddy sur
    `bb-homelab-proxy-ntfy` (ADR 0009).
- Instance fermée : `auth-default-access: deny-all`, pas d'inscription,
  pas de pièces jointes. Rien ne se lit ni ne se publie sans compte.

Pourquoi un port direct pour le téléphone : Android ne résout pas
`*.bb-homelab.local` et ne fait pas confiance à la CA interne de Caddy.
Immich et Jellyfin passent déjà par ce chemin (décision MCDA de #338 :
port tailnet 450/500, Caddy avec CA sur Android 350, Tailscale Serve 330).

## Comptes, sujets et jetons

| Compte | Rôle | Droits | Usage |
| --- | --- | --- | --- |
| `benoit` | `user` | lecture sur `homelab-*` | application Android, web sur le PC |
| `notifier` | `user` | écriture seule sur `homelab-*` | scripts, via un jeton |

| Sujet | Contenu |
| --- | --- |
| `homelab-alerts` | alertes d'infrastructure (remplace `@bb_infra_alerts_bot`) |
| `homelab-test` | essais |

Jeton de `notifier` : label `pub-bb-homelab-notify-2026`, expiration à
365 jours. Il vit dans le gestionnaire de mots de passe (entrée
« ntfy notifier token ») et dans `~/.config/bb-homelab/ntfy-token`
(mode 600) sur chaque machine qui publie. Les mots de passe de `benoit`
et `notifier` vivent dans le gestionnaire seulement.

## Installation sur le Pi (une fois)

1. Préparer les dossiers et le réseau :

   ```bash
   mountpoint -q /mnt/appdata && sudo install -d -o 1000 -g 1000 -m 700 /mnt/appdata/ntfy
   docker network create bb-homelab-proxy-ntfy
   mkdir -p ~/backups/ntfy
   ```

2. Démarrer ntfy, puis recréer Caddy pour qu'il rejoigne le réseau :

   ```bash
   cd ~/bb-homelab/services/ntfy && cp .env.example .env && docker compose up -d
   cd ~/bb-homelab/services/caddy && docker compose up -d
   ```

3. Créer les comptes (mot de passe demandé, le générer dans le
   gestionnaire) et leurs droits :

   ```bash
   docker exec -it bb-homelab-ntfy ntfy user add benoit
   docker exec -it bb-homelab-ntfy ntfy user add notifier
   docker exec bb-homelab-ntfy ntfy access benoit 'homelab-*' read-only
   docker exec bb-homelab-ntfy ntfy access notifier 'homelab-*' write-only
   docker exec bb-homelab-ntfy ntfy access    # vérifier
   ```

4. Créer le jeton et l'enregistrer hors de git (coller le jeton, puis
   Ctrl-D) :

   ```bash
   docker exec bb-homelab-ntfy ntfy token add --expires=365d --label=pub-bb-homelab-notify-2026 notifier
   install -d -m 700 ~/.config/bb-homelab
   (umask 077; cat > ~/.config/bb-homelab/ntfy-token)
   ```

5. Installer le script `notify` :

   ```bash
   mkdir -p ~/.local/bin && ln -sf ~/bb-homelab/services/ntfy/scripts/notify ~/.local/bin/notify
   ```

6. Dans Uptime Kuma : un moniteur HTTP `ntfy` sur
   `https://ntfy.bb-homelab.local/v1/health`, et le moniteur Push
   `backup-ntfy` (voir [Sauvegarde](#sauvegarde)).

## Téléphone Android

1. Installer l'application ntfy (F-Droid ou Google Play). Elle n'utilise
   jamais Firebase pour un serveur auto-hébergé : la livraison est
   instantanée par une connexion permanente.
2. Paramètres → Serveur par défaut : `http://bb-homelab:2586`.
3. Paramètres → Utilisateurs → ajouter `benoit` pour ce serveur.
4. S'abonner à `homelab-alerts` et `homelab-test`. Sur Google Play,
   cocher « Livraison instantanée ».
5. Retirer l'application des optimisations de batterie d'Android, sinon
   la connexion est coupée en veille.

Tailscale doit rester connecté sur le téléphone.

## Publier

```bash
notify -t "Test" -T white_check_mark homelab-test "Bonjour depuis le Pi"
notify -t "Sauvegarde" -p high -T warning homelab-alerts "La sauvegarde n8n a échoué"
```

Depuis un autre appareil du tailnet :
`NTFY_URL=http://bb-homelab:2586 notify …`. Le jeton passe à `curl` par
l'entrée standard, jamais dans `ps`. Tests du script :
`sh services/ntfy/scripts/test-notify.sh`.

Sans le script, avec `curl` :

```bash
curl -H "Authorization: Bearer $(cat ~/.config/bb-homelab/ntfy-token)" -d "message" http://127.0.0.1:2586/homelab-test
```

## Rotation du jeton

Avant l'expiration (rappel : 2027-12) ou après une fuite : créer le
nouveau jeton (étape 4), le copier sur chaque machine qui publie,
vérifier avec `notify`, puis révoquer l'ancien :

```bash
docker exec bb-homelab-ntfy ntfy token list notifier
docker exec bb-homelab-ntfy ntfy token remove notifier tk_…
```

Nommer le nouveau jeton avec l'année : `pub-bb-homelab-notify-2027`.

## Sauvegarde

`user.db` et `cache.db` sont sauvegardés chaque nuit à 03:45 par
`appdata-backup.sh`, avec moniteur Push `backup-ntfy` et copie sur le
PC : [APPDATA-BACKUP.md](../../storage/APPDATA-BACKUP.md). L'archive
contient les jetons en clair : `chmod 600`, jamais copiée ailleurs.

## Limites

- Joignable depuis le tailnet seulement. Un service hors tailnet
  (Healthchecks.io, applications hébergées ailleurs) ne peut pas
  publier : l'alerte « Pi injoignable » reste donc sur un canal externe.
- Un Pi éteint n'envoie rien : ntfy ne remplace pas le chien de garde
  externe.
