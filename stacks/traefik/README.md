# Stack Traefik (Reverse Proxy & TLS)

Reverse proxy HTTP/HTTPS central du VPS (`traefik:v3.7.8`), exposant les ports `80/tcp` et `443/tcp` avec génération automatique des certificats Let's Encrypt.

## État actuel

> [!IMPORTANT]
> Le conteneur `traefik` **tourne actuellement depuis `/opt/infra/traefik`** afin d'éviter toute coupure réseau ou régénération de certificat TLS.
> Ce dossier contient une copie de référence de sa configuration (`docker-compose.yml` et `.env.example`).

## Prérequis réseau

Le stack utilise le réseau Docker externe `proxy` :

```bash
docker network create proxy
```

## Procédure de bascule vers `/home/debian/vps-hub/stacks/traefik`

Effectuer cette opération uniquement lors d'une maintenance acceptant une brève coupure HTTP/HTTPS (quelques secondes) :

1. Vérifier que `/opt/infra/traefik/.env` et `/opt/infra/traefik/letsencrypt/acme.json` existent.
2. Copier les fichiers privés (non suivis par Git) en préservant les permissions :
   ```bash
   cp -a /opt/infra/traefik/.env /home/debian/vps-hub/stacks/traefik/.env
   cp -a /opt/infra/traefik/letsencrypt /home/debian/vps-hub/stacks/traefik/letsencrypt
   chmod 600 /home/debian/vps-hub/stacks/traefik/letsencrypt/acme.json
   ```
3. Valider la configuration depuis `/home/debian/vps-hub` :
   ```bash
   ./scripts/vpsctl.sh check traefik
   ```
4. Arrêter et retirer l'ancien conteneur depuis `/opt/infra/traefik` :
   ```bash
   docker compose -f /opt/infra/traefik/compose.yml down
   ```
5. Démarrer la nouvelle instance depuis `/home/debian/vps-hub` :
   ```bash
   ./scripts/vpsctl.sh start traefik
   ```
6. Vérifier le bon fonctionnement et l'absence d'erreur TLS :
   ```bash
   ./scripts/vpsctl.sh status
   ./scripts/vpsctl.sh logs traefik 50
   ```
7. En cas de problème, arrêter la nouvelle instance (`./scripts/vpsctl.sh stop traefik`) et relancer l'ancienne (`docker compose -f /opt/infra/traefik/compose.yml up -d`).

## Sauvegarde

```bash
./scripts/vpsctl.sh backup traefik
```
Archive `letsencrypt/acme.json` (permissions `600`) dans `stacks/traefik/backups/`.
