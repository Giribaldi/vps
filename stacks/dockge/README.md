# Stack Dockge (Interface web Docker Compose — Tailscale uniquement)

Interface web légère (`louislam/dockge:1.5.0`) pilotant directement les dossiers de `/home/debian/vps-hub/stacks`.

## Accès

- **URL (Tailscale uniquement)** : `http://100.99.96.68:5001`
- Le port `5001` est lié exclusivement à `TAILSCALE_IP` (`100.99.96.68`) et n'est **pas** exposé sur Internet.
- Au premier accès, créez immédiatement le compte administrateur.

## Gestion

```bash
cd /home/debian/vps-hub
./scripts/vpsctl.sh start dockge
./scripts/vpsctl.sh logs dockge 50
./scripts/vpsctl.sh stop dockge
```

Les données internes (`./data/`) sont exclues de Git et sauvegardées par Restic.
