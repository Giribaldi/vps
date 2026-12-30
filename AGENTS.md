# AGENTS.md — Guide opérationnel (`vps-hub`)

Ce fichier décrit les règles et procédures à suivre lors des futures sessions d'agents IA sur le VPS `vps-a7cf07f2`.

## 1. Checklist obligatoire en début de session

Avant toute modification, vérifier l'état réel de la machine et des conteneurs :

```bash
cd /home/debian/vps-hub
./scripts/vpsctl.sh status
ss -tulnp
git status -sb
```

Points à contrôler :
- RAM disponible (`free -h`) et espace disque (`df -h`).
- Conteneurs actifs (`docker ps -a`) et répertoire d'origine de `traefik`.
- Conflits potentiels de ports (`ss -tulnp`).

## 2. Règles strictes de sécurité

1. **Secrets & données privées** : ne jamais afficher, copier dans un log ou commiter les fichiers `.env`, mots de passe, `letsencrypt/acme.json`, clés privées, ni les sauvegardes (`*.ksd`, `*.tar.gz`, `*.zip`, `game/`, `server-files/`, `backups/`).
2. **Audit Git systématique** : toujours lancer `./scripts/vpsctl.sh audit-git` avant un commit/push.
3. **Sauvegarde avant changement destructif** : effectuer `./scripts/vpsctl.sh backup <stack>` avant toute mise à jour d'image, changement de tag ou migration de données.
4. **Arrêt gracieux uniquement** : utiliser `./scripts/vpsctl.sh stop <stack>` ou `docker compose stop`/`down` afin de respecter `stop_grace_period`. Ne jamais utiliser `docker kill` ou `rm -f` sauf blocage avéré et validé par l'utilisateur.
5. **Images épinglées** : conserver des tags d'images explicites (ne pas basculer sur `:latest` sans accord).

## 3. Gestion de la capacité du VPS

- Le VPS dispose de **6 vCPU**, **11 Go de RAM sans swap** et **99 Go de SSD**.
- Avant de démarrer un second serveur de jeu en parallèle, vérifier qu'il reste une marge confortable de RAM et d'espace disque (un serveur dédié consomme couramment 2 à 8 Go de RAM et plusieurs Go de disque).
- Si la mémoire disponible est insuffisante, arrêter proprement (après backup) un serveur inutilisé avant d'en lancer un autre.

## 4. Runbook par service

### `traefik` (Reverse proxy HTTP/HTTPS)
- Ports : `80/tcp`, `443/tcp`. Réseau externe : `proxy`.
- **Important** : à la création de `vps-hub`, le conteneur `traefik` tourne encore depuis **`/opt/infra/traefik`**. Ne pas arrêter ni recréer ce conteneur sans validation explicite de l'utilisateur (risque de coupure web/TLS et de régénération `acme.json`). Le dossier historique `traefik/` à la racine du dépôt est conservé pour compatibilité avec `/opt/infra/traefik` tant que la bascule n'est pas effectuée.
- Procédure de bascule documentée dans `stacks/traefik/README.md`.

### `enshrouded` (Serveur dédié Enshrouded 1.0)
- Image épinglée : `mornedhels/enshrouded-server:1.8.0-proton` (`stop_grace_period: 90s`).
- Port : `15637/udp`.
- Données privées déjà migrées dans `stacks/enshrouded/` (`.env`, `game/`, `world1.ksd`, archives et `.migration-backups/`).
- Rôles gérés par 3 mots de passe distincts dans `.env` (`SERVER_ADMIN_PASSWORD`, `SERVER_FRIENDS_PASSWORD`, `SERVER_BACKUP_ADMIN_PASSWORD`).
- Backups horaires automatiques dans `game/server/backups/` (168 conservés). Sauvegarde manuelle : `./scripts/vpsctl.sh backup enshrouded`.
- Si le jeu doit être remis en ligne : `./scripts/vpsctl.sh start enshrouded` puis surveiller `HostOnline` dans `./scripts/vpsctl.sh logs enshrouded 100`.

### `romestead` (Serveur dédié Romestead)
- Image épinglée : `indifferentbroccoli/romestead-server-docker:v1.0.1` (`stop_grace_period: 30s`).
- Port : `8050/udp` (modifiable via `PORT` dans `.env`).
- **Piège critique** : `AUTO_START_WORLD_NAME` doit **toujours** être non vide dans `.env`, sinon le binaire .NET tente un menu interactif (`Console.ReadKey`) et boucle en crash dans Docker.
- Commandes runtime : `./scripts/vpsctl.sh cmd romestead "<commande>"` (`list`, `save`, `quicksave`, `stop`, `say <msg>`, `kick <player>`, `ban <player>`, `unban <player>`).
- Premier démarrage : vérifier que `stacks/romestead/.env` existe et contient `PASSWORD` et `AUTO_START_WORLD_NAME`, valider avec `./scripts/vpsctl.sh check romestead`, puis `./scripts/vpsctl.sh start romestead`.

### `hytale` (Serveur dédié Hytale + Panel web)
- Services : `hytale-server` (`5520/udp`, réseau `proxy`) et `hytale-panel` (routage Traefik `/panel` + `/socket.io`, vérifier la présence du middleware `auth@docker` ou ajuster `HYTALE_PANEL_MIDDLEWARES`).
- Les données existantes (~3,6 Go, UID `1001`) sont restées dans `/home/debian/server/hytale/data` (avec `tokens/`). Les déplacer dans `stacks/hytale/data` seulement avant une relance voulue ; ne jamais versionner `data/`, `tokens/`, `.hytale-downloader-credentials.json`, `auth.enc`, `Assets.zip` ni `HytaleServer.jar`.

### `core-keeper` (Serveur dédié Core Keeper)
- Image : `escaping/core-keeper-dedicated` (`stop_grace_period: 2m`).
- Stockage en volumes Docker nommés (`server-files` et `server-data`) ; sauvegarder le volume `core-keeper_server-data` serveur arrêté (commande donnée par `./scripts/vpsctl.sh backup core-keeper`).

### `project-zomboid` (Serveur dédié Project Zomboid)
- Image : `afey/zomboid` (`stop_grace_period: 60s`), réseau externe `proxy`.
- Ports : `8766/udp`, `8767/udp`, `16261/udp`, `16262-16272`, `27015`.
- `ADMIN_PASSWORD` est obligatoire dans `.env` (`vpsctl.sh start` refuse la valeur factice `change-me-in-env`).

### `archive/` (Configs historiques hors jeux)
- `plex/`, `giribaldi-fr/` et `gitlab/` sont uniquement des références nettoyées de tout secret (non gérées par `vpsctl.sh`).
- Attention : `archive/gitlab/docker-compose.yml` expose `22:22`, ce qui entre en conflit avec OpenSSH de l'hôte si lancé tel quel.

## 5. Ajouter un nouveau serveur de jeu

1. Créer `stacks/<nouveau-jeu>/` avec :
   - `docker-compose.yml` (image épinglée, `restart: unless-stopped`, `stop_grace_period` adapté, rotation des logs `json-file`).
   - `.env.example` (commenté en français, aucune valeur secrète).
   - `README.md` (prérequis, port(s), mise en route, backup, arrêt propre).
2. Vérifier que les ports n'entrent pas en conflit avec `README.md` ni `ss -tulnp`.
3. Ajouter les dossiers de données/sauvegardes du nouveau jeu dans `.gitignore`.
4. Si nécessaire, ajouter le cas `backup` (et `cmd`) dans `scripts/vpsctl.sh`.
5. Mettre à jour le tableau des stacks dans `README.md` (et ce `AGENTS.md`).
6. Lancer `./scripts/vpsctl.sh check`, `./scripts/vpsctl.sh audit-git`, puis commiter et pousser sur GitHub.

## 6. Synchronisation GitHub

- Remote : `origin` → `git@github.com:Giribaldi/vps.git` (branche `master`).
- Clé SSH déjà configurée pour l'utilisateur système `debian` (compte GitHub `Giribaldi`).
- Toujours exécuter `./scripts/vpsctl.sh audit-git` et `git diff --cached --name-only` avant de commiter et pousser.
