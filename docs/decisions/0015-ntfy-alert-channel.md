# ADR 0015 — ntfy auto-hébergé comme canal d'alerte du homelab

- **Status**: Accepted
- **Date**: 2026-12-18
- **Supersedes**: la décision transverse « Single alert channel: one
  dedicated Telegram bot » de l'[ADR 0004](0004-monitoring-architecture.md),
  pour les émetteurs du tailnet seulement. Le reste de l'ADR 0004 tient.

## Context

L'ADR 0004 envoie toutes les alertes vers un seul bot Telegram
(`@bb_infra_alerts_bot`). Le propriétaire veut posséder ce canal au lieu
de dépendre d'un service tiers, sur son téléphone Android (issue #338).

Contraintes :

- Le homelab est joignable par le tailnet seulement (ADR 0007).
- Android ne résout pas `*.bb-homelab.local` et ne fait pas confiance à
  la CA interne de Caddy.
- Healthchecks.io (chien de garde externe, couche 2 de l'ADR 0004) et
  les applications hébergées hors du tailnet ne joignent pas le Pi.

## Decision

1. **ntfy auto-hébergé sur le Pi** ([services/ntfy](../../services/ntfy/README.md)) :
   instance fermée (`deny-all`), un compte en lecture pour le téléphone,
   un compte en écriture seule pour les émetteurs, jeton nommé et daté.
2. **Le téléphone passe par un port direct** : `2586` publié sur
   `127.0.0.1` et l'IP tailnet du Pi (ADR 0007), soit
   `http://bb-homelab:2586`, chiffré par WireGuard. Le site Caddy
   `ntfy.bb-homelab.local` sert l'application web sur le PC et la sonde
   Uptime Kuma (ADR 0009).
3. **Deux canaux, chacun avec un rôle** :
   - ntfy reçoit les alertes des émetteurs du tailnet (Uptime Kuma, n8n,
     scripts du Pi et du PC), au fil des migrations ;
   - Telegram reste le canal externe : alerte « Pi injoignable » de
     Healthchecks.io, et surveillance de ntfy lui-même. Le moniteur
     Kuma `ntfy` notifie par Telegram, jamais par ntfy : un canal en
     panne ne peut pas annoncer sa propre panne.
4. **Migration émetteur par émetteur**, une issue chacun. Un bot
   Telegram n'est supprimé qu'une fois sa migration confirmée par le
   propriétaire.

La règle « fault-only » de l'ADR 0004 s'applique à ntfy comme à
Telegram.

## Consequences

- Positives : canal possédé, sans compte tiers ni Firebase ; droits fins
  par sujet ; messages gardés 7 jours, rattrapés par le téléphone après
  une coupure.
- Négatives :
  - deux canaux à maintenir au lieu d'un, dont Telegram pour le seul
    externe ;
  - un service de plus sur le Pi, avec sa sauvegarde (03:45) ;
  - un jeton qui expire 365 jours après sa création : sans rotation, les émetteurs
    échouent en 401 (#340) ;
  - une cinquième copie de l'IP tailnet dans un compose (liste de
    l'ADR 0007 tenue à jour) ;
  - le téléphone doit garder Tailscale connecté.

## Alternatives considered

Matrices MCDA (poids /100, notes 0–5, total /500), résumées par leurs
totaux : choix du service en amont de #338, accès du téléphone dans #338.

Service :

- **ntfy** — 455, retenu : application Android libre sans Firebase pour
  un serveur auto-hébergé, ACL par sujet, simple appel HTTP.
- **Gotify** — 405 : jetons d'application sans expiration.
- **Application Expo maison** — 260 : notifications par les serveurs
  d'Expo et de Google, beaucoup de code à maintenir.

Accès du téléphone :

- **Port direct sur l'IP tailnet** — 450, retenu : même chemin
  qu'Immich (ADR 0010), rien à configurer sur Android.
- **Caddy, CA interne installée sur Android et DNS partagé** — 350 :
  depuis Android 7, une application ne fait pas confiance aux CA
  ajoutées par l'utilisateur sans l'avoir prévu ; une configuration DNS
  de plus.
- **Tailscale Serve** — 330 : un second mécanisme d'exposition, hors du
  modèle de l'ADR 0007.

## Refs

- Issue #338 ; rotation du jeton #340
- [ADR 0004](0004-monitoring-architecture.md), [ADR 0007](0007-docker-published-ports-binding.md),
  [ADR 0009](0009-per-backend-proxy-networks.md), [ADR 0010](0010-immich-screenshot-source.md)
- [services/ntfy](../../services/ntfy/README.md),
  [Bots Telegram](../telegram-bots.md)
