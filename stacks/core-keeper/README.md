# Stack Core Keeper (Serveur dédié)

Configuration Docker Compose modernisée pour **Core Keeper** (`escaping/core-keeper-dedicated`), sans reprise de l'ancien `core.env`.

## Stockage et cycle de vie

- Les fichiers du jeu et les sauvegardes utilisent deux **volumes Docker nommés** : `server-files` (`/home/steam/core-keeper-dedicated`) et `server-data` (`/home/steam/core-keeper-data`).
- `stop_grace_period: 2m` laisse le temps au serveur de sauvegarder proprement avant extinction.

## Mise en route

```bash
cd /home/debian/vps-hub
cp stacks/core-keeper/.env.example stacks/core-keeper/.env
chmod 600 stacks/core-keeper/.env
# Ajuster WORLD_NAME / WORLD_SEED / GAME_ID / MAX_PLAYERS si besoin
./scripts/vpsctl.sh check core-keeper
./scripts/vpsctl.sh start core-keeper
./scripts/vpsctl.sh logs core-keeper 100
```

Le `Game ID` généré apparaît dans les logs (`./scripts/vpsctl.sh logs core-keeper 100`).

## Sauvegarde

Les données étant dans des volumes Docker nommés, utilisez `./scripts/vpsctl.sh backup core-keeper` pour afficher la commande de sauvegarde adaptée (`docker run --rm -v ... tar`), ou arrêtez le serveur avant de sauvegarder le volume `core-keeper_server-data`.
