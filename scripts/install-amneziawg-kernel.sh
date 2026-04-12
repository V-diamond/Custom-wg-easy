#!/usr/bin/env bash
set -euo pipefail

if [[ "${EUID}" -ne 0 ]]; then
  echo "Run as root: sudo bash $0"
  exit 1
fi

if ! command -v apt-get >/dev/null 2>&1; then
  echo "This script currently supports Debian/Ubuntu (apt-based systems)."
  exit 1
fi

echo "== Installing AmneziaWG kernel module via DKMS =="

export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y \
  dkms \
  build-essential \
  linux-headers-"$(uname -r)" \
  curl \
  ca-certificates

WORKDIR="/usr/src/amneziawg-installer"
mkdir -p "${WORKDIR}"
cd "${WORKDIR}"

curl -fsSL \
  https://github.com/amnezia-vpn/amneziawg-linux-kernel-module/archive/refs/heads/master.tar.gz \
  -o amneziawg.tar.gz

rm -rf amneziawg-linux-kernel-module-master
tar -xzf amneziawg.tar.gz
cd amneziawg-linux-kernel-module-master

if [[ ! -f dkms.conf ]]; then
  echo "dkms.conf not found in source tree. Cannot continue."
  exit 1
fi

PKG_NAME="$(awk -F= '/^PACKAGE_NAME=/{gsub(/"/,"",$2); print $2}' dkms.conf)"
PKG_VERSION="$(awk -F= '/^PACKAGE_VERSION=/{gsub(/"/,"",$2); print $2}' dkms.conf)"

if [[ -z "${PKG_NAME}" || -z "${PKG_VERSION}" ]]; then
  echo "Could not read PACKAGE_NAME/PACKAGE_VERSION from dkms.conf."
  exit 1
fi

TARGET="/usr/src/${PKG_NAME}-${PKG_VERSION}"
rm -rf "${TARGET}"
cp -a . "${TARGET}"

dkms remove -m "${PKG_NAME}" -v "${PKG_VERSION}" --all || true
dkms add -m "${PKG_NAME}" -v "${PKG_VERSION}"
dkms build -m "${PKG_NAME}" -v "${PKG_VERSION}"
dkms install -m "${PKG_NAME}" -v "${PKG_VERSION}"

modprobe amneziawg

echo
echo "Done: amneziawg module installed and loaded."
lsmod | grep -E '^amneziawg' || true
