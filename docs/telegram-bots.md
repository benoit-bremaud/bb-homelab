# Bots Telegram — qui fait quoi

Inventaire de tous les bots Telegram créés par le propriétaire, homelab
et autres projets confondus, avec le service qui utilise chacun et la
décision prise à son sujet (issues #227 et #229).

## Règles

- Les tokens ne vivent que dans le gestionnaire de mots de passe et dans
  la configuration du service qui les utilise (`.env`, credential n8n,
  notification Uptime Kuma, intégration Healthchecks.io), donc aussi
  dans ses sauvegardes. Ce document ne donne que le nom de l'entrée du
  gestionnaire.
- Un bot par domaine ([ADR 0004](decisions/0004-monitoring-architecture.md)) :
  les alertes d'infrastructure ont leur bot, chaque application a le
  sien ; aucun bot n'est partagé entre l'infrastructure et une
  application.
- Supprimer un bot : `/deletebot` dans BotFather (ce qui révoque son
  token), retirer son entrée du gestionnaire de mots de passe, noter la
  décision dans `PROJECT_LOG.md`. Avant, vérifier qu'aucun service de la
  colonne « Utilisé par » ne s'en sert encore.

## Inventaire (relevé du 2026-11-06, révisé le 2026-12-24)

Source : la liste des discussions de Telegram Web (aucune conversation
ouverte), croisée avec le dépôt, la configuration des services du Pi et
la liste des notifications d'Uptime Kuma. Un bot jamais démarré par le
propriétaire n'y apparaîtrait pas ; `/mybots` dans BotFather fait foi.

Révision du 2026-12-24 : usages revérifiés en lecture seule (dépôts,
conteneurs et minuteurs du Pi, notification Uptime Kuma, liste des
workflows n8n, noms des secrets du Worker `feedback-pipeline-worker`,
pages publiques `t.me`). Healthchecks.io n'a pas été revérifié ce jour
(dernier contrôle : 2026-12-22, #344, seul le webhook « panne » reste
actif sur les 4 checks), ni les secrets Cloudflare de Brasse-Bouillon.
La colonne « Dernier usage » n'a pas été relevée à nouveau dans
Telegram.

Chat cible : celui du propriétaire (…7563) pour Uptime Kuma et n8n ; à
vérifier pour les autres. « Dernier usage » est la date du dernier
message visible dans la conversation avec le bot.

| Bot | @username | Rôle | Utilisé par | Dernier usage | Entrée du gestionnaire | Décision |
|---|---|---|---|---|---|---|
| BB Infra Alerts | `@bb_infra_alerts_bot` | Alertes d'infrastructure (sondes, sauvegardes, disques, Pi injoignable) | Uptime Kuma (notification `BB Infra Alerts`) ; Healthchecks.io, intégration webhook, alertes de panne uniquement (timers de `home-infra-watchdog` et check `bb-homelab/uptime-kuma-alive`, #344), ADR 0004 | 2026-12-22 | à compléter | garder |
| Impropedia Feedback | `@impropedia_feedback_bot` | Retours des correcteurs Impropedia | n8n, credential `Telegram account` ([services/n8n](../services/n8n/README.md)) | 2026-11-26 (test de bout en bout, #143) | à compléter | garder (2026-12-24) : widget du site coupé, aucun retour n'arrive ; projet à auditer puis relancer |
| Kaggle Watcher | `@kaggle_watcher_bb_bot` | Surveillance Kaggle | `n8n-kaggle-watcher`, **à l'arrêt** : aucun conteneur, dernier signal le 2026-05-25 | 2026-10-24 (origine de ce message inconnue, à vérifier) | à compléter | garder (2026-12-24) : projet à auditer puis relancer (benoit-bremaud/n8n-kaggle-watcher#72) |
| Feedback Pipeline | `@bbd_feedback_pipeline_bot` | Résumés des retours du site | `feedback-pipeline-worker` (projet benoitbremaud.fr) | 2026-10-31 | à compléter | garder |
| bb_notif | `@brasse_bouillon_notif_bot` | Notifications Brasse-Bouillon (inscriptions, alertes) | `brasse-bouillon` | 2026-11-02 | à compléter | garder (2026-12-24), à mettre à jour avec le projet ; token exposé (#229), **à révoquer en priorité** |
| My Personal Crypto Balance Bot | `@BalanceBotWeeklyBot` | Usage personnel | Aucun service trouvé | 2026-09-25 | à compléter | **à supprimer** (décidé le 2026-11-06, existe encore le 2026-12-24) |
| Saint-Thomas | à compléter | Messages du projet Saint-Thomas | Services de Saint-Thomas sur le Pi, ce projet uniquement | non relevé | à compléter | garder (2026-12-24), à améliorer avec le projet |
| Projet privé (dépôt Forgejo) | à compléter | Messages de ce projet | Ce projet uniquement ; pas encore déployé sur le Pi | non relevé | à compléter | un bot à lui (2026-12-24), à créer ou à confirmer |
| aristech | à compléter | Alerte d'attaque (ADR 0032 du dépôt aristech) | `aristech` uniquement (`ARISTECH_TELEGRAM_TOKEN`, `ARISTECH_TELEGRAM_CHAT_ID`) ; pas encore déployé sur le Pi | non relevé | à compléter | un bot à lui (2026-12-24), à créer ou à confirmer |

Décisions validées par le propriétaire le 2026-11-06, revues le
2026-12-24. Le bot de Saint-Thomas existe ; pour aristech et le projet
privé, aucun bot au 2026-11-06 (`/mybots`, #229) : à créer ou à
confirmer. Les trois `@username` restent à noter.

## Bots supprimés

| Bot | @username | Décision | Constat |
|---|---|---|---|
| BB Homelab | `@bb_homelab_bot` | supprimé (décidé le 2026-11-06) | page `t.me` disparue au 2026-12-24 ; absence de `/mybots` à confirmer ; date de suppression inconnue |

Hors inventaire, car ce sont des bots publics et pas ceux du
propriétaire : `@BotFather`, `@HealthchecksBot`, `@InfousersTgbot`.
