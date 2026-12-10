#!/usr/bin/env bash
set -euo pipefail

die() {
  echo "Error: $*" >&2
  exit 1
}

normalize_path() {
  local p="$1"
  if [[ -z "${p}" ]]; then
    die "Path cannot be empty"
  fi
  if [[ "${p}" == "~" ]]; then
    p="${HOME}"
  elif [[ "${p}" == "~/"* ]]; then
    p="${HOME}/${p#~/}"
  fi
  # Strip trailing slashes while preserving root "/"
  while [[ "${#p}" -gt 1 && "${p}" == */ ]]; do
    p="${p%/}"
  done
  printf '%s' "${p}"
}

detect_timezone() {
  local tz=""
  if command -v timedatectl >/dev/null 2>&1; then
    tz="$(timedatectl show --property=Timezone --value 2>/dev/null || true)"
  fi
  if [[ -z "${tz}" && -r /etc/timezone ]]; then
    tz="$(tr -d '[:space:]' < /etc/timezone 2>/dev/null || true)"
  fi
  if [[ -z "${tz}" && -L /etc/localtime ]]; then
    local target
    target="$(readlink -f /etc/localtime 2>/dev/null || true)"
    if [[ "${target}" == */zoneinfo/* ]]; then
      tz="${target#*/zoneinfo/}"
    fi
  fi
  printf '%s' "${tz:-UTC}"
}

validate_port() {
  local port="$1"
  if [[ ! "${port}" =~ ^[0-9]+$ ]] || (( port < 1 || port > 65535 )); then
    die "Invalid port '${port}'. Must be an integer between 1 and 65535."
  fi
}

validate_uint() {
  local val="$1"
  local label="$2"
  if [[ ! "${val}" =~ ^[0-9]+$ ]]; then
    die "Invalid ${label} '${val}'. Must be a non-negative integer."
  fi
}

format_double_quoted() {
  local val="$1"
  val="${val//\\/\\\\}"
  val="${val//\"/\\\"}"
  val="${val//$/\\$}"
  val="${val//\`/\\\`}"
  printf '"%s"' "${val}"
}

upsert_env_kv() {
  local env_file="$1"
  local key="$2"
  local val="$3"
  local mode="${4:-raw}"

  local formatted
  if [[ "${mode}" == "quoted" ]]; then
    formatted="$(format_double_quoted "${val}")"
  else
    formatted="${val}"
  fi

  local line_to_write="${key}=${formatted}"
  local tmp_file
  tmp_file="$(mktemp)"

  local found=0
  if [[ -f "${env_file}" ]]; then
    while IFS= read -r existing_line || [[ -n "${existing_line}" ]]; do
      if [[ "${existing_line}" == "${key}="* ]]; then
        if [[ "${found}" -eq 0 ]]; then
          printf '%s\n' "${line_to_write}" >> "${tmp_file}"
          found=1
        fi
      else
        printf '%s\n' "${existing_line}" >> "${tmp_file}"
      fi
    done < "${env_file}"
  fi

  if [[ "${found}" -eq 0 ]]; then
    printf '%s\n' "${line_to_write}" >> "${tmp_file}"
  fi

  mkdir -p -- "$(dirname -- "${env_file}")"
  mv -f -- "${tmp_file}" "${env_file}"
}

ensure_dir_exists() {
  local dir_path="$1"
  local non_interactive="$2"

  if [[ ! -d "${dir_path}" ]]; then
    if [[ "${non_interactive}" -eq 1 ]]; then
      mkdir -p -- "${dir_path}"
    else
      local reply=""
      read -r -p "Directory '${dir_path}' does not exist. Create it? [Y/n]: " reply
      case "${reply}" in
        ""|[Yy]|[Yy][Ee][Ss])
          mkdir -p -- "${dir_path}"
          ;;
        *)
          die "Required directory '${dir_path}' was not created."
          ;;
      esac
    fi
  fi

  [[ -r "${dir_path}" ]] || die "Mount path '${dir_path}' is not readable."

  if [[ "${non_interactive}" -eq 0 ]] && command -v findmnt >/dev/null 2>&1; then
    local fs_target
    fs_target="$(findmnt -T "${dir_path}" -no TARGET 2>/dev/null || true)"
    if [[ ( "${dir_path}" == /mnt/* || "${dir_path}" == /media/* ) && "${fs_target}" == "/" ]]; then
      local cont=""
      read -r -p "Warning: '${dir_path}' is on '/' (external drive may not be mounted). Continue anyway? [Y/n]: " cont
      case "${cont}" in
        ""|[Yy]|[Yy][Ee][Ss]) ;;
        *) die "Aborted: mount '${dir_path}' first and re-run." ;;
      esac
    fi
  fi

  if command -v df >/dev/null 2>&1; then
    local disk_info
    disk_info="$(df -hP "${dir_path}" 2>/dev/null | awk 'NR==2 {print $2 " total, " $4 " free on " $6}' || true)"
    if [[ -n "${disk_info}" ]]; then
      echo "Mount reachable: ${dir_path} (${disk_info})"
    fi
  fi
}

prompt_with_default() {
  local prompt_label="$1"
  local default_val="$2"
  local input_val=""
  read -r -p "${prompt_label} [default: ${default_val}]: " input_val
  if [[ -z "${input_val}" ]]; then
    printf '%s' "${default_val}"
  else
    printf '%s' "${input_val}"
  fi
}

DOCKER_COMPOSE_CMD=(docker compose)

ensure_docker_running() {
  if ! command -v docker >/dev/null 2>&1; then
    echo "Docker not found. Attempting to install Docker & Docker Compose..."
    if command -v apt-get >/dev/null 2>&1; then
      sudo apt-get update && sudo apt-get install -y docker.io docker-compose-v2 || sudo apt-get install -y docker.io docker-compose-plugin
    elif command -v pacman >/dev/null 2>&1; then
      sudo pacman -Sy --noconfirm docker docker-compose
    elif command -v dnf >/dev/null 2>&1; then
      sudo dnf install -y docker docker-compose-plugin
    elif command -v zypper >/dev/null 2>&1; then
      sudo zypper install -y docker docker-compose
    else
      die "Unsupported package manager. Please install Docker and Docker Compose manually."
    fi
  fi

  if ! docker info >/dev/null 2>&1; then
    if [[ ! -S /var/run/docker.sock ]]; then
      echo "Docker daemon is not running. Starting docker service..."
      if command -v systemctl >/dev/null 2>&1; then
        sudo systemctl enable --now docker
      elif command -v service >/dev/null 2>&1; then
        sudo service docker start
      fi
      for _ in 1 2 3 4 5; do
        [[ -S /var/run/docker.sock ]] && break
        sleep 1
      done
    fi
  fi

  if docker info >/dev/null 2>&1; then
    DOCKER_COMPOSE_CMD=(docker compose)
  elif sudo docker info >/dev/null 2>&1; then
    DOCKER_COMPOSE_CMD=(sudo docker compose)
    echo "Note: Using 'sudo docker compose' (run 'sudo usermod -aG docker \$USER' for rootless access)."
  else
    die "Docker daemon is not reachable at /var/run/docker.sock."
  fi
}

write_dionysus_env() {
  local env_file="$1"
  local media_dir="$2"
  local port="$3"
  local bind_ip="$4"
  local tz="$5"
  local puid="$6"
  local pgid="$7"

  upsert_env_kv "${env_file}" "MEDIA_DIR" "${media_dir}" "quoted"
  upsert_env_kv "${env_file}" "JELLYFIN_PORT" "${port}" "raw"
  upsert_env_kv "${env_file}" "JELLYFIN_BIND_IP" "${bind_ip}" "raw"
  upsert_env_kv "${env_file}" "TZ" "${tz}" "raw"
  upsert_env_kv "${env_file}" "PUID" "${puid}" "raw"
  upsert_env_kv "${env_file}" "PGID" "${pgid}" "raw"
}
