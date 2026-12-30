# Archives de configurations (hors jeux)

Ce dossier regroupe d'anciennes configurations Docker Compose retrouvées sur le serveur (`save old server/`), **nettoyées de tout secret** et conservées uniquement à titre de référence.

Elles ne sont **pas** pilotées directement par `./scripts/vpsctl.sh` (qui gère `stacks/`).

| Dossier | Service | Remarques |
|---|---|---|
| `plex/` | Plex Media Server (`plexinc/pms-docker:public`) | `PLEX_CLAIM` déplacé dans `.env.example` (aucun token en dur). |
| `giribaldi-fr/` | Site web `giribaldi.fr` | Image privée sur `registry.giribaldi.fr`, routage Traefik `websecure`. |
| `gitlab/` | GitLab EE + GitLab Runner | Attention : `22:22` entre en conflit avec OpenSSH de l'hôte si lancé tel quel. |

> [!NOTE]
> Le projet `sorapp` (présent dans `/home/debian/server/sorapp`) dispose déjà de son propre dépôt GitHub (`Giribaldi/sorapp`) et n'est donc pas dupliqué ici.
