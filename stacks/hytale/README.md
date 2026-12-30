# Stack Hytale (Serveur dédié + Panel)

Configuration Docker Compose de référence pour **Hytale** (`ketbom/hytale-server:latest`) et son panel web (`ketbom/hytale-panel:latest`) exposé via Traefik.

## Ports et réseau

| Service | Port / Exposition | Réseau |
|---|---|---|
| `hytale-server` | `5520/udp` (configurable via `BIND_PORT`) | `proxy` (externe) |
| `hytale-panel` | `/panel` et `/socket.io` sur `HYTALE_PANEL_HOST` (port interne `3000`) | `proxy` (externe) |

> [!NOTE]
> Le label Traefik référence le middleware `auth@docker` présent sur l'ancienne config Traefik. Vérifiez qu'il existe dans le Traefik actif, ou ajustez `HYTALE_PANEL_MIDDLEWARES` dans `.env` (ex. `panel-strip` uniquement ou un middleware de votre choix) avant d'exposer le panel.

## Données existantes (non migrées dans ce dépôt)

Les fichiers du serveur (~3,6 Go, appartenant à l'UID `1001`) sont restés dans `/home/debian/server/hytale/data` (ainsi que `tokens/`) et **ne sont ni copiés ni suivis par Git**.

Avant de relancer Hytale depuis `vps-hub` en conservant le monde existant :

```bash
mv /home/debian/server/hytale/data /home/debian/vps-hub/stacks/hytale/data
mv /home/debian/server/hytale/tokens /home/debian/vps-hub/stacks/hytale/tokens
```

Ne commitez **jamais** `data/`, `tokens/`, `.hytale-downloader-credentials.json`, `auth.enc`, `Assets.zip` ni `HytaleServer.jar`.

## Mise en route

```bash
cd /home/debian/vps-hub
cp stacks/hytale/.env.example stacks/hytale/.env
chmod 600 stacks/hytale/.env
./scripts/vpsctl.sh check hytale
./scripts/vpsctl.sh start hytale
./scripts/vpsctl.sh logs hytale 100
```

## Sauvegarde et arrêt

```bash
./scripts/vpsctl.sh backup hytale   # Archive universe/ et les *.json non sensibles si data/ est présent
./scripts/vpsctl.sh stop hytale     # Arrêt gracieux (30s)
```
