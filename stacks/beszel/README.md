# Stack Beszel (Monitoring VPS & Docker — Tailscale uniquement)

Monitoring léger CPU/RAM/disque/conteneurs (`henrygd/beszel:0.22.0` + `henrygd/beszel-agent:0.22.0`) communiquant par socket Unix partagé.

## Accès

- **URL (Tailscale uniquement)** : `http://100.99.96.68:8090`
- Le port `8090` est lié exclusivement à `TAILSCALE_IP` (`100.99.96.68`) et n'est **pas** exposé sur Internet.

## Activer `beszel-agent` (30 secondes après le premier accès)

1. Ouvrez `http://100.99.96.68:8090` et créez le compte administrateur.
2. Cliquez sur **Add System** :
   - **Name** : `vps-a7cf07f2`
   - **Host / IP** : `/beszel_socket/beszel.sock`
3. Copiez la clé publique (`KEY`) et le `TOKEN` affichés dans `stacks/beszel/.env` (`BESZEL_KEY` et `BESZEL_TOKEN`).
4. Chiffrez les secrets et démarrez l'agent :
   ```bash
   cd /home/debian/vps-hub
   ./scripts/vpsctl.sh secrets encrypt beszel
   ./scripts/vpsctl.sh start beszel
   ```

Tant que `BESZEL_KEY` est vide, `./scripts/vpsctl.sh start beszel` ne démarre que le hub `beszel`.

Les données (`./beszel_data/`, `./beszel_agent_data/`, `./beszel_socket/`) sont exclues de Git ; `beszel_data/` est sauvegardé par Restic.
