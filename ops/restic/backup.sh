#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="/home/debian/vps-hub"
ENV_FILE="${REPO_ROOT}/ops/restic/restic.env"

log() {
  echo "[$(date -u +%Y-%m-%dT%H:%M:%SZ)] $*"
}

notify_failure() {
  local line="$1"
  log "ERREUR : échec du backup (ligne ${line})." >&2
  if [[ -n "${DISCORD_WEBHOOK_URL:-}" ]]; then
    curl -fsS -H 'Content-Type: application/json' \
      -d "{\"content\":\"[vps-hub] Echec du backup Restic sur $(hostname) (ligne ${line}). Consultez journalctl -u vps-hub-backup.service.\"}" \
      "${DISCORD_WEBHOOK_URL}" >/dev/null 2>&1 || true
  fi
}

trap 'notify_failure ${LINENO}' ERR

[[ -f "${ENV_FILE}" ]] || { log "Fichier introuvable : ${ENV_FILE}" >&2; exit 1; }

set -a
# shellcheck disable=SC1090
source "${ENV_FILE}"
set +a

: "${RESTIC_REPOSITORY:?RESTIC_REPOSITORY doit être défini dans restic.env}"
: "${RESTIC_PASSWORD:?RESTIC_PASSWORD doit être défini dans restic.env}"

# Pré-hooks à chaud pour les serveurs de jeux actifs
if docker inspect -f '{{.State.Running}}' enshrouded-server 2>/dev/null | grep -qx 'true'; then
  log "Pre-hook Enshrouded : enshrouded-backup..."
  docker exec enshrouded-server /usr/local/etc/enshrouded/enshrouded-backup
fi

if docker inspect -f '{{.State.Running}}' romestead-server 2>/dev/null | grep -qx 'true'; then
  log "Pre-hook Romestead : save..."
  docker exec -i romestead-server bash -c 'printf "save\n" > /tmp/romestead-stdin'
  sleep 3
fi

# Initialisation automatique du dépôt Restic si nécessaire
if ! restic snapshots >/dev/null 2>&1; then
  log "Initialisation du dépôt Restic : ${RESTIC_REPOSITORY}"
  restic init
fi

# Collecte dynamique des chemins existants
CANDIDATES=(
  "${REPO_ROOT}/stacks/traefik/letsencrypt"
  "${REPO_ROOT}/stacks/enshrouded/game/server/savegame"
  "${REPO_ROOT}/stacks/enshrouded/game/server/enshrouded_server.json"
  "${REPO_ROOT}/stacks/romestead/server-files"
  "${REPO_ROOT}/stacks/satisfactory/data/saved"
  "${REPO_ROOT}/stacks/dockge/data"
  "${REPO_ROOT}/stacks/beszel/beszel_data"
  "${REPO_ROOT}/stacks/project-zomboid/server-data"
  "/home/debian/server/hytale/data/universe"
  "${ENV_FILE}"
)

shopt -s nullglob
for envp in "${REPO_ROOT}"/stacks/*/.env; do
  CANDIDATES+=("${envp}")
done
shopt -u nullglob

PATHS=()
for p in "${CANDIDATES[@]}"; do
  if [[ -e "${p}" ]]; then
    PATHS+=("${p}")
  fi
done

if [[ "${#PATHS[@]}" -eq 0 ]]; then
  log "Aucun chemin à sauvegarder." >&2
  exit 1
fi

log "Démarrage backup Restic (${#PATHS[@]} cibles)..."
restic backup \
  --tag vps-hub \
  --exclude='*.dll' \
  --exclude='*.so' \
  --exclude='*.exe' \
  --exclude='Assets.zip' \
  --exclude='HytaleServer.jar' \
  --exclude='*.log' \
  "${PATHS[@]}"

log "Application de la politique de rétention (daily=${KEEP_DAILY:-7}, weekly=${KEEP_WEEKLY:-4}, monthly=${KEEP_MONTHLY:-6})..."
restic forget --prune \
  --keep-daily "${KEEP_DAILY:-7}" \
  --keep-weekly "${KEEP_WEEKLY:-4}" \
  --keep-monthly "${KEEP_MONTHLY:-6}"

log "Vérification légère d'intégrité (5%)..."
restic check --read-data-subset=5%

log "Backup Restic terminé avec succès."
