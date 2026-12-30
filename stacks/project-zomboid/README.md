# Stack Project Zomboid (Serveur dédié)

Configuration Docker Compose de référence pour **Project Zomboid** (`afey/zomboid`), nettoyée de tout mot de passe en dur.

## Ports et réseau

| Port | Protocole | Usage |
|---|---|---|
| `8766`, `8767` | UDP | Steam query / connexion |
| `16261` | UDP | Connexion jeu principale |
| `16262-16272` | TCP (plage) | Slots joueurs / trafic direct |
| `27015` | TCP | RCON / Steam |

Réseau requis : `proxy` (externe).

## Mise en route

> [!CAUTION]
> Remplacez impérativement `ADMIN_PASSWORD=change-me-in-env` par un vrai mot de passe dans `stacks/project-zomboid/.env`. `./scripts/vpsctl.sh start project-zomboid` bloque le démarrage si la valeur factice est encore présente.

```bash
cd /home/debian/vps-hub
cp stacks/project-zomboid/.env.example stacks/project-zomboid/.env
chmod 600 stacks/project-zomboid/.env
nano stacks/project-zomboid/.env
./scripts/vpsctl.sh check project-zomboid
./scripts/vpsctl.sh start project-zomboid
./scripts/vpsctl.sh logs project-zomboid 100
```

## Sauvegarde

Les dossiers `./server-data`, `./server-files` et `backups/` sont exclus de Git.

```bash
./scripts/vpsctl.sh backup project-zomboid
./scripts/vpsctl.sh stop project-zomboid
```
