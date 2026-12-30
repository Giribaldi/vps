# Enshrouded dedicated server (1.0)

> [!NOTE]
> Ce stack a été migré depuis `/home/debian/server/enshrouded` vers `/home/debian/vps-hub/stacks/enshrouded`. Il est actuellement **arrêté** (sauvegarde effectuée avant l'arrêt).

## Raccourcis CLI (`vpsctl.sh`)

Depuis la racine du dépôt (`/home/debian/vps-hub`) :

```bash
./scripts/vpsctl.sh start enshrouded      # Démarrer le serveur
./scripts/vpsctl.sh stop enshrouded       # Arrêt propre (90s de grâce)
./scripts/vpsctl.sh logs enshrouded 100   # Suivre les logs
./scripts/vpsctl.sh backup enshrouded     # Sauvegarde (enshrouded-backup + archive tar.gz)
./scripts/vpsctl.sh check enshrouded      # Valider le docker-compose.yml
./scripts/vpsctl.sh update enshrouded     # Pull image + redémarrage (sauvegarder avant !)
```

---

## Détails de la configuration

The supplied `world1.ksd` has been copied to
`game/server/savegame/world0.ksd`, the world slot loaded by the dedicated
server. The original file is preserved. This uses the 1.0 `.ksd` format;
the old hexadecimal save filenames are not needed.

The image is pinned to `mornedhels/enshrouded-server:1.8.0-proton`.
**1.8.0 is the container version**, whose release adds support for Enshrouded
1.0 saves and backups. SteamCMD installs the current game server from the
`public` branch (App 2278520); players must use the matching Steam PC build.
The game build itself is not frozen to 1.0.0.0.

Edit `.env` to change the server name, slots (currently 4), port, difficulty,
or passwords. Separate Admin, Friends, and BackupAdmin passwords have already been generated
in that private file. Share the Friends password with players; it grants
building, world editing, and inventory access. The Admin password also grants
kick/ban permission. Difficulty is configured as `Default`; choose the matching
preset or configure Custom settings if your local game used different rules.

`BackupAdmin` has the same in-game permissions as Admin and uses the separate
`SERVER_BACKUP_ADMIN_PASSWORD` in `.env`. Give only that password to your
trusted backup administrator through a password manager's secure sharing
feature. Keep using the Friends password for ordinary play; your friend can
leave and rejoin with the BackupAdmin password when administration is needed.
This role grants game permissions, including kick/ban and base/world editing.
It does not grant host, Docker, dashboard, or server configuration file access.

Enshrouded dedicated server roles authenticate using the join password, so
anyone who learns that password can use the role. The game does not provide
MFA or bind this credential to your friend's Steam account. Keep it unique,
store it in a password manager, and do not share your entire `.env` file.
To revoke access, replace just `SERVER_BACKUP_ADMIN_PASSWORD` with a new random
password and run `docker compose up -d` from this directory (or `./scripts/vpsctl.sh restart enshrouded`). The resulting
container recreation disconnects current players and applies the new password.
Removing the environment variable alone is insufficient: the image preserves
existing roles in its generated JSON. Test an emergency login after deployment
and confirm that normal players still join using the Friends password.

Start manually from this directory:

```bash
cd /home/debian/vps-hub/stacks/enshrouded
docker compose config --quiet
docker compose up -d --pull always
docker compose logs -f --tail=100
```

The first start downloads the Windows dedicated server and initializes Proton.
Wait for `HostOnline` in the logs before joining. Ctrl+C leaves the log view
while the server continues running. In Enshrouded's Join menu, enable dedicated
servers and find the name configured in `.env`.

Allow inbound **UDP 15637** (or the configured port) in the host and hosting
provider firewalls; forward that UDP port if the host is behind a router.
The container publishes it directly. Traefik HTTP routing is not involved.

All runtime data persists under `game/`:

| Path | Contents |
| --- | --- |
| `game/server/savegame/world0.ksd` | Active world |
| `game/server/backups/` | Hourly ZIP snapshots, newest 168 retained |
| `game/server/logs/` | Game logs |
| `game/server/enshrouded_server.json` | Generated server configuration |

Use `.env`/Compose for settings defined there: they are applied again on
container startup. After changing `.env`, use `docker compose up -d`
to recreate the container with the new values. Keep `.env` and `game/` private;
both can contain the join passwords and are excluded from Git.

Stop gracefully (Compose allows 90 seconds for shutdown):

```bash
cd /home/debian/vps-hub
./scripts/vpsctl.sh stop enshrouded
```

The game checks for updates on container startup. Scheduled updates are
disabled. For a controlled update, with players disconnected:

```bash
cd /home/debian/vps-hub
./scripts/vpsctl.sh stop enshrouded
./scripts/vpsctl.sh backup enshrouded
docker compose -f stacks/enshrouded/docker-compose.yml up -d --pull always
```

The image tag stays pinned until you explicitly change it. For a manual backup
of the latest persisted save while running:

```bash
./scripts/vpsctl.sh backup enshrouded
```

The Wine-to-Proton migration backup is stored privately under
`.migration-backups/before-proton-20261025T154720Z/backup.tar.gz`. It contains
the pre-migration world, generated configuration, `.env`, Compose file, and README.
The world archive was checked against the active save by SHA-256 after shutdown.
Do not commit or share this archive: it contains server passwords.
`wine-performance.log` in the same directory preserves the logs for comparison.

To return to Wine, stop the server, change only the image tag back to
`mornedhels/enshrouded-server:1.8.0-wine`, then run `docker compose up -d`.
Keep the current `game/` directory to retain subsequent progress. Restore the
archived world only when intentionally rolling back to the migration time.

To restore, stop the container, archive the current savegame directory, extract
the chosen ZIP into `game/server/savegame/`, and start the container again.
Ensure restored files belong to the UID/GID in `.env`. Never copy the original
`world1.ksd` over the active world after playing on the server unless you intend
to roll back to that original progress. Copy backups off this machine too.

References: [container 1.8.0 release](https://github.com/mornedhels/enshrouded-server/releases/tag/1.8.0),
[1.0 backup implementation](https://github.com/mornedhels/enshrouded-server/blob/1.8.0/scripts/default/enshrouded-backup),
[server roles](https://enshrouded.zendesk.com/hc/en-us/articles/19191581489309-Server-Roles-Configuration),
[server configuration](https://enshrouded.zendesk.com/hc/en-us/articles/16055441447709-Dedicated-Server-Configuration).
