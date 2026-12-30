# Stack Traefik (Reverse Proxy & TLS)

Reverse proxy HTTP/HTTPS central du VPS (`traefik:v3.7.8`), exposant les ports `80/tcp` et `443/tcp` avec génération automatique des certificats Let's Encrypt.

## État actuel

- Le conteneur `traefik` **tourne depuis `/home/debian/vps-hub/stacks/traefik`** (bascule effectuée depuis `/opt/infra/traefik`).
- Les fichiers privés (`.env` et `letsencrypt/acme.json` en `600`) sont exclus de Git ; `.env` est aussi sauvegardé chiffré dans `.env.enc` (SOPS + age).
- L'ancien dossier `/opt/infra/traefik` a été conservé avec un repère `MOVED_TO_VPS_HUB.txt`.

## Gestion

```bash
cd /home/debian/vps-hub
./scripts/vpsctl.sh check traefik
./scripts/vpsctl.sh logs traefik 50
./scripts/vpsctl.sh backup traefik    # Archive letsencrypt/acme.json (600) dans backups/
```

## Prérequis réseau

Le stack utilise le réseau Docker externe `proxy` :

```bash
docker network create proxy
```
