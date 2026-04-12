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

  # If script runs inside SSH session, trust the current server-side port.
  if [[ -n "${SSH_CONNECTION:-}" ]]; then
    port="$(echo "${SSH_CONNECTION}" | awk '{print $4}')"
  fi

  if [[ -z "${port}" ]]; then
    port="$(awk '/^[[:space:]]*Port[[:space:]]+[0-9]+/ && $1 !~ /^#/ {print $2; exit}' /etc/ssh/sshd_config 2>/dev/null || true)"
  fi

  if [[ -z "${port}" ]]; then
    port="22"
  fi

  echo "${port}"
}

configure_firewall() {
  local wg_port="$1"
  local ssh_port
  ssh_port="$(detect_ssh_port)"

  apt-get install -y ufw >/dev/null 2>&1 || true

  if command -v ufw >/dev/null 2>&1; then
    ufw --force reset >/dev/null 2>&1 || true
    ufw default deny incoming >/dev/null 2>&1 || true
    ufw default allow outgoing >/dev/null 2>&1 || true
    ufw allow "${ssh_port}/tcp" >/dev/null 2>&1 || true
    ufw allow 80/tcp >/dev/null 2>&1 || true
    ufw allow 443/tcp >/dev/null 2>&1 || true
    ufw allow "${wg_port}/udp" >/dev/null 2>&1 || true
    ufw --force enable >/dev/null 2>&1 || true
    ufw reload >/dev/null 2>&1 || true
    echo "Firewall configured (UFW): SSH ${ssh_port}/tcp, 80/tcp, 443/tcp, ${wg_port}/udp."
    return 0
  fi

  echo "WARNING: UFW not found, firewall auto-configuration skipped."
  return 0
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

read -r -p "Main domain for landing page (example: panel.example.com): " MENU_DOMAIN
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

if [[ "${WG_HOST}" =~ ^(127\.0\.0\.1|localhost|10\.|192\.168\.|172\.(1[6-9]|2[0-9]|3[0-1])\.) ]]; then
  echo "WARNING: WG_HOST looks private/local (${WG_HOST})."
  echo "Clients from the Internet usually need a public domain or public IP."
fi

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
    networks:
      - panel_net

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
    depends_on:
      - wg-easy
      - x-ui
    ports:
      - "80:80"
      - "443:443"
    volumes:
      - ./Caddyfile:/etc/caddy/Caddyfile:ro
      - ./www:/srv:ro
      - caddy_data:/data
      - caddy_config:/config
    extra_hosts:
      - "host.docker.internal:host-gateway"
    networks:
      - panel_net

volumes:
  wg_data:
  xui_db:
  xui_cert:
  caddy_data:
  caddy_config:

networks:
  panel_net:
EOF

cat > Caddyfile <<EOF
${MENU_DOMAIN} {
  encode zstd gzip
  root * /srv
  file_server
}

${WG_DOMAIN} {
  encode zstd gzip
  reverse_proxy wg-easy:51821
}

${XUI_DOMAIN} {
  encode zstd gzip
  reverse_proxy host.docker.internal:2053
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
    :root { color-scheme: light; }
    body {
      margin: 0;
      font-family: "Segoe UI", Tahoma, sans-serif;
      background: radial-gradient(circle at 10% 10%, #f3f8ff 0%, #edf2f7 35%, #dde7f4 100%);
      min-height: 100vh;
      display: grid;
      place-items: center;
      color: #1f2937;
    }
    .card {
      width: min(92vw, 760px);
      background: rgba(255,255,255,.92);
      border: 1px solid #dbe6f2;
      border-radius: 18px;
      padding: 28px;
      box-shadow: 0 14px 40px rgba(20, 38, 68, .12);
    }
    h1 { margin: 0 0 8px; font-size: 30px; }
    p { margin: 0 0 20px; color: #4b5563; }
    .grid {
      display: grid;
      grid-template-columns: repeat(auto-fit,minmax(250px,1fr));
      gap: 14px;
    }
    .btn {
      display: block;
      text-decoration: none;
      border-radius: 12px;
      padding: 14px 16px;
      color: #fff;
      font-weight: 600;
      text-align: center;
      transition: transform .15s ease, box-shadow .15s ease;
    }
    .btn:hover { transform: translateY(-1px); }
    .wg { background: linear-gradient(120deg, #0b69ff, #0ea5e9); box-shadow: 0 8px 20px rgba(14, 165, 233, .35); }
    .xui { background: linear-gradient(120deg, #059669, #10b981); box-shadow: 0 8px 20px rgba(16, 185, 129, .35); }
    .tip {
      margin-top: 16px;
      padding: 12px;
      border-radius: 10px;
      background: #fff7e6;
      border: 1px solid #fde68a;
      color: #7c5200;
      font-size: 14px;
    }
  </style>
</head>
<body>
  <div class="card">
    <h1>VPN Control Center</h1>
    <p>Choose panel</p>
    <div class="grid">
      <a class="btn wg" href="https://${WG_DOMAIN}" target="_blank" rel="noopener">Open WG-Easy (AmneziaWG)</a>
      <a class="btn xui" href="https://${XUI_DOMAIN}" target="_blank" rel="noopener">Open 3x-ui</a>
    </div>
    <div class="tip">
      If Amnezia client gets stuck on "Connecting...", check DNS and UDP port ${WG_PORT} reachability.
    </div>
  </div>
</body>
</html>
EOF

if docker compose version >/dev/null 2>&1; then
  docker compose down --remove-orphans || true
  docker compose up -d
else
  docker-compose down --remove-orphans || true
  docker-compose up -d
fi

# Try to apply 3x-ui credentials if CLI command exists in container.
docker exec x-ui x-ui setting -username "${XUI_USERNAME}" -password "${XUI_PASSWORD}" >/dev/null 2>&1 || true

echo
echo "Done."
echo "Landing page: https://${MENU_DOMAIN}"
echo "wg-easy panel: https://${WG_DOMAIN}"
echo "3x-ui panel: https://${XUI_DOMAIN}"
echo "wg-easy login: ${INIT_USERNAME}"
echo "3x-ui login: ${XUI_USERNAME}"
echo

echo "=== Quick AWG diagnostics ==="
echo "1) Kernel module:"
if lsmod | grep -q '^amneziawg'; then
  echo "   OK: amneziawg loaded."
else
  echo "   WARN: amneziawg not loaded. Run: sudo modprobe amneziawg"
fi

echo "2) UDP port listener (${WG_PORT}):"
if ss -lun | grep -q ":${WG_PORT}"; then
  echo "   OK: UDP ${WG_PORT} is listening."
else
  echo "   WARN: UDP ${WG_PORT} not detected."
fi

echo "3) Container mode:"
if docker exec wg-easy sh -lc 'test -f /etc/wireguard/wg0.conf' >/dev/null 2>&1; then
  echo "   OK: wg-easy is up."
else
  echo "   WARN: wg-easy configuration not found inside container."
fi

echo
echo "If AWG still does not connect, run:"
echo "sudo bash $(dirname "$0")/diagnose-awg-connection.sh ${APP_DIR}"
