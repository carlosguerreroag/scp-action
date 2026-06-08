#!/usr/bin/env bash

set -euo pipefail

export GITHUB="true"

GITHUB_ACTION_PATH="${GITHUB_ACTION_PATH%/}"
DRONE_SCP_RELEASE_URL="${DRONE_SCP_RELEASE_URL:-https://github.com/appleboy/drone-scp/releases/download}"
DRONE_SCP_FALLBACK_RELEASE_URL="${DRONE_SCP_FALLBACK_RELEASE_URL:-}"
DRONE_SCP_VERSION="${DRONE_SCP_VERSION:-1.8.0}"

function log_error() {
  echo "$1" >&2
  exit "$2"
}

function detect_client_info() {
  CLIENT_PLATFORM="${SCP_CLIENT_OS:-$(uname -s | tr '[:upper:]' '[:lower:]')}"
  CLIENT_ARCH="${SCP_CLIENT_ARCH:-$(uname -m)}"

  case "${CLIENT_PLATFORM}" in
    darwin|linux|windows) ;;
    *) log_error "Unknown or unsupported platform: ${CLIENT_PLATFORM}. Supported platforms are Linux, Darwin, and Windows." 2 ;;
  esac

  case "${CLIENT_ARCH}" in
    x86_64*|i?86_64*|amd64*) CLIENT_ARCH="amd64" ;;
    aarch64*|arm64*) CLIENT_ARCH="arm64" ;;
    *) log_error "Unknown or unsupported architecture: ${CLIENT_ARCH}. Supported architectures are x86_64, i686, and arm64." 3 ;;
  esac
}

function download_binary() {
  local url="$1"
  local target="$2"
  local insecure_opt="$3"

  echo "Downloading from: ${url}"
  # Descarga robusta para errores transitorios (504, timeouts, etc.)
  curl -fL \
    --retry 12 \
    --retry-delay 3 \
    --retry-max-time 240 \
    --retry-all-errors \
    --connect-timeout 15 \
    --max-time 300 \
    --keepalive-time 2 \
    ${insecure_opt} \
    "${url}" \
    -o "${target}.tmp"

  mv "${target}.tmp" "${target}"
  chmod +x "${target}"
}

detect_client_info

DOWNLOAD_URL_PREFIX="${DRONE_SCP_RELEASE_URL}/v${DRONE_SCP_VERSION}"
FALLBACK_URL_PREFIX=""
if [[ -n "${DRONE_SCP_FALLBACK_RELEASE_URL}" ]]; then
  FALLBACK_URL_PREFIX="${DRONE_SCP_FALLBACK_RELEASE_URL}/v${DRONE_SCP_VERSION}"
fi

CLIENT_BINARY="drone-scp-${DRONE_SCP_VERSION}-${CLIENT_PLATFORM}-${CLIENT_ARCH}"
TARGET="${GITHUB_ACTION_PATH}/${CLIENT_BINARY}"

echo "Resolved binary: ${CLIENT_BINARY}"
echo "Primary source: ${DOWNLOAD_URL_PREFIX}/${CLIENT_BINARY}"

INSECURE_OPTION=""
if [[ "${INPUT_CURL_INSECURE:-false}" == 'true' ]]; then
  INSECURE_OPTION="--insecure"
fi

if [[ ! -x "${TARGET}" ]]; then
  if ! download_binary "${DOWNLOAD_URL_PREFIX}/${CLIENT_BINARY}" "${TARGET}" "${INSECURE_OPTION}"; then
    if [[ -n "${FALLBACK_URL_PREFIX}" ]]; then
      echo "Primary download failed. Trying fallback..."
      download_binary "${FALLBACK_URL_PREFIX}/${CLIENT_BINARY}" "${TARGET}" "${INSECURE_OPTION}"
    else
      log_error "Failed to download ${CLIENT_BINARY} from primary URL and no fallback configured." 22
    fi
  fi
else
  echo "Binary ${CLIENT_BINARY} already exists and is executable, skipping download."
fi

echo "======= CLI Version Information ======="
"${TARGET}" --version
echo "======================================="

if [[ "${INPUT_CAPTURE_STDOUT:-false}" == 'true' ]]; then
  {
    echo 'stdout<<EOF'
    "${TARGET}" "$@" | tee -a "${GITHUB_OUTPUT}"
    echo 'EOF'
  } >> "${GITHUB_OUTPUT}"
else
  "${TARGET}" "$@"
fi