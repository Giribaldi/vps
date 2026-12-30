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

1. **Secrets & données privées** : ne jamais afficher, copier dans un log ou commiter les fichiers `.env` en clair, `ops/restic/restic.env`, clés privées `age` (`/home/debian/.config/sops/age/keys.txt`), mots de passe, `letsencrypt/acme.json`, ni les sauvegardes (`*.ksd`, `*.tar.gz`, `*.zip`, `game/`, `server-files/`, `backups/`). Après toute modification d'un `.env`, lancer `./scripts/vpsctl.sh secrets encrypt <cible>` pour mettre à jour le `.env.enc` chiffré.
2. **Audit Git systématique** : toujours lancer `./scripts/vpsctl.sh audit-git` avant un commit/push (contrôle aussi que tout `*.env.enc` est bien chiffré SOPS et qu'aucune clé privée age n'est présente).
3. **Sauvegarde avant changement destructif** : effectuer `./scripts/vpsctl.sh backup <stack>` avant toute mise à jour d'image, changement de tag ou migration de données.
4. **Arrêt gracieux uniquement** : utiliser `./scripts/vpsctl.sh stop <stack>` ou `docker compose stop`/`down` afin de respecter `stop_grace_period`. Ne jamais utiliser `docker kill` ou `rm -f` sauf blocage avéré et validé par l'utilisateur.
5. **Images épinglées** : conserver des tags d'images explicites (ne pas basculer sur `:latest` sans accord).

## 3. Gestion de la capacité du VPS

- Le VPS dispose de **6 vCPU**, **11 Go de RAM + 4 Go de swap** (`/swapfile`, `vm.swappiness=10`) et **99 Go de SSD**.
- Pare-feu **UFW actif** : ne pas oublier d'ouvrir le port UDP d'un nouveau jeu (`sudo ufw allow <port>/udp comment '<jeu>'`).
- Toujours lier les interfaces d'administration (Dockge, Beszel, etc.) exclusivement à l'IP Tailscale `100.99.96.68` (Docker contourne UFW sur `0.0.0.0`).
- Avant de démarrer un second serveur de jeu en parallèle, vérifier qu'il reste une marge confortable de RAM et d'espace disque (un serveur dédié consomme couramment 2 à 8 Go de RAM et plusieurs Go de disque).
- Si la mémoire disponible est insuffisante, arrêter proprement (après backup) un serveur inutilisé avant d'en lancer un autre.

## 4. Runbook par service

### `traefik` (Reverse proxy HTTP/HTTPS)
- Ports : `80/tcp`, `443/tcp`. Réseau externe : `proxy`.
- **Géré désormais depuis `stacks/traefik`** (bascule effectuée depuis `/opt/infra/traefik`, où un repère `MOVED_TO_VPS_HUB.txt` a été laissé). Le dossier racine historique `traefik/` reste conservé par prudence.

### `dockge` & `beszel` (Administration et monitoring — Tailscale uniquement)
- **Dockge** : `louislam/dockge:1.5.0`, lié strictement à `100.99.96.68:5001`. Pilote directement `/home/debian/vps-hub/stacks`.
- **Beszel** : `henrygd/beszel:0.22.0` (hub lié strictement à `100.99.96.68:8090`) + `henrygd/beszel-agent:0.22.0` (communication par socket Unix `/beszel_socket/beszel.sock`). Tant que `BESZEL_KEY` est vide dans `stacks/beszel/.env`, `./scripts/vpsctl.sh start beszel` ne démarre que le hub.

### Backups (`ops/restic/`) & secrets (`SOPS + age`)
- Timer systemd quotidien `vps-hub-backup.timer` (`04h00 UTC`) → `/home/debian/vps-hub/ops/restic/backup.sh`.
- Vérifier l'état avec `systemctl status vps-hub-backup.timer` et `journalctl -u vps-hub-backup.service -n 40`.
- Secrets chiffrés : `./scripts/vpsctl.sh secrets status|encrypt|decrypt [cible]`. Ne jamais supprimer ni afficher `/home/debian/.config/sops/age/keys.txt`.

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
- État : arrêté proprement (`down`), sauvegardé et `.env` chiffré dans `.env.enc`.

### `satisfactory` (Serveur dédié Satisfactory 1.1+)
- Image épinglée : `robtme/satisfactory-server:v1.10.0` (nouveau nom de `wolveix/satisfactory-server`, `stop_grace_period: 60s`).
- Ports (ouverts dans UFW) : `7777/tcp`, `7777/udp` (jeu + API HTTPS), `8888/tcp` (reliable messaging 1.1+).
- **RAM** : à faire tourner **seul** sans Romestead ni Enshrouded (`MEMORY_LIMIT=10G` par défaut).
- Définir `SERVERADMINPASSWORD` dans `.env` avant le 1er démarrage pour auto-réclamer le serveur (puis `./scripts/vpsctl.sh secrets encrypt satisfactory`).
- Backup : `./scripts/vpsctl.sh backup satisfactory` (archive `data/saved/` uniquement, inclus dans Restic ; ne jamais sauvegarder `data/gamefiles/`).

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
