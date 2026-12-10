#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "${SCRIPT_DIR}/lib/common.sh"

usage() {
  cat <<'EOF'
Usage: ./install-parent.sh [OPTIONS]

Parent integration installer for Dionysus (Jellyfin).

Options:
  --media-dir PATH     Path to media mount directory (default: ./media)
  --port PORT          Host port to expose Jellyfin on (default: 8096)
  --bind-ip IP         Host IP to bind Jellyfin port to (default: 127.0.0.1)
  --tz TIMEZONE        Container timezone (default: system timezone or UTC)
  --puid UID           User ID for container process (default: current uid)
  --pgid GID           Group ID for container process (default: current gid)
  --out-manifest PATH  Output manifest path (default: ./.manifest)
  --non-interactive    Do not prompt; accept defaults for omitted options
  -h, --help           Show this help message
EOF
}

NON_INTERACTIVE=0
MEDIA_DIR=""
PORT=""
BIND_IP="127.0.0.1"
TZ_VAL="$(detect_timezone)"
PUID="$(id -u)"
PGID="$(id -g)"
OUT_MANIFEST="${SCRIPT_DIR}/.manifest"

if [[ ! -f "${SCRIPT_DIR}/advanced.conf" && -f "${SCRIPT_DIR}/advanced.conf.example" ]]; then
  cp "${SCRIPT_DIR}/advanced.conf.example" "${SCRIPT_DIR}/advanced.conf"
fi
if [[ -f "${SCRIPT_DIR}/advanced.conf" ]]; then
  # shellcheck disable=SC1091
  source "${SCRIPT_DIR}/advanced.conf"
fi

while [[ $# -gt 0 ]]; do
  case "$1" in
    --non-interactive)
      NON_INTERACTIVE=1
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
    --out-manifest)
      [[ $# -ge 2 ]] || die "--out-manifest requires an argument"
      OUT_MANIFEST="$2"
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

# Resolve relative --out-manifest against caller's working directory before cd
if [[ "${OUT_MANIFEST}" != /* ]]; then
  OUT_MANIFEST="$(pwd)/${OUT_MANIFEST}"
fi

if [[ "${NON_INTERACTIVE}" -eq 0 ]]; then
  if [[ -z "${MEDIA_DIR}" ]]; then
    MEDIA_DIR="$(prompt_with_default "Media mount disk path" "./media")"
  fi
fi

MEDIA_DIR="${MEDIA_DIR:-./media}"
PORT="${PORT:-8096}"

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

write_manifest() {
  local manifest_path="$1"
  local quoted_media
  quoted_media="$(format_double_quoted "${MEDIA_DIR}")"

  local tmp_manifest
  tmp_manifest="$(mktemp)"
  cat > "${tmp_manifest}" <<EOF
CHILD_ID=dionysus
CHILD_NAME=Jellyfin
CHILD_GROUP="Media Streaming"
CONTAINER_NAME=jellyfin
ICON=jellyfin.png
INTERNAL_URL=http://jellyfin:8096
SETTINGS_PATH=/web/#/dashboard
SUBDOMAIN=jellyfin
HOST_PORT=${PORT}
WIDGET_TYPE=jellyfin
MOUNT_PATHS=${quoted_media}
COMPOSE_FILES="docker-compose.yml:compose.parent.yml"
EOF

  mkdir -p -- "$(dirname -- "${manifest_path}")"
  mv -f -- "${tmp_manifest}" "${manifest_path}"
}

write_manifest "${OUT_MANIFEST}"

echo "Wrote ${SCRIPT_DIR}/.env and ${OUT_MANIFEST}"
echo "Note: In Jellyfin -> Add Media Library, select folder '/media' (mapped from '${MEDIA_DIR}')."
