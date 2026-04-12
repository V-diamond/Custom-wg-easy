#!/usr/bin/env bash
set -euo pipefail

APP_DIR="${1:-/opt/wg-easy-awg}"

echo "== AWG Connectivity Diagnostics =="
echo "Working dir: ${APP_DIR}"
echo

if [[ ! -d "${APP_DIR}" ]]; then
  echo "Directory not found: ${APP_DIR}"
  exit 1
fi

cd "${APP_DIR}"

if ! command -v docker >/dev/null 2>&1; then
  echo "Docker not found."
  exit 1
fi

WG_PORT="$(grep -E '^WG_PORT=' .env 2>/dev/null | head -n1 | cut -d= -f2- || true)"

echo "1) amneziawg kernel module"
if lsmod | grep -q '^amneziawg'; then
  echo "   OK: loaded"
else
  echo "   FAIL: not loaded"
  echo "   Try: sudo modprobe amneziawg"
fi
echo

echo "2) IP forwarding"
cat /proc/sys/net/ipv4/ip_forward | sed 's/^/   ipv4_forward=/' || true
cat /proc/sys/net/ipv6/conf/all/forwarding | sed 's/^/   ipv6_forward=/' || true
echo

echo "3) wg-easy container status"
docker ps --format 'table {{.Names}}\t{{.Status}}\t{{.Ports}}' | grep -E 'NAME|wg-easy|x-ui|vpn-panels-caddy' || true
echo

echo "4) UDP listener"
if [[ -n "${WG_PORT}" ]]; then
  ss -lun | grep ":${WG_PORT}" || echo "   FAIL: UDP ${WG_PORT} not listening"
else
  echo "   WARN: WG_PORT not found in .env"
fi
echo

echo "5) wg-easy runtime info"
docker logs --tail=80 wg-easy 2>&1 | sed 's/^/   /'
echo

echo "6) Caddy runtime info"
docker logs --tail=40 vpn-panels-caddy 2>&1 | sed 's/^/   /'
echo

echo "7) Open ports snapshot"
ss -tulpen | grep -E '(:80|:443|:2053|:51820|:51821)' || true
echo

echo "8) Common root causes"
echo "   - Wrong WG_HOST in client config (private IP/domain instead of public)."
echo "   - UDP ${WG_PORT:-51820} blocked by provider firewall/security group."
echo "   - amneziawg module not loaded, but OVERRIDE_AUTO_AWG=awg forced."
echo "   - DNS record points to old or wrong server IP."
