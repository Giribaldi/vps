#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
STACKS_DIR="${REPO_ROOT}/stacks"

die() {
  echo "Erreur : $*" >&2
  exit 1
}

warn() {
  echo "Attention : $*" >&2
}

info() {
  echo "$*"
}

stack_dir() {
  local stack="${1:-}"
  [[ -n "${stack}" ]] || die "Nom de stack requis. Utilisez './scripts/vpsctl.sh list'."
  local dir="${STACKS_DIR}/${stack}"
  [[ -d "${dir}" ]] || die "Stack introuvable : '${stack}' (${dir})."
  [[ -f "${dir}/docker-compose.yml" ]] || die "Fichier docker-compose.yml absent pour '${stack}'."
  echo "${dir}"
}

get_env_value() {
  local file="$1"
  local key="$2"
  [[ -f "${file}" ]] || return 1
  local line
  line="$(grep -E "^[[:space:]]*${key}=" "${file}" | tail -n 1 || true)"
  [[ -n "${line}" ]] || return 1
  local val="${line#*=}"
  # Retirer les guillemets simples ou doubles englobants et le CR éventuel
  val="${val%$'\r'}"
  if [[ "${val}" =~ ^\"(.*)\"$ ]]; then
    val="${BASH_REMATCH[1]}"
  elif [[ "${val}" =~ ^\'(.*)\'$ ]]; then
    val="${BASH_REMATCH[1]}"
  fi
  echo "${val}"
}

get_compose_container_name() {
  local compose_file="$1"
  awk '/container_name:/ {print $2; exit}' "${compose_file}" | tr -d '"' | tr -d "'"
}

get_compose_ports() {
  local compose_file="$1"
  awk '
    /^[[:space:]]*ports:/ { in_ports=1; next }
    in_ports && /^[[:space:]]*-[[:space:]]*/ {
      line=$0
      sub(/^[[:space:]]*-[[:space:]]*/, "", line)
      gsub(/["'\'']/, "", line)
      ports = (ports ? ports ", " : "") line
      next
    }
    in_ports && !/^[[:space:]]*#/ && NF > 0 { in_ports=0 }
    END { print (ports ? ports : "-") }
  ' "${compose_file}"
}

is_stack_running() {
  local dir="$1"
  local cid
  cid="$(docker compose -f "${dir}/docker-compose.yml" ps -q --status running 2>/dev/null || true)"
  [[ -n "${cid}" ]]
}

cmd_help() {
  cat <<'EOF'
Usage : ./scripts/vpsctl.sh <commande> [arguments]

Commandes disponibles :
  status                    Affiche les ressources du VPS, les conteneurs Docker et l'état des stacks
  list                      Liste les stacks disponibles, présence du .env et ports configurés
  check [stack]             Valide docker-compose.yml (sur un stack ou tous)
  start <stack>             Démarre un stack (vérifie .env et prérequis critiques)
  stop <stack>              Arrêt gracieux d'un stack (respecte stop_grace_period)
  restart <stack>           Arrête proprement puis redémarre un stack
  logs <stack> [lignes]     Suit les logs d'un stack (défaut : 100 lignes)
  update <stack>            Télécharge la nouvelle image et recrée le conteneur (pensez au backup avant !)
  backup <stack>            Sauvegarde les données du stack (enshrouded, romestead, traefik)
  cmd <stack> <commande...> Envoie une commande console au serveur (supporté : romestead)
  secrets <action> [cible]  Gère les secrets SOPS + age : encrypt | decrypt | status (cible optionnelle : stack ou restic)
  audit-git                 Vérifie qu'aucun secret en clair ou fichier de sauvegarde n'est suivi/indexé par Git
  help                      Affiche cette aide
EOF
}

cmd_status() {
  info "=== Hôte ==="
  info "Hostname : $(hostname)"
  free -h
  echo ""
  df -h / /home

  echo ""
  info "=== Conteneurs Docker (tous) ==="
  docker ps -a --format "table {{.Names}}\t{{.Image}}\t{{.Status}}\t{{.Ports}}"

  local running_ids
  running_ids="$(docker ps -q 2>/dev/null || true)"
  if [[ -n "${running_ids}" ]]; then
    echo ""
    info "=== Consommation des conteneurs actifs ==="
    docker stats --no-stream --format "table {{.Name}}\t{{.CPUPerc}}\t{{.MemUsage}}\t{{.NetIO}}"
  fi

  echo ""
  info "=== État des stacks (vps-hub/stacks/) ==="
  printf "%-14s %-10s %-18s %s\n" "STACK" ".ENV" "ÉTAT" "DETAILS"
  printf "%-14s %-10s %-18s %s\n" "-----" "----" "----" "-------"

  for dir in "${STACKS_DIR}"/*/; do
    [[ -d "${dir}" ]] || continue
    local name compose_file env_state state detail cname ext_dir ext_state
    name="$(basename "${dir}")"
    compose_file="${dir}docker-compose.yml"
    [[ -f "${compose_file}" ]] || continue

    if [[ -f "${dir}.env" ]]; then
      env_state="present"
    else
      env_state="manquant"
    fi

    cname="$(get_compose_container_name "${compose_file}")"
    state="arrete"
    detail="-"

    if [[ -n "${cname}" ]] && docker inspect "${cname}" >/dev/null 2>&1; then
      ext_dir="$(docker inspect --format '{{index .Config.Labels "com.docker.compose.project.working_dir"}}' "${cname}" 2>/dev/null || true)"
      ext_state="$(docker inspect --format '{{.State.Status}}' "${cname}" 2>/dev/null || true)"
      if [[ "${ext_dir}" == "${dir%/}" ]]; then
        state="${ext_state}"
        detail="conteneur=${cname}"
      else
        state="${ext_state} (externe)"
        detail="actif depuis ${ext_dir:-inconnu}"
      fi
    fi

    printf "%-14s %-10s %-18s %s\n" "${name}" "${env_state}" "${state}" "${detail}"
  done
}

cmd_list() {
  printf "%-14s %-10s %s\n" "STACK" ".ENV" "PORTS"
  printf "%-14s %-10s %s\n" "-----" "----" "-----"
  for dir in "${STACKS_DIR}"/*/; do
    [[ -d "${dir}" ]] || continue
    local name compose_file env_state ports
    name="$(basename "${dir}")"
    compose_file="${dir}docker-compose.yml"
    [[ -f "${compose_file}" ]] || continue
    if [[ -f "${dir}.env" ]]; then
      env_state="present"
    else
      env_state="manquant"
    fi
    ports="$(get_compose_ports "${compose_file}")"
    printf "%-14s %-10s %s\n" "${name}" "${env_state}" "${ports}"
  done
}

check_one_stack() {
  local name="$1"
  local dir
  dir="$(stack_dir "${name}")"
  if [[ -f "${dir}/.env" ]]; then
    (cd "${dir}" && docker compose --env-file .env config --quiet)
    info "[OK] ${name} (validé avec .env)"
  elif [[ -f "${dir}/.env.example" ]]; then
    (cd "${dir}" && docker compose --env-file .env.example config --quiet)
    info "[OK] ${name} (validation à blanc avec .env.example — .env absent)"
  else
    (cd "${dir}" && docker compose config --quiet)
    info "[OK] ${name} (validé sans fichier .env)"
  fi
}

cmd_check() {
  local target="${1:-}"
  local rc=0
  if [[ -n "${target}" ]]; then
    check_one_stack "${target}" || rc=1
  else
    for dir in "${STACKS_DIR}"/*/; do
      [[ -d "${dir}" ]] || continue
      [[ -f "${dir}docker-compose.yml" ]] || continue
      check_one_stack "$(basename "${dir}")" || rc=1
    done
  fi
  return "${rc}"
}

cmd_start() {
  local name="${1:-}"
  local dir
  dir="$(stack_dir "${name}")"

  if [[ ! -f "${dir}/.env" ]]; then
    die "Fichier .env absent pour '${name}'. Créez-le avec :
  cp stacks/${name}/.env.example stacks/${name}/.env && chmod 600 stacks/${name}/.env"
  fi

  case "${name}" in
    romestead)
      local world_name
      world_name="$(get_env_value "${dir}/.env" "AUTO_START_WORLD_NAME" || true)"
      if [[ -z "${world_name}" ]]; then
        die "AUTO_START_WORLD_NAME est vide ou absent dans stacks/romestead/.env.
Ce champ est obligatoire pour éviter une boucle de crash Console.ReadKey."
      fi
      ;;
    traefik)
      local ext_dir
      if docker inspect traefik >/dev/null 2>&1; then
        ext_dir="$(docker inspect --format '{{index .Config.Labels "com.docker.compose.project.working_dir"}}' traefik 2>/dev/null || true)"
        if [[ -n "${ext_dir}" && "${ext_dir}" != "${dir}" ]]; then
          die "Le conteneur 'traefik' existe déjà depuis '${ext_dir}'.
Consultez stacks/traefik/README.md avant toute bascule pour éviter toute coupure."
        fi
      fi
      if ! docker network inspect proxy >/dev/null 2>&1; then
        die "Le réseau Docker externe 'proxy' n'existe pas. Créez-le avec : docker network create proxy"
      fi
      ;;
    hytale)
      if ! docker network inspect proxy >/dev/null 2>&1; then
        die "Le réseau Docker externe 'proxy' n'existe pas. Créez-le avec : docker network create proxy"
      fi
      ;;
    project-zomboid)
      local admin_pwd
      admin_pwd="$(get_env_value "${dir}/.env" "ADMIN_PASSWORD" || true)"
      if [[ -z "${admin_pwd}" || "${admin_pwd}" == "change-me-in-env" ]]; then
        die "ADMIN_PASSWORD doit être défini avec un vrai mot de passe dans stacks/project-zomboid/.env."
      fi
      if ! docker network inspect proxy >/dev/null 2>&1; then
        die "Le réseau Docker externe 'proxy' n'existe pas. Créez-le avec : docker network create proxy"
      fi
      ;;
    beszel)
      local bkey
      bkey="$(get_env_value "${dir}/.env" "BESZEL_KEY" || true)"
      if [[ -z "${bkey}" ]]; then
        info "BESZEL_KEY est vide : démarrage du hub 'beszel' uniquement."
        info "Créez votre compte sur http://100.99.96.68:8090 puis renseignez BESZEL_KEY/BESZEL_TOKEN dans stacks/beszel/.env pour activer beszel-agent."
        (cd "${dir}" && docker compose up -d beszel)
        return 0
      fi
      ;;
  esac

  info "Démarrage de '${name}'..."
  (cd "${dir}" && docker compose up -d)
}

cmd_stop() {
  local name="${1:-}"
  local dir
  dir="$(stack_dir "${name}")"
  info "Arrêt gracieux de '${name}'..."
  (cd "${dir}" && docker compose stop)
}

cmd_restart() {
  local name="${1:-}"
  cmd_stop "${name}"
  cmd_start "${name}"
}

cmd_logs() {
  local name="${1:-}"
  local lines="${2:-100}"
  local dir
  dir="$(stack_dir "${name}")"
  (cd "${dir}" && docker compose logs -f --tail="${lines}")
}

cmd_update() {
  local name="${1:-}"
  local dir
  dir="$(stack_dir "${name}")"
  warn "Pensez à effectuer une sauvegarde avant la mise à jour : ./scripts/vpsctl.sh backup ${name}"
  (cd "${dir}" && docker compose pull && docker compose up -d)
}

cmd_backup() {
  local name="${1:-}"
  local dir ts backup_dir archive
  dir="$(stack_dir "${name}")"
  ts="$(date -u +%Y%m%dT%H%M%SZ)"
  backup_dir="${dir}/backups"
  mkdir -p "${backup_dir}"

  case "${name}" in
    enshrouded)
      if is_stack_running "${dir}"; then
        info "Exécution de enshrouded-backup à chaud..."
        (cd "${dir}" && docker compose exec -T enshrouded /usr/local/etc/enshrouded/enshrouded-backup)
      fi
      [[ -d "${dir}/game/server/savegame" ]] || die "Dossier de sauvegarde introuvable : ${dir}/game/server/savegame"
      archive="${backup_dir}/enshrouded-savegame-${ts}.tar.gz"
      tar -czf "${archive}" -C "${dir}/game/server" savegame
      chmod 600 "${archive}"
      info "Sauvegarde créée : ${archive}"
      ;;
    romestead)
      [[ -d "${dir}/server-files" ]] || die "Dossier introuvable : ${dir}/server-files (le serveur a-t-il déjà démarré ?)"
      if is_stack_running "${dir}"; then
        info "Envoi de la commande 'save' au serveur Romestead..."
        cmd_cmd romestead "save"
        sleep 3
      fi
      archive="${backup_dir}/romestead-${ts}.tar.gz"
      tar -czf "${archive}" -C "${dir}" server-files
      chmod 600 "${archive}"
      info "Sauvegarde créée : ${archive}"
      ;;
    traefik)
      local acme="${dir}/letsencrypt/acme.json"
      [[ -f "${acme}" ]] || die "Fichier introuvable : ${acme} (si Traefik tourne encore dans /opt/infra/traefik, sauvegardez-le depuis là-bas)."
      archive="${backup_dir}/traefik-acme-${ts}.tar.gz"
      tar -czf "${archive}" -C "${dir}/letsencrypt" acme.json
      chmod 600 "${archive}"
      info "Sauvegarde créée : ${archive}"
      ;;
    hytale)
      [[ -d "${dir}/data" ]] || die "Dossier introuvable : ${dir}/data (les données existantes sont restées dans /home/debian/server/hytale/data)."
      local -a items=()
      [[ -d "${dir}/data/universe" ]] && items+=("universe")
      local jf base
      shopt -s nullglob
      for jf in "${dir}/data"/*.json; do
        base="$(basename "${jf}")"
        [[ "${base}" == ".hytale-downloader-credentials.json" ]] && continue
        items+=("${base}")
      done
      shopt -u nullglob
      [[ "${#items[@]}" -gt 0 ]] || die "Aucune donnée à sauvegarder dans ${dir}/data (universe/ et *.json non sensibles absents)."
      archive="${backup_dir}/hytale-${ts}.tar.gz"
      tar -czf "${archive}" -C "${dir}/data" \
        --exclude='.hytale-downloader-credentials.json' \
        --exclude='Assets.zip' \
        --exclude='HytaleServer.jar' \
        --exclude='auth.enc' \
        "${items[@]}"
      chmod 600 "${archive}"
      info "Sauvegarde créée : ${archive}"
      ;;
    project-zomboid)
      [[ -d "${dir}/server-data" ]] || die "Dossier introuvable : ${dir}/server-data (le serveur a-t-il déjà démarré ?)."
      archive="${backup_dir}/project-zomboid-${ts}.tar.gz"
      tar -czf "${archive}" -C "${dir}" server-data
      chmod 600 "${archive}"
      info "Sauvegarde créée : ${archive}"
      ;;
    core-keeper)
      rmdir "${backup_dir}" 2>/dev/null || true
      info "Core Keeper utilise des volumes Docker nommés (core-keeper_server-data et core-keeper_server-files)."
      info "Sauvegarde manuelle recommandée (serveur arrêté) :"
      info "  mkdir -p stacks/core-keeper/backups && docker run --rm -v core-keeper_server-data:/data:ro -v ${dir}/backups:/backup alpine tar -czf /backup/core-keeper-${ts}.tar.gz -C /data ."
      ;;
    satisfactory)
      [[ -d "${dir}/data/saved" ]] || die "Dossier introuvable : ${dir}/data/saved (le serveur a-t-il déjà démarré ?)."
      archive="${backup_dir}/satisfactory-saved-${ts}.tar.gz"
      tar -czf "${archive}" -C "${dir}/data" saved
      chmod 600 "${archive}"
      info "Sauvegarde créée : ${archive}"
      ;;
    *)
      die "Sauvegarde non implémentée pour le stack '${name}'."
      ;;
  esac
}

cmd_cmd() {
  local name="${1:-}"
  shift || true
  local dir
  dir="$(stack_dir "${name}")"
  [[ $# -ge 1 ]] || die "Commande console manquante. Exemple : ./scripts/vpsctl.sh cmd romestead \"save\""
  local command_str="$*"

  case "${name}" in
    romestead)
      is_stack_running "${dir}" || die "Le stack 'romestead' n'est pas en cours d'exécution."
      (cd "${dir}" && docker compose exec -T romestead bash -c 'printf "%s\n" "$1" > /tmp/romestead-stdin' _ "${command_str}")
      info "Commande envoyée à romestead : ${command_str}"
      ;;
    *)
      die "La commande 'cmd' n'est pas supportée pour '${name}'."
      ;;
  esac
}

secret_targets() {
  local filter="${1:-}"
  if [[ -n "${filter}" ]]; then
    if [[ "${filter}" == "restic" ]]; then
      echo "restic:${REPO_ROOT}/ops/restic/restic.env"
    elif [[ -d "${STACKS_DIR}/${filter}" ]]; then
      echo "${filter}:${STACKS_DIR}/${filter}/.env"
    else
      die "Cible de secrets inconnue : '${filter}' (attendu : nom de stack ou 'restic')."
    fi
    return 0
  fi

  local dir name
  for dir in "${STACKS_DIR}"/*/; do
    [[ -d "${dir}" ]] || continue
    name="$(basename "${dir}")"
    if [[ -f "${dir}.env" || -f "${dir}.env.enc" ]]; then
      echo "${name}:${dir}.env"
    fi
  done
  if [[ -f "${REPO_ROOT}/ops/restic/restic.env" || -f "${REPO_ROOT}/ops/restic/restic.env.enc" ]]; then
    echo "restic:${REPO_ROOT}/ops/restic/restic.env"
  fi
}

cmd_secrets() {
  local action="${1:-status}"
  local target="${2:-}"
  local key_file="${SOPS_AGE_KEY_FILE:-${HOME}/.config/sops/age/keys.txt}"
  command -v sops >/dev/null 2>&1 || die "sops n'est pas installé."
  [[ -f "${REPO_ROOT}/.sops.yaml" ]] || die "Fichier .sops.yaml introuvable à la racine du dépôt."

  case "${action}" in
    encrypt)
      [[ -f "${key_file}" ]] || die "Clé privée age introuvable : ${key_file}"
      local count=0 entry label plain enc
      while IFS=: read -r label plain; do
        [[ -n "${label}" ]] || continue
        [[ -f "${plain}" ]] || { warn "Ignoré (${plain} absent)"; continue; }
        enc="${plain}.enc"
        SOPS_AGE_KEY_FILE="${key_file}" sops --config "${REPO_ROOT}/.sops.yaml" \
          --encrypt --input-type dotenv --output-type dotenv \
          --output "${enc}" "${plain}"
        info "[OK] Chiffré : ${label} -> ${enc#"${REPO_ROOT}/"}"
        count=$((count + 1))
      done < <(secret_targets "${target}")
      [[ "${count}" -gt 0 ]] || warn "Aucun fichier .env trouvé à chiffrer."
      ;;
    decrypt)
      [[ -f "${key_file}" ]] || die "Clé privée age introuvable : ${key_file}"
      local count=0 entry label plain enc
      while IFS=: read -r label plain; do
        [[ -n "${label}" ]] || continue
        enc="${plain}.enc"
        [[ -f "${enc}" ]] || { warn "Ignoré (${enc} absent)"; continue; }
        (
          umask 077
          SOPS_AGE_KEY_FILE="${key_file}" sops --config "${REPO_ROOT}/.sops.yaml" \
            --decrypt --input-type dotenv --output-type dotenv \
            --output "${plain}" "${enc}"
        )
        chmod 600 "${plain}"
        info "[OK] Déchiffré : ${label} -> ${plain#"${REPO_ROOT}/"} (mode 600)"
        count=$((count + 1))
      done < <(secret_targets "${target}")
      [[ "${count}" -gt 0 ]] || warn "Aucun fichier .env.enc trouvé à déchiffrer."
      ;;
    status)
      printf "%-18s %-10s %s\n" "CIBLE" ".ENV" ".ENV.ENC"
      printf "%-18s %-10s %s\n" "-----" "----" "--------"
      local label plain enc pstate estate
      while IFS=: read -r label plain; do
        [[ -n "${label}" ]] || continue
        enc="${plain}.enc"
        [[ -f "${plain}" ]] && pstate="present" || pstate="absent"
        if [[ -f "${enc}" ]]; then
          if grep -q 'sops_version=' "${enc}" && grep -q 'ENC\[AES256_GCM,' "${enc}"; then
            estate="chiffre (OK)"
          else
            estate="INVALIDE"
          fi
        else
          estate="absent"
        fi
        printf "%-18s %-10s %s\n" "${label}" "${pstate}" "${estate}"
      done < <(secret_targets "${target}")
      ;;
    *)
      die "Action secrets inconnue : '${action}' (attendu : encrypt | decrypt | status)."
      ;;
  esac
}

cmd_audit_git() {
  cd "${REPO_ROOT}"
  git rev-parse --is-inside-work-tree >/dev/null 2>&1 || die "Pas dans un dépôt Git : ${REPO_ROOT}"

  local files bad=0
  files="$(git ls-files --cached)"
  if [[ -z "${files}" ]]; then
    info "[OK] Aucun fichier suivi/indexé dans Git."
    return 0
  fi

  local pattern='(^|/)\.env$|\.env\.[^e]|(^|/)core\.env$|^ops/restic/restic\.env$|acme\.json$|/letsencrypt/|\.pem$|\.key$|\.p12$|\.pfx$|\.ksd$|\.enc$|\.jar$|\.hytale-downloader-credentials\.json$|\.tar\.gz$|\.zip$|^stacks/enshrouded/game/|^stacks/enshrouded/\.migration-backups/|^stacks/romestead/server-files/|^stacks/satisfactory/data/|^stacks/hytale/(data|tokens)/|^stacks/project-zomboid/(server-data|server-files)/|^stacks/core-keeper/(server-data|server-files)/|^stacks/dockge/data/|^stacks/beszel/beszel_|^archive/[^/]+/(config|data|transcode|logs)/|/backups/'
  while IFS= read -r f; do
    if [[ "${f}" == *.env.enc ]]; then
      if [[ -f "${f}" ]] && grep -q 'sops_version=' "${f}" && grep -q 'ENC\[AES256_GCM,' "${f}"; then
        :
      else
        warn "Fichier .env.enc non chiffré SOPS ou invalide : ${f}"
        bad=1
      fi
    elif [[ "${f}" =~ ${pattern} ]]; then
      if [[ "${f}" != *.env.example ]]; then
        warn "Fichier sensible suivi/indexé : ${f}"
        bad=1
      fi
    fi
    if [[ -f "${f}" && "${f}" != "scripts/vpsctl.sh" ]]; then
      if grep -qE 'AGE-SECRET-KEY-' "${f}"; then
        warn "Clé privée age détectée dans : ${f}"
        bad=1
      fi
      if grep -qE 'PLEX_CLAIM[=:][[:space:]]*["'\'']?claim-' "${f}"; then
        warn "Token PLEX_CLAIM potentiel détecté dans : ${f}"
        bad=1
      fi
      if [[ "${f}" == *.yml || "${f}" == *.yaml ]]; then
        if grep -qE '^[[:space:]]*(ADMIN_PASSWORD|SERVER_PASSWORD|SERVERADMINPASSWORD):[[:space:]]*["'\'']?[^$[:space:]"'\'']' "${f}"; then
          warn "Mot de passe en dur potentiel détecté dans : ${f}"
          bad=1
        fi
      fi
    fi
  done <<< "${files}"

  if [[ "${bad}" -ne 0 ]]; then
    die "Audit Git ÉCHOUÉ : retirez les fichiers sensibles de l'index avant tout commit !"
  fi
  info "[OK] Audit Git réussi : aucun secret, certificat ou sauvegarde n'est suivi/indexé."
}

main() {
  local subcmd="${1:-help}"
  shift || true
  case "${subcmd}" in
    status) cmd_status "$@" ;;
    list) cmd_list "$@" ;;
    check) cmd_check "$@" ;;
    start) cmd_start "$@" ;;
    stop) cmd_stop "$@" ;;
    restart) cmd_restart "$@" ;;
    logs) cmd_logs "$@" ;;
    update) cmd_update "$@" ;;
    backup) cmd_backup "$@" ;;
    cmd) cmd_cmd "$@" ;;
    secrets) cmd_secrets "$@" ;;
    audit-git) cmd_audit_git "$@" ;;
    help|-h|--help) cmd_help ;;
    *) die "Commande inconnue : '${subcmd}'. Utilisez './scripts/vpsctl.sh help'." ;;
  esac
}

main "$@"
