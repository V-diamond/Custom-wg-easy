#!/usr/bin/env bash
set -euo pipefail

if [[ "${EUID}" -ne 0 ]]; then
  echo "Run as root: sudo bash $0"
  exit 1
fi

if [[ $# -lt 1 ]]; then
  echo "Usage: sudo bash $0 <your_repo_git_url>"
  echo "Example: sudo bash $0 https://github.com/yourname/wg-easy-awg-panel.git"
  exit 1
fi

REPO_URL="$1"
REPO_DIR="/opt/wg-easy-awg-src"

if ! command -v apt-get >/dev/null 2>&1; then
  echo "This script currently supports Debian/Ubuntu (apt-based systems)."
  exit 1
fi

export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y git curl ca-certificates

if [[ -d "${REPO_DIR}/.git" ]]; then
  git -C "${REPO_DIR}" pull --ff-only
else
  rm -rf "${REPO_DIR}"
  git clone "${REPO_URL}" "${REPO_DIR}"
fi

cd "${REPO_DIR}"

if [[ ! -f scripts/install-amneziawg-kernel.sh ]]; then
  echo "scripts/install-amneziawg-kernel.sh not found."
  exit 1
fi

if [[ ! -f scripts/install-wg-easy-awg.sh ]]; then
  echo "scripts/install-wg-easy-awg.sh not found."
  exit 1
fi

bash scripts/install-amneziawg-kernel.sh
bash scripts/install-wg-easy-awg.sh
