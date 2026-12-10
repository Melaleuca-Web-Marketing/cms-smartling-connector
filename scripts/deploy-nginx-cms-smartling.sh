#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
REPO_DIR=$(cd -- "${SCRIPT_DIR}/.." && pwd)

DOCS_SRC_DIR="${REPO_DIR}/docs"
DOCS_DST_DIR="/usr/share/nginx/cms-smartling-docs"
DOWNLOADS_SRC_DIR="${DOCS_SRC_DIR}/downloads"
RELEASE_INFO_SRC="${DOCS_SRC_DIR}/release-info.json"

if [[ ${EUID} -ne 0 ]]; then
  exec sudo -- "$0" "$@"
fi

require_file() {
  local file_path=$1
  if [[ ! -f "${file_path}" ]]; then
    printf 'Missing required file: %s\n' "${file_path}" >&2
    exit 1
  fi
}

run_as_brand() {
  su --login --shell /bin/bash --command 'cd -- "$1" || exit; shift; exec "$@"' \
    -- brand bash "${REPO_DIR}" "$@"
}

build_extensions() {
  printf 'Building extension bundles...\n'
  run_as_brand npm run build:extension
}

build_web() {
  printf 'Building Next.js app...\n'
  run_as_brand npm run web:build
}

deploy_docs() {
  printf 'Deploying docs to %s...\n' "${DOCS_DST_DIR}"
  install -d -m 0755 \
    "${DOCS_DST_DIR}" \
    "${DOCS_DST_DIR}/assets" \
    "${DOCS_DST_DIR}/downloads" \
    "${DOCS_DST_DIR}/templates"

  install -m 0644 "${DOCS_SRC_DIR}/index.html" "${DOCS_DST_DIR}/index.html"
  install -m 0644 "${DOCS_SRC_DIR}/styles.css" "${DOCS_DST_DIR}/styles.css"
  install -m 0644 "${RELEASE_INFO_SRC}" "${DOCS_DST_DIR}/release-info.json"
  install -m 0644 "${DOCS_SRC_DIR}/assets/smartling_logo.png" "${DOCS_DST_DIR}/assets/smartling_logo.png"
  install -m 0644 "${DOCS_SRC_DIR}/templates/custom-job-template.xlsx" "${DOCS_DST_DIR}/templates/custom-job-template.xlsx"
  find "${DOCS_DST_DIR}/downloads" -maxdepth 1 -type f -name 'cms-smartling-connector-*.zip' -delete
  find "${DOWNLOADS_SRC_DIR}" -maxdepth 1 -type f -name 'cms-smartling-connector-*.zip' -exec install -m 0644 {} "${DOCS_DST_DIR}/downloads/" \;
}

restart_services() {
  printf 'Reloading CMS Smartling PM2 services...\n'
  run_as_brand pm2 startOrReload ecosystem.config.cjs --only cms-smartling-connector --update-env
  run_as_brand pm2 startOrReload ecosystem.config.cjs --only cms-smartling-web --update-env
}

require_file "${DOCS_SRC_DIR}/index.html"
require_file "${DOCS_SRC_DIR}/styles.css"
require_file "${DOCS_SRC_DIR}/assets/smartling_logo.png"
require_file "${REPO_DIR}/ecosystem.config.cjs"
run_as_brand bash -c '
  for required in zip npm pm2; do
    if ! command -v "$required" >/dev/null 2>&1; then
      printf "Missing required command for brand: %s\n" "$required" >&2
      exit 1
    fi
  done
'

build_extensions
build_web
deploy_docs
restart_services

printf 'CMS Smartling assets deployed and services reloaded. Shared NGINX configuration was not changed.\n'
