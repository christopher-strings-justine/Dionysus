#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "${SCRIPT_DIR}/lib/common.sh"

usage() {
  cat <<'EOF'
Usage: ./install.sh [OPTIONS]

Standalone installer for Dionysus (Jellyfin).

Options:
  --media-dir PATH     Path to media mount directory (default: ./media)
  --port PORT          Host port to expose Jellyfin on (default: 8096)
  --bind-ip IP         Host IP to bind Jellyfin port to (default: 0.0.0.0)
  --tz TIMEZONE        Container timezone (default: system timezone or UTC)
  --puid UID           User ID for container process (default: current uid)
  --pgid GID           Group ID for container process (default: current gid)
  --non-interactive    Do not prompt; accept defaults for omitted options
  --skip-up            Write .env and prepare directories without starting containers
  -h, --help           Show this help message
EOF
}

NON_INTERACTIVE=0
SKIP_UP=0
MEDIA_DIR=""
PORT=""
BIND_IP="0.0.0.0"
TZ_VAL=""
PUID=""
PGID=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --non-interactive)
      NON_INTERACTIVE=1
      shift
      ;;
    --skip-up)
      SKIP_UP=1
      shift
      ;;
    --media-dir)
      [[ $# -ge 2 ]] || die "--media-dir requires an argument"
      MEDIA_DIR="$2"
      shift 2
      ;;
    --port)
      [[ $# -ge 2 ]] || die "--port requires an argument"
      PORT="$2"
      shift 2
      ;;
    --bind-ip)
      [[ $# -ge 2 ]] || die "--bind-ip requires an argument"
      BIND_IP="$2"
      shift 2
      ;;
    --tz)
      [[ $# -ge 2 ]] || die "--tz requires an argument"
      TZ_VAL="$2"
      shift 2
      ;;
    --puid)
      [[ $# -ge 2 ]] || die "--puid requires an argument"
      PUID="$2"
      shift 2
      ;;
    --pgid)
      [[ $# -ge 2 ]] || die "--pgid requires an argument"
      PGID="$2"
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      die "Unknown option: $1"
      ;;
  esac
done

DEFAULT_TZ="$(detect_timezone)"
DEFAULT_PUID="$(id -u)"
DEFAULT_PGID="$(id -g)"

if [[ "${NON_INTERACTIVE}" -eq 0 ]]; then
  if [[ -z "${MEDIA_DIR}" ]]; then
    MEDIA_DIR="$(prompt_with_default "Media mount disk path" "./media")"
  fi
  if [[ -z "${PORT}" ]]; then
    PORT="$(prompt_with_default "Jellyfin host port" "8096")"
  fi
  if [[ -z "${TZ_VAL}" ]]; then
    TZ_VAL="$(prompt_with_default "Timezone (TZ)" "${DEFAULT_TZ}")"
  fi
  if [[ -z "${PUID}" ]]; then
    PUID="$(prompt_with_default "PUID" "${DEFAULT_PUID}")"
  fi
  if [[ -z "${PGID}" ]]; then
    PGID="$(prompt_with_default "PGID" "${DEFAULT_PGID}")"
  fi
else
  MEDIA_DIR="${MEDIA_DIR:-./media}"
  PORT="${PORT:-8096}"
  TZ_VAL="${TZ_VAL:-${DEFAULT_TZ}}"
  PUID="${PUID:-${DEFAULT_PUID}}"
  PGID="${PGID:-${DEFAULT_PGID}}"
fi

MEDIA_DIR="$(normalize_path "${MEDIA_DIR}")"
validate_port "${PORT}"
validate_uint "${PUID}" "PUID"
validate_uint "${PGID}" "PGID"

cd -- "${SCRIPT_DIR}"

ensure_dir_exists "${MEDIA_DIR}" "${NON_INTERACTIVE}"
mkdir -p -- "${SCRIPT_DIR}/config" "${SCRIPT_DIR}/cache"

write_dionysus_env \
  "${SCRIPT_DIR}/.env" \
  "${MEDIA_DIR}" \
  "${PORT}" \
  "${BIND_IP}" \
  "${TZ_VAL}" \
  "${PUID}" \
  "${PGID}"

echo "Wrote ${SCRIPT_DIR}/.env"

if [[ "${SKIP_UP}" -eq 0 ]]; then
  docker compose -f "${SCRIPT_DIR}/docker-compose.yml" up -d
fi
