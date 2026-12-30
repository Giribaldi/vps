# Backups chiffrés automatisés (Restic + systemd)

Ce dossier configure la sauvegarde quotidienne chiffrée (`04h00 UTC` + délai aléatoire de 15 min) des mondes de jeux, de `letsencrypt/`, des données `dockge`/`beszel` et des fichiers `.env`.

## État actuel

- Dépôt par défaut : `/var/backups/restic` (chiffré, permissions `700`).
- Secrets : `ops/restic/restic.env` (hors Git) et sa copie chiffrée `ops/restic/restic.env.enc` (versionnée via SOPS + age).
- Timer actif : `vps-hub-backup.timer` → exécute `vps-hub-backup.service` → `/home/debian/vps-hub/ops/restic/backup.sh`.
- Rétention : 7 quotidiens, 4 hebdomadaires, 6 mensuels + vérification d'intégrité (`5%`).

## Basculer vers un stockage hors-site (recommandé)

1. Éditer `ops/restic/restic.env` et remplacer `RESTIC_REPOSITORY` (+ identifiants S3/R2/B2/OVH ou SFTP Tailscale — voir [restic.env.example](restic.env.example)).
2. Re-chiffrer le fichier pour GitHub :
   ```bash
   cd /home/debian/vps-hub
   ./scripts/vpsctl.sh secrets encrypt restic
   ```
3. Tester immédiatement une sauvegarde :
   ```bash
   sudo systemctl start vps-hub-backup.service
   sudo journalctl -u vps-hub-backup.service -n 40 --no-pager
   ```

## Lister et restaurer un snapshot

```bash
# Lister les snapshots
sudo bash -c 'set -a && source /home/debian/vps-hub/ops/restic/restic.env && set +a && restic snapshots'

# Restaurer le dernier snapshot dans un dossier temporaire
sudo bash -c 'set -a && source /home/debian/vps-hub/ops/restic/restic.env && set +a && restic restore latest --target /tmp/restore'
```

*(Pour une restauration ciblée, ajouter `--include /home/debian/vps-hub/stacks/enshrouded/game/server/savegame`.)*
