# Stack Satisfactory (Serveur dédié 1.1+)

Serveur dédié **Satisfactory** basé sur l'image officielle [`robtme/satisfactory-server:v1.10.0`](https://github.com/robtme/satisfactory-server) (nouveau nom de `wolveix/satisfactory-server`).

## Ressources et ports

- **RAM** : **à faire tourner seul** (sans Romestead ni Enshrouded en parallèle). La limite par défaut est fixée à `10G` pour préserver l'OS et les services d'administration (`traefik`, `dockge`, `beszel`).
- **Disque** : prévoir ~10 à 15 Go (`./data/gamefiles` + `./data/saved` + `./data/backups`).
- **Ports (déjà ouverts dans UFW)** :
  - `7777/tcp` et `7777/udp` : trafic jeu + API HTTPS interne
  - `8888/tcp` : reliable messaging (requis depuis Satisfactory 1.1)

*(Si le pare-feu réseau OVH est activé dans l'espace client OVHcloud, pensez à autoriser ces 3 règles.)*

## Mise en route

Depuis la racine du dépôt (`/home/debian/vps-hub`) :

1. Créer le fichier `.env` local (exclu de Git) :
   ```bash
   cp stacks/satisfactory/.env.example stacks/satisfactory/.env
   chmod 600 stacks/satisfactory/.env
   ```
2. Éditer `stacks/satisfactory/.env` et renseigner `SERVERADMINPASSWORD` (et optionnellement `SERVERPASSWORD`) afin de réclamer automatiquement le serveur au premier démarrage.
3. Chiffrer le `.env` pour GitHub :
   ```bash
   ./scripts/vpsctl.sh secrets encrypt satisfactory
   ```
4. Valider et démarrer :
   ```bash
   ./scripts/vpsctl.sh check satisfactory
   ./scripts/vpsctl.sh start satisfactory
   ./scripts/vpsctl.sh logs satisfactory 100
   ```

> [!NOTE]
> Une fois le serveur réclamé, les mots de passe, le nom, l'option **Auto-Pause** (pause automatique quand personne n'est connecté) et l'intervalle d'autosave se règlent directement depuis le **Server Manager** en jeu.

## Sauvegarde, mise à jour et arrêt

- **Sauvegarde manuelle** (archive `./data/saved/` uniquement, jamais les ~8 Go de `gamefiles/`) :
  ```bash
  ./scripts/vpsctl.sh backup satisfactory
  ```
- **Sauvegarde automatique** : `stacks/satisfactory/data/saved` est inclus dans le backup quotidien Restic (`04h00 UTC`).
- **Mise à jour** : par défaut (`SKIPUPDATE=false`), le jeu se met à jour automatiquement au redémarrage du conteneur.
- **Arrêt propre** (`stop_grace_period: 60s`) :
  ```bash
  ./scripts/vpsctl.sh stop satisfactory
  ```
