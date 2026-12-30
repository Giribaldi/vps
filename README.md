# VPS Hub (`vps-a7cf07f2`)

Dépôt centralisé de configuration pour gérer le VPS OVH et les serveurs de jeux dédiés (Docker Compose), versionné sur GitHub **sans aucun secret ni sauvegarde**.

## Caractéristiques du VPS

| Composant | Détail |
|---|---|
| Hôte | `vps-a7cf07f2` (Debian 13) |
| CPU | 6 vCPU |
| RAM | 11 Go (sans swap) |
| Disque | 99 Go SSD (`/` et `/home`) |
| Runtime | Docker + Docker Compose v5 |
| Réseau privé | Tailscale actif |

## État des stacks

| Stack | Rôle | Image | Ports | État actuel | Documentation |
|---|---|---|---|---|---|
| `traefik` | Reverse proxy HTTP/HTTPS & TLS | `traefik:v3.7.8` | `80/tcp`, `443/tcp` | **En ligne** (tourne depuis `/opt/infra/traefik`) | [stacks/traefik/README.md](stacks/traefik/README.md) |
| `enshrouded` | Serveur dédié Enshrouded (1.0) | `mornedhels/enshrouded-server:1.8.0-proton` | `15637/udp` | **Arrêté** (sauvegardé et migré ici) | [stacks/enshrouded/README.md](stacks/enshrouded/README.md) |
| `romestead` | Serveur dédié Romestead | `indifferentbroccoli/romestead-server-docker:v1.0.1` | `8050/udp` | **Prêt à configurer** (non démarré) | [stacks/romestead/README.md](stacks/romestead/README.md) |
| `hytale` | Serveur dédié Hytale + Panel web | `ketbom/hytale-server:latest` / `ketbom/hytale-panel:latest` | `5520/udp` (+ `/panel` via Traefik) | **Arrêté** (config importée, données dans `/home/debian/server/hytale/data`) | [stacks/hytale/README.md](stacks/hytale/README.md) |
| `core-keeper` | Serveur dédié Core Keeper | `escaping/core-keeper-dedicated` | — (Game ID Steam) | **Arrêté** (config modernisée) | [stacks/core-keeper/README.md](stacks/core-keeper/README.md) |
| `project-zomboid` | Serveur dédié Project Zomboid | `afey/zomboid` | `8766-8767/udp`, `16261/udp`, `16262-16272`, `27015` | **Arrêté** (config nettoyée de tout secret) | [stacks/project-zomboid/README.md](stacks/project-zomboid/README.md) |

### Services externes / archives

- **`archive/`** ([archive/README.md](archive/README.md)) : anciennes configurations hors jeux nettoyées de tout secret (`plex`, `giribaldi-fr`, `gitlab`), conservées comme référence uniquement.
- **`sorapp`** : présent dans `/home/debian/server/sorapp`, mais déjà versionné dans son propre dépôt GitHub (`Giribaldi/sorapp`).
- **Autres dossiers locaux (`/home/debian/server/`)** :
  - `/home/debian/server/hytale` (données runtime ~3,6 Go non copiées dans Git)
  - `/home/debian/server/traefik` (ancien Traefik/Portainer, remplacé par `/opt/infra/traefik`)
  - `/home/debian/server/save old server` (archives d'origine conservées sur disque)

## Structure du dépôt

```text
vps-hub/
├── AGENTS.md                       # Guide opérationnel pour les futures sessions d'agents
├── README.md                       # Cette documentation
├── .gitignore                      # Exclut strictement .env, certificats, mondes et backups
├── archive/                        # Anciennes configs hors jeux nettoyées (plex, giribaldi-fr, gitlab)
├── scripts/
│   └── vpsctl.sh                   # CLI unique de gestion du VPS et des serveurs de jeux
├── stacks/
│   ├── core-keeper/                # Stack Core Keeper (volumes nommés)
│   ├── enshrouded/                 # Stack Enshrouded (données privées migrées ici, hors Git)
│   ├── hytale/                     # Stack Hytale + panel web (données restées dans /home/debian/server/hytale/)
│   ├── project-zomboid/            # Stack Project Zomboid (sans mots de passe en dur)
│   ├── romestead/                  # Stack Romestead prêt à l'emploi
│   └── traefik/                    # Configuration Traefik de référence
└── traefik/                        # Config historique conservée pour compatibilité avec /opt/infra/traefik
```

## Commandes CLI (`./scripts/vpsctl.sh`)

```bash
./scripts/vpsctl.sh status                    # Vue complète : RAM/disque, Docker et stacks
./scripts/vpsctl.sh list                      # Liste les stacks, présence de .env et ports
./scripts/vpsctl.sh check [stack]             # Valide la syntaxe docker-compose.yml
./scripts/vpsctl.sh start <stack>             # Démarre un stack (avec garde-fous)
./scripts/vpsctl.sh stop <stack>              # Arrêt gracieux (respecte stop_grace_period)
./scripts/vpsctl.sh restart <stack>           # Arrêt propre + redémarrage
./scripts/vpsctl.sh logs <stack> [lignes]     # Logs en temps réel (défaut : 100 lignes)
./scripts/vpsctl.sh update <stack>            # Pull nouvelle image + redémarrage (backup avant !)
./scripts/vpsctl.sh backup <stack>            # Sauvegarde (enshrouded, romestead, traefik)
./scripts/vpsctl.sh cmd romestead "<cmd>"     # Commande console live (list, save, say, ...)
./scripts/vpsctl.sh audit-git                 # Vérifie qu'aucun secret/backup n'est indexé
```

## Lancer Romestead (quand tu es prêt)

```bash
cd /home/debian/vps-hub
cp stacks/romestead/.env.example stacks/romestead/.env
chmod 600 stacks/romestead/.env
# Édite stacks/romestead/.env : vérifie AUTO_START_WORLD_NAME (obligatoire !) et définis PASSWORD
nano stacks/romestead/.env

./scripts/vpsctl.sh check romestead
./scripts/vpsctl.sh start romestead
./scripts/vpsctl.sh logs romestead 100
```

N'oublie pas d'ouvrir le port **UDP 8050** dans le pare-feu de l'hébergeur si ce n'est pas déjà fait.

## Workflow GitHub & confidentialité

Le dépôt distant configuré est `git@github.com:Giribaldi/vps.git` (branche `master`).

Avant chaque push :
```bash
./scripts/vpsctl.sh check
./scripts/vpsctl.sh audit-git
git status
git add .
git commit -m "Description claire de la modification"
git push
```

**Ne jamais commiter** : `.env`, `acme.json`, certificats/clés, sauvegardes (`*.ksd`, `*.tar.gz`, `*.zip`, `backups/`), `stacks/enshrouded/game/`, `stacks/romestead/server-files/`.
