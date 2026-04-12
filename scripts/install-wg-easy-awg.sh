#!/usr/bin/env bash
set -euo pipefail

APP_DIR="/opt/wg-easy-awg"

if [[ "${EUID}" -ne 0 ]]; then
  echo "Run as root: sudo bash $0"
  exit 1
fi

echo "== WG-Easy + AmneziaWG installer =="
echo "This installer configures HTTPS, login/password, and expiration-ready panel UI."
echo

read -r -p "Panel domain (example: vpn.example.com): " PANEL_DOMAIN
if [[ -z "${PANEL_DOMAIN}" ]]; then
  echo "Panel domain is required."
  exit 1
fi

read -r -p "WireGuard host for clients (default: ${PANEL_DOMAIN}): " WG_HOST
WG_HOST="${WG_HOST:-$PANEL_DOMAIN}"

read -r -p "WireGuard UDP port (default: 51820): " WG_PORT
WG_PORT="${WG_PORT:-51820}"

read -r -p "Admin login (letters/numbers/_/.-, default: admin): " INIT_USERNAME
INIT_USERNAME="${INIT_USERNAME:-admin}"

if [[ ! "${INIT_USERNAME}" =~ ^[A-Za-z0-9_.-]+$ ]]; then
  echo "Invalid admin login format."
  exit 1
fi

read -r -s -p "Admin password (min 10 chars, no spaces): " INIT_PASSWORD
echo
if [[ "${#INIT_PASSWORD}" -lt 10 || "${INIT_PASSWORD}" =~ [[:space:]#] ]]; then
  echo "Password must be at least 10 chars and contain no spaces or #."
  exit 1
fi

read -r -p "Client DNS list (default: 1.1.1.1,8.8.8.8): " INIT_DNS
INIT_DNS="${INIT_DNS:-1.1.1.1,8.8.8.8}"

if ! command -v docker >/dev/null 2>&1; then
  echo "Installing Docker..."
  curl -fsSL https://get.docker.com | sh
  systemctl enable docker
  systemctl start docker
fi

mkdir -p "${APP_DIR}"
cd "${APP_DIR}"

cat > .env <<EOF
PANEL_DOMAIN=${PANEL_DOMAIN}
WG_HOST=${WG_HOST}
WG_PORT=${WG_PORT}
INIT_USERNAME=${INIT_USERNAME}
INIT_PASSWORD=${INIT_PASSWORD}
INIT_DNS=${INIT_DNS}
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
    networks:
      - panel_net

  caddy:
    image: caddy:2
    container_name: wg-easy-caddy
    restart: unless-stopped
    depends_on:
      - wg-easy
    ports:
      - "80:80"
      - "443:443"
    volumes:
      - ./Caddyfile:/etc/caddy/Caddyfile:ro
      - caddy_data:/data
      - caddy_config:/config
    networks:
      - panel_net

volumes:
  wg_data:
  caddy_data:
  caddy_config:

networks:
  panel_net:
EOF

cat > Caddyfile <<EOF
${PANEL_DOMAIN} {
  encode zstd gzip
  reverse_proxy wg-easy:51821
}
EOF

if docker compose version >/dev/null 2>&1; then
  docker compose up -d
else
  docker-compose up -d
fi

echo
echo "Done."
echo "Panel URL: https://${PANEL_DOMAIN}"
echo "Login: ${INIT_USERNAME}"
echo
echo "Note: for full AmneziaWG mode, your host kernel must have the amneziawg module."
echo "If module is missing, wg-easy will fall back to classic WireGuard."
