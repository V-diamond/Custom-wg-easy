#!/usr/bin/env bash
set -euo pipefail

APP_DIR="/opt/wg-easy-awg"

configure_sysctl() {
  cat > /etc/sysctl.d/99-vpn-panels.conf <<'EOF'
net.ipv4.ip_forward=1
net.ipv4.conf.all.src_valid_mark=1
net.ipv6.conf.all.disable_ipv6=0
net.ipv6.conf.all.forwarding=1
net.ipv6.conf.default.forwarding=1
EOF
  sysctl --system >/dev/null || true
}

detect_ssh_port() {
  local port=""

  if [[ -n "${SSH_CONNECTION:-}" ]]; then
    port="$(echo "${SSH_CONNECTION}" | awk '{print $4}')"
  fi

  if [[ -z "${port}" ]]; then
    port="$(awk '/^[[:space:]]*Port[[:space:]]+[0-9]+/ && $1 !~ /^#/ {print $2; exit}' /etc/ssh/sshd_config 2>/dev/null || true)"
  fi

  echo "${port:-22}"
}

configure_firewall() {
  local wg_port="$1"
  local ssh_port
  ssh_port="$(detect_ssh_port)"

  apt-get install -y ufw >/dev/null 2>&1 || true

  if ! command -v ufw >/dev/null 2>&1; then
    echo "WARNING: UFW not found, firewall auto-configuration skipped."
    return 0
  fi

  ufw allow "${ssh_port}/tcp" >/dev/null 2>&1 || true
  ufw allow 80/tcp >/dev/null 2>&1 || true
  ufw allow 443/tcp >/dev/null 2>&1 || true
  ufw allow "${wg_port}/udp" >/dev/null 2>&1 || true
  ufw --force enable >/dev/null 2>&1 || true
  ufw reload >/dev/null 2>&1 || true
  echo "Firewall configured: SSH ${ssh_port}/tcp, 80/tcp, 443/tcp, ${wg_port}/udp."
}

if [[ "${EUID}" -ne 0 ]]; then
  echo "Run as root: sudo bash $0"
  exit 1
fi

if ! command -v apt-get >/dev/null 2>&1; then
  echo "This script currently supports Debian/Ubuntu (apt-based systems)."
  exit 1
fi

echo "== Unified VPN Panel Installer =="
echo "Installs: wg-easy (AmneziaWG) + 3x-ui + HTTPS landing page."
echo

read -r -p "Main domain for landing page (example: gt-site.ru): " MENU_DOMAIN
if [[ -z "${MENU_DOMAIN}" ]]; then
  echo "Main domain is required."
  exit 1
fi

read -r -p "wg-easy domain (default: wg.${MENU_DOMAIN}): " WG_DOMAIN
WG_DOMAIN="${WG_DOMAIN:-wg.${MENU_DOMAIN}}"

read -r -p "3x-ui domain (default: xui.${MENU_DOMAIN}): " XUI_DOMAIN
XUI_DOMAIN="${XUI_DOMAIN:-xui.${MENU_DOMAIN}}"

read -r -p "WireGuard host for clients (default: ${WG_DOMAIN}): " WG_HOST
WG_HOST="${WG_HOST:-$WG_DOMAIN}"

read -r -p "WireGuard UDP port (default: 51820): " WG_PORT
WG_PORT="${WG_PORT:-51820}"

read -r -p "wg-easy admin login (default: admin): " INIT_USERNAME
INIT_USERNAME="${INIT_USERNAME:-admin}"
if [[ ! "${INIT_USERNAME}" =~ ^[A-Za-z0-9_.-]+$ ]]; then
  echo "Invalid wg-easy admin login format."
  exit 1
fi

read -r -s -p "wg-easy admin password (min 10 chars, no spaces/#): " INIT_PASSWORD
echo
if [[ "${#INIT_PASSWORD}" -lt 10 || "${INIT_PASSWORD}" =~ [[:space:]#] ]]; then
  echo "Password must be at least 10 chars and contain no spaces or #."
  exit 1
fi

read -r -p "Client DNS list (default: 1.1.1.1,8.8.8.8): " INIT_DNS
INIT_DNS="${INIT_DNS:-1.1.1.1,8.8.8.8}"

read -r -p "3x-ui admin login (default: admin): " XUI_USERNAME
XUI_USERNAME="${XUI_USERNAME:-admin}"

read -r -s -p "3x-ui admin password (default if empty: admin): " XUI_PASSWORD
echo
XUI_PASSWORD="${XUI_PASSWORD:-admin}"

export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y ca-certificates curl gnupg lsb-release

configure_sysctl
configure_firewall "${WG_PORT}"

if ! command -v docker >/dev/null 2>&1; then
  echo "Installing Docker..."
  curl -fsSL https://get.docker.com | sh
  systemctl enable docker
  systemctl start docker
fi

if [[ -f "$(dirname "$0")/install-amneziawg-kernel.sh" ]]; then
  echo "Installing/checking amneziawg kernel module..."
  bash "$(dirname "$0")/install-amneziawg-kernel.sh" || true
fi

AWG_OVERRIDE="wg"
if modprobe amneziawg >/dev/null 2>&1; then
  AWG_OVERRIDE="awg"
fi

mkdir -p "${APP_DIR}/www"
cd "${APP_DIR}"

cat > .env <<EOF
MENU_DOMAIN=${MENU_DOMAIN}
WG_DOMAIN=${WG_DOMAIN}
XUI_DOMAIN=${XUI_DOMAIN}
WG_HOST=${WG_HOST}
WG_PORT=${WG_PORT}
INIT_USERNAME=${INIT_USERNAME}
INIT_PASSWORD=${INIT_PASSWORD}
INIT_DNS=${INIT_DNS}
AWG_OVERRIDE=${AWG_OVERRIDE}
EOF

cat > docker-compose.yml <<'EOF'
services:
  wg-easy:
    image: ghcr.io/wg-easy/wg-easy:15
    container_name: wg-easy
    restart: unless-stopped
    environment:
      - INSECURE=false
      - EXPERIMENTAL_AWG=true
      - OVERRIDE_AUTO_AWG=${AWG_OVERRIDE}
      - INIT_ENABLED=true
      - INIT_USERNAME=${INIT_USERNAME}
      - INIT_PASSWORD=${INIT_PASSWORD}
      - INIT_HOST=${WG_HOST}
      - INIT_PORT=${WG_PORT}
      - INIT_DNS=${INIT_DNS}
    cap_add:
      - NET_ADMIN
      - SYS_MODULE
    sysctls:
      - net.ipv4.ip_forward=1
      - net.ipv4.conf.all.src_valid_mark=1
      - net.ipv6.conf.all.disable_ipv6=0
      - net.ipv6.conf.all.forwarding=1
      - net.ipv6.conf.default.forwarding=1
    volumes:
      - wg_data:/etc/wireguard
      - /lib/modules:/lib/modules:ro
    ports:
      - "${WG_PORT}:${WG_PORT}/udp"
      - "127.0.0.1:51821:51821/tcp"

  x-ui:
    image: ghcr.io/mhsanaei/3x-ui:latest
    container_name: x-ui
    restart: unless-stopped
    network_mode: host
    environment:
      - XRAY_VMESS_AEAD_FORCED=false
      - XUI_ENABLE_FAIL2BAN=true
    volumes:
      - xui_db:/etc/x-ui/
      - xui_cert:/root/cert/

  caddy:
    image: caddy:2
    container_name: vpn-panels-caddy
    restart: unless-stopped
    network_mode: host
    depends_on:
      - wg-easy
      - x-ui
    volumes:
      - ./Caddyfile:/etc/caddy/Caddyfile:ro
      - ./www:/srv:ro
      - caddy_data:/data
      - caddy_config:/config

volumes:
  wg_data:
  xui_db:
  xui_cert:
  caddy_data:
  caddy_config:
EOF

cat > Caddyfile <<EOF
${MENU_DOMAIN} {
  encode zstd gzip
  root * /srv
  file_server
}

${WG_DOMAIN} {
  encode zstd gzip
  reverse_proxy 127.0.0.1:51821
}

${XUI_DOMAIN} {
  encode zstd gzip
  reverse_proxy 127.0.0.1:2053
}
EOF

cat > www/index.html <<EOF
<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>VPN Control Center</title>
  <style>
    body { margin: 0; font-family: Segoe UI, Tahoma, sans-serif; background: #eef3f9; display: grid; place-items: center; min-height: 100vh; }
    .card { width: min(92vw, 760px); background: #fff; border: 1px solid #dbe6f2; border-radius: 16px; padding: 24px; }
    h1 { margin: 0 0 8px; }
    .grid { display: grid; grid-template-columns: repeat(auto-fit,minmax(230px,1fr)); gap: 12px; }
    a { display: block; text-align: center; padding: 12px; border-radius: 10px; text-decoration: none; color: #fff; font-weight: 600; }
    .wg { background: #0b69ff; }
    .xui { background: #059669; }
  </style>
</head>
<body>
  <div class="card">
    <h1>VPN Control Center</h1>
    <div class="grid">
      <a class="wg" href="https://${WG_DOMAIN}" target="_blank" rel="noopener">Open WG-Easy</a>
      <a class="xui" href="https://${XUI_DOMAIN}" target="_blank" rel="noopener">Open 3x-ui</a>
    </div>
  </div>
</body>
</html>
EOF

docker compose down --remove-orphans || true
docker compose up -d

# Try to set 3x-ui credentials if CLI is available.
docker exec x-ui x-ui setting -username "${XUI_USERNAME}" -password "${XUI_PASSWORD}" >/dev/null 2>&1 || true

echo
echo "Done."
echo "Landing page: https://${MENU_DOMAIN}"
echo "wg-easy panel: https://${WG_DOMAIN}"
echo "3x-ui panel: https://${XUI_DOMAIN}"
echo "wg-easy login: ${INIT_USERNAME}"
echo "3x-ui login: ${XUI_USERNAME}"
echo "AWG mode: ${AWG_OVERRIDE}"
