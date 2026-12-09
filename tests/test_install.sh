#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd -- "${SCRIPT_DIR}/.." && pwd)"

TMP_MEDIA="/tmp/dionysus test media/"
TMP_MEDIA_NORM="/tmp/dionysus test media"
TMP_MANIFEST="/tmp/dionysus.manifest"
TMP_ENV_BACKUP=""
HAD_ENV=0

cleanup() {
  rm -rf /tmp/dionysus* "${TMP_MEDIA_NORM}" || true
  if [[ "${HAD_ENV}" -eq 1 && -n "${TMP_ENV_BACKUP}" && -f "${TMP_ENV_BACKUP}" ]]; then
    mv -f "${TMP_ENV_BACKUP}" "${REPO_DIR}/.env"
  else
    rm -f "${REPO_DIR}/.env"
  fi
}
trap cleanup EXIT

if [[ -f "${REPO_DIR}/.env" ]]; then
  HAD_ENV=1
  TMP_ENV_BACKUP="$(mktemp /tmp/dionysus_env_backup.XXXXXX)"
  cp "${REPO_DIR}/.env" "${TMP_ENV_BACKUP}"
fi

fail() {
  echo "FAIL: $*" >&2
  exit 1
}

assert_contains() {
  local haystack_file="$1"
  local pattern="$2"
  local msg="$3"
  if ! grep -Fq -- "${pattern}" "${haystack_file}"; then
    echo "--- Contents of ${haystack_file} ---" >&2
    cat "${haystack_file}" >&2
    echo "-----------------------------------" >&2
    fail "${msg} (missing: ${pattern})"
  fi
}

assert_not_contains() {
  local haystack_file="$1"
  local pattern="$2"
  local msg="$3"
  if grep -Fq -- "${pattern}" "${haystack_file}"; then
    echo "--- Contents of ${haystack_file} ---" >&2
    cat "${haystack_file}" >&2
    echo "-----------------------------------" >&2
    fail "${msg} (unexpected: ${pattern})"
  fi
}

cd "${REPO_DIR}"

echo "[1/5] Checking script existence and bash -n syntax..."
[[ -f "${REPO_DIR}/install.sh" ]] || fail "install.sh does not exist"
[[ -f "${REPO_DIR}/install-parent.sh" ]] || fail "install-parent.sh does not exist"
[[ -x "${REPO_DIR}/install.sh" ]] || fail "install.sh is not executable"
[[ -x "${REPO_DIR}/install-parent.sh" ]] || fail "install-parent.sh is not executable"
bash -n "${REPO_DIR}/lib/common.sh"
bash -n "${REPO_DIR}/install.sh"
bash -n "${REPO_DIR}/install-parent.sh"

echo "[2/5] Testing standalone installer..."
rm -f "${REPO_DIR}/.env"
rm -rf "${TMP_MEDIA_NORM}"
"${REPO_DIR}/install.sh" \
  --non-interactive \
  --skip-up \
  --media-dir "${TMP_MEDIA}" \
  --port 8096 \
  --tz UTC \
  --puid 1000 \
  --pgid 1000

[[ -f "${REPO_DIR}/.env" ]] || fail "Standalone install did not create .env"
[[ -d "${TMP_MEDIA_NORM}" ]] || fail "Standalone install did not create media directory"

assert_contains "${REPO_DIR}/.env" 'MEDIA_DIR="/tmp/dionysus test media"' "MEDIA_DIR not properly quoted/normalized in .env"
assert_contains "${REPO_DIR}/.env" 'JELLYFIN_PORT=8096' "JELLYFIN_PORT missing in .env"
assert_contains "${REPO_DIR}/.env" 'TZ=UTC' "TZ missing in .env"
assert_contains "${REPO_DIR}/.env" 'PUID=1000' "PUID missing in .env"
assert_contains "${REPO_DIR}/.env" 'PGID=1000' "PGID missing in .env"

# Verify .env can be sourced cleanly in bash even with spaces
(
  set -a
  # shellcheck disable=SC1091
  source "${REPO_DIR}/.env"
  set +a
  [[ "${MEDIA_DIR}" == "/tmp/dionysus test media" ]] || fail "Sourced MEDIA_DIR mismatch: ${MEDIA_DIR}"
)

docker compose -f "${REPO_DIR}/docker-compose.yml" config -q
STANDALONE_CONFIG="$(mktemp /tmp/dionysus_standalone_cfg.XXXXXX)"
docker compose -f "${REPO_DIR}/docker-compose.yml" config > "${STANDALONE_CONFIG}"
assert_contains "${STANDALONE_CONFIG}" "dionysus_net" "Standalone compose config should reference dionysus_net"
assert_contains "${STANDALONE_CONFIG}" "source: /tmp/dionysus test media" "Standalone compose config should mount media dir cleanly"
assert_contains "${STANDALONE_CONFIG}" "target: /media" "Standalone compose config should target /media"
assert_contains "${STANDALONE_CONFIG}" "read_only: true" "Standalone compose config should mount /media read-only"

echo "[3/5] Testing parent installer..."
rm -f "${REPO_DIR}/.env" "${TMP_MANIFEST}"
rm -rf "${TMP_MEDIA_NORM}"
"${REPO_DIR}/install-parent.sh" \
  --non-interactive \
  --media-dir "${TMP_MEDIA}" \
  --port 8096 \
  --bind-ip 127.0.0.1 \
  --tz UTC \
  --puid 1000 \
  --pgid 1000 \
  --out-manifest "${TMP_MANIFEST}"

[[ -f "${REPO_DIR}/.env" ]] || fail "Parent install did not create .env"
[[ -f "${TMP_MANIFEST}" ]] || fail "Parent install did not create manifest"
[[ -d "${TMP_MEDIA_NORM}" ]] || fail "Parent install did not create media directory"

assert_contains "${REPO_DIR}/.env" 'MEDIA_DIR="/tmp/dionysus test media"' "Parent .env MEDIA_DIR mismatch"
assert_contains "${REPO_DIR}/.env" 'JELLYFIN_PORT=8096' "Parent .env JELLYFIN_PORT mismatch"
assert_contains "${REPO_DIR}/.env" 'JELLYFIN_BIND_IP=127.0.0.1' "Parent .env JELLYFIN_BIND_IP mismatch"
assert_contains "${REPO_DIR}/.env" 'TZ=UTC' "Parent .env TZ mismatch"
assert_contains "${REPO_DIR}/.env" 'PUID=1000' "Parent .env PUID mismatch"
assert_contains "${REPO_DIR}/.env" 'PGID=1000' "Parent .env PGID mismatch"

assert_contains "${TMP_MANIFEST}" 'CHILD_ID=dionysus' "Manifest missing CHILD_ID"
assert_contains "${TMP_MANIFEST}" 'CHILD_NAME=Jellyfin' "Manifest missing CHILD_NAME"
assert_contains "${TMP_MANIFEST}" 'CHILD_GROUP="Media Streaming"' "Manifest missing CHILD_GROUP"
assert_contains "${TMP_MANIFEST}" 'CONTAINER_NAME=jellyfin' "Manifest missing CONTAINER_NAME"
assert_contains "${TMP_MANIFEST}" 'ICON=jellyfin.png' "Manifest missing ICON"
assert_contains "${TMP_MANIFEST}" 'INTERNAL_URL=http://jellyfin:8096' "Manifest missing INTERNAL_URL"
assert_contains "${TMP_MANIFEST}" 'SETTINGS_PATH=/web/#/dashboard' "Manifest missing SETTINGS_PATH"
assert_contains "${TMP_MANIFEST}" 'SUBDOMAIN=jellyfin' "Manifest missing SUBDOMAIN"
assert_contains "${TMP_MANIFEST}" 'HOST_PORT=8096' "Manifest missing HOST_PORT"
assert_contains "${TMP_MANIFEST}" 'WIDGET_TYPE=jellyfin' "Manifest missing WIDGET_TYPE"
assert_contains "${TMP_MANIFEST}" 'MOUNT_PATHS="/tmp/dionysus test media"' "Manifest missing MOUNT_PATHS"
assert_contains "${TMP_MANIFEST}" 'COMPOSE_FILES="docker-compose.yml:compose.parent.yml"' "Manifest missing COMPOSE_FILES"

docker compose -f "${REPO_DIR}/docker-compose.yml" -f "${REPO_DIR}/compose.parent.yml" config -q
PARENT_CONFIG="$(mktemp /tmp/dionysus_parent_cfg.XXXXXX)"
docker compose -f "${REPO_DIR}/docker-compose.yml" -f "${REPO_DIR}/compose.parent.yml" config > "${PARENT_CONFIG}"
assert_contains "${PARENT_CONFIG}" "homelab_net" "Parent compose config must reference homelab_net"
assert_not_contains "${PARENT_CONFIG}" "dionysus_net" "Parent compose config must override dionysus_net"
assert_contains "${PARENT_CONFIG}" "external: true" "Parent compose config must mark homelab_net external"
assert_contains "${PARENT_CONFIG}" "127.0.0.1" "Parent compose config must bind to 127.0.0.1"

echo "[4/5] Testing idempotency of parent installer..."
ENV_FIRST="$(cat "${REPO_DIR}/.env")"
MANIFEST_FIRST="$(cat "${TMP_MANIFEST}")"

"${REPO_DIR}/install-parent.sh" \
  --non-interactive \
  --media-dir "${TMP_MEDIA}" \
  --port 8096 \
  --bind-ip 127.0.0.1 \
  --tz UTC \
  --puid 1000 \
  --pgid 1000 \
  --out-manifest "${TMP_MANIFEST}"

ENV_SECOND="$(cat "${REPO_DIR}/.env")"
MANIFEST_SECOND="$(cat "${TMP_MANIFEST}")"

[[ "${ENV_FIRST}" == "${ENV_SECOND}" ]] || fail ".env changed on second parent install run"
[[ "${MANIFEST_FIRST}" == "${MANIFEST_SECOND}" ]] || fail ".manifest changed on second parent install run"

DUP_KEYS="$(cut -d= -f1 "${REPO_DIR}/.env" | grep -v '^[[:space:]]*$' | grep -v '^#' | sort | uniq -d || true)"
[[ -z "${DUP_KEYS}" ]] || fail "Duplicate keys in .env: ${DUP_KEYS}"

DUP_MANIFEST_KEYS="$(cut -d= -f1 "${TMP_MANIFEST}" | grep -v '^[[:space:]]*$' | grep -v '^#' | sort | uniq -d || true)"
[[ -z "${DUP_MANIFEST_KEYS}" ]] || fail "Duplicate keys in .manifest: ${DUP_MANIFEST_KEYS}"

echo "[5/5] All installer tests passed!"
