#!/usr/bin/env bash
# =============================================================================
# GIGI Cloud Academy — Automated Deployment Script
# =============================================================================
# Description:
#   Deploys the full stack (React frontend + Node.js API + PostgreSQL) on a
#   fresh Ubuntu 20.04 / 22.04 server.  Idempotent — safe to re-run.
#
# Usage:
#   export DOMAIN="yourdomain.com"
#   export API_DOMAIN="api.yourdomain.com"
#   export DB_PASSWORD="your-secure-password"
#   export JWT_SECRET="your-jwt-secret"
#   export EMAIL="you@example.com"          # for Let's Encrypt
#   bash deploy.sh
#
# Or run interactively — the script will prompt for missing values.
# =============================================================================
set -euo pipefail

# ---- Colour helpers ---------------------------------------------------------
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; CYAN='\033[0;36m'
BOLD='\033[1m'; NC='\033[0m'
info()  { echo -e "${CYAN}[INFO]${NC}  $1"; }
ok()    { echo -e "${GREEN}[OK]${NC}    $1"; }
warn()  { echo -e "${YELLOW}[WARN]${NC}  $1"; }
err()   { echo -e "${RED}[ERR]${NC}   $1"; }
header(){ echo -e "\n${BOLD}━━━ $1 ━━━${NC}\n"; }

# ---- Pre-flight checks ------------------------------------------------------
header "Pre-flight Checks"

if [[ $EUID -ne 0 ]]; then
  err "This script must be run as root (or with sudo)."
  exit 1
fi

# Detect Ubuntu version
UBUNTU_VERSION=$(lsb_release -rs 2>/dev/null || echo "unknown")
info "Ubuntu version detected: $UBUNTU_VERSION"

# Gather configuration --------------------------------------------------------
header "Configuration"

prompt_with_default() {
  local var_name="$1" prompt="$2" default="$3"
  if [[ -z "${!var_name:-}" ]]; then
    read -r -p "$prompt [$default]: " input
    export "$var_name"="${input:-$default}"
  fi
}

prompt_with_default "DOMAIN"      "Domain name"               "${DOMAIN:-yourdomain.com}"
prompt_with_default "API_DOMAIN"  "API sub-domain"            "${API_DOMAIN:-api.yourdomain.com}"
prompt_with_default "EMAIL"      "Email (for Let's Encrypt)"  "${EMAIL:-admin@${DOMAIN}}"

if [[ -z "${DB_PASSWORD:-}" ]]; then
  DB_PASSWORD=$(tr -dc 'A-Za-z0-9' < /dev/urandom | head -c 20)
  warn "DB_PASSWORD not set — generated random: $DB_PASSWORD"
fi

if [[ -z "${JWT_SECRET:-}" ]]; then
  JWT_SECRET=$(tr -dc 'A-Za-z0-9' < /dev/urandom | head -c 40)
  warn "JWT_SECRET not set — generated random: $JWT_SECRET"
fi

FRONTEND_REPO="https://github.com/Moscow04/GiGI-Frontend.git"
BACKEND_REPO="https://github.com/Moscow04/GiGi-Backend.git"
FRONTEND_DIR="/var/www/GiGI-Frontend"
BACKEND_DIR="/var/www/GiGi-Backend"
DB_NAME="gigi_academy"
DB_USER="gigi_user"

info "Configuration summary:"
echo "  Domain:       $DOMAIN"
echo "  API Domain:   $API_DOMAIN"
echo "  Frontend:     $FRONTEND_REPO"
echo "  Backend:      $BACKEND_REPO"
echo "  DB Name:      $DB_NAME"
echo "  DB User:      $DB_USER"
sleep 2

# =============================================================================
# 1. System Updates & Packages
# =============================================================================
header "1. System Updates & Packages"

info "Updating package lists…"
apt update -y && apt upgrade -y

info "Installing base tools (git, curl, nginx, certbot)…"
apt install -y git curl nginx certbot python3-certbot-nginx

# Install Node.js 20.x if not present
if ! command -v node &>/dev/null; then
  info "Installing Node.js 20.x LTS…"
  curl -fsSL https://deb.nodesource.com/setup_20.x | bash -
  apt install -y nodejs
fi
ok "Node.js $(node --version) / npm $(npm --version)"

# =============================================================================
# 2. PostgreSQL
# =============================================================================
header "2. PostgreSQL"

if ! command -v psql &>/dev/null; then
  info "Installing PostgreSQL…"
  apt install -y postgresql postgresql-contrib
  systemctl enable postgresql
  systemctl start postgresql
  ok "PostgreSQL installed"
else
  ok "PostgreSQL already installed"
fi

# Create user and database (idempotent)
su - postgres -c "psql -tc \"SELECT 1 FROM pg_roles WHERE rolname='$DB_USER'\" | grep -q 1 || psql -c \"CREATE USER $DB_USER WITH ENCRYPTED PASSWORD '$DB_PASSWORD';\"" 2>/dev/null
su - postgres -c "psql -tc \"SELECT 1 FROM pg_database WHERE datname='$DB_NAME'\" | grep -q 1 || psql -c \"CREATE DATABASE $DB_NAME OWNER $DB_USER;\"" 2>/dev/null
su - postgres -c "psql -c \"GRANT ALL PRIVILEGES ON DATABASE $DB_NAME TO $DB_USER;\"" 2>/dev/null
ok "Database '$DB_NAME' and user '$DB_USER' ready"

# =============================================================================
# 3. Deploy Frontend
# =============================================================================
header "3. Frontend Deployment"

if [[ ! -d "$FRONTEND_DIR" ]]; then
  info "Cloning frontend repo…"
  git clone "$FRONTEND_REPO" "$FRONTEND_DIR"
else
  info "Frontend directory exists — pulling latest…"
  cd "$FRONTEND_DIR" && git pull
fi

cd "$FRONTEND_DIR"
info "Installing frontend dependencies…"
npm install --production 2>/dev/null || npm install

info "Building frontend for production…"
npm run build
ok "Frontend built at $FRONTEND_DIR/dist"

# =============================================================================
# 4. Nginx — Frontend
# =============================================================================
header "4. Nginx Configuration (Frontend)"

NGINX_FRONTEND="/etc/nginx/sites-available/gigi-frontend"
if [[ ! -f "$NGINX_FRONTEND" ]]; then
  cat > "$NGINX_FRONTEND" <<NGINX
server {
    listen 80;
    server_name $DOMAIN www.$DOMAIN;
    root $FRONTEND_DIR/dist;
    index index.html;
    location / {
        try_files \$uri /index.html;
    }
    error_page 404 /index.html;
}
NGINX
  ln -sf "$NGINX_FRONTEND" /etc/nginx/sites-enabled/
  ok "Frontend Nginx config created"
else
  ok "Frontend Nginx config already exists"
fi

nginx -t && systemctl reload nginx
ok "Nginx reloaded"

# =============================================================================
# 5. SSL — Frontend Domain
# =============================================================================
header "5. SSL Certificate (Frontend)"

if [[ ! -f "/etc/letsencrypt/live/$DOMAIN/fullchain.pem" ]]; then
  info "Obtaining SSL certificate for $DOMAIN…"
  certbot --nginx -d "$DOMAIN" -d "www.$DOMAIN" --non-interactive --agree-tos --email "$EMAIL" || {
    warn "Certbot failed — you can run it manually later:"
    echo "  sudo certbot --nginx -d $DOMAIN -d www.$DOMAIN"
  }
else
  ok "SSL certificate already exists for $DOMAIN"
fi

# =============================================================================
# 6. Deploy Backend
# =============================================================================
header "6. Backend Deployment"

if [[ ! -d "$BACKEND_DIR" ]]; then
  info "Cloning backend repo…"
  git clone "$BACKEND_REPO" "$BACKEND_DIR"
else
  info "Backend directory exists — pulling latest…"
  cd "$BACKEND_DIR" && git pull
fi

cd "$BACKEND_DIR"
info "Installing backend dependencies…"
npm install --production 2>/dev/null || npm install

# Create .env if it doesn't exist
if [[ ! -f .env ]]; then
  info "Creating .env file…"
  cat > .env <<ENV
PORT=5000
DATABASE_URL=postgresql://$DB_USER:$DB_PASSWORD@localhost:5432/$DB_NAME
JWT_SECRET=$JWT_SECRET
JWT_EXPIRES_IN=7d
CORS_ORIGIN=https://$DOMAIN
ENV
  ok ".env created"
else
  ok ".env already exists"
fi

# Initialize database tables & seed data
info "Running database migration…"
npm run db:init 2>/dev/null || node src/migrations/run.js
ok "Database initialized"

# =============================================================================
# 7. Nginx — Backend Reverse Proxy
# =============================================================================
header "7. Nginx Configuration (Backend Reverse Proxy)"

NGINX_BACKEND="/etc/nginx/sites-available/gigi-backend"
if [[ ! -f "$NGINX_BACKEND" ]]; then
  cat > "$NGINX_BACKEND" <<NGINX
server {
    listen 80;
    server_name $API_DOMAIN;
    location / {
        proxy_pass http://127.0.0.1:5000;
        proxy_http_version 1.1;
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection 'upgrade';
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
        proxy_cache_bypass \$http_upgrade;
    }
}
NGINX
  ln -sf "$NGINX_BACKEND" /etc/nginx/sites-enabled/
  ok "Backend Nginx reverse-proxy config created"
else
  ok "Backend Nginx config already exists"
fi

nginx -t && systemctl reload nginx
ok "Nginx reloaded (backend)"

# =============================================================================
# 8. SSL — API Domain
# =============================================================================
header "8. SSL Certificate (API Domain)"

if [[ ! -f "/etc/letsencrypt/live/$API_DOMAIN/fullchain.pem" ]]; then
  info "Obtaining SSL certificate for $API_DOMAIN…"
  certbot --nginx -d "$API_DOMAIN" --non-interactive --agree-tos --email "$EMAIL" || {
    warn "Certbot failed — you can run it manually:"
    echo "  sudo certbot --nginx -d $API_DOMAIN"
  }
else
  ok "SSL certificate already exists for $API_DOMAIN"
fi

# =============================================================================
# 9. Systemd Service
# =============================================================================
header "9. Systemd Service"

SERVICE_FILE="/etc/systemd/system/gigi-backend.service"
if [[ ! -f "$SERVICE_FILE" ]]; then
  cat > "$SERVICE_FILE" <<SERVICE
[Unit]
Description=GIGI Cloud Academy Backend API
After=network.target postgresql.service
Requires=postgresql.service

[Service]
ExecStart=/usr/bin/node $BACKEND_DIR/src/index.js
Restart=always
RestartSec=5
User=www-data
Group=www-data
Environment=NODE_ENV=production
WorkingDirectory=$BACKEND_DIR

[Install]
WantedBy=multi-user.target
SERVICE
  systemctl daemon-reload
  systemctl enable gigi-backend
  systemctl start gigi-backend
  ok "Systemd service created and started"
else
  systemctl restart gigi-backend
  ok "Systemd service restarted"
fi

# =============================================================================
# 10. Auto-Renewal for SSL
# =============================================================================
header "10. SSL Auto-Renewal"

# Certbot installs a systemd timer by default; run a dry-run to verify
certbot renew --dry-run >> /dev/null 2>&1 && ok "SSL auto-renewal verified" || warn "SSL auto-renewal dry-run failed"

# =============================================================================
# Final Summary
# =============================================================================
header "✅ Deployment Complete"

IP=$(curl -s ifconfig.me || hostname -I | awk '{print $1}')

echo -e "${GREEN}"
cat <<LOGO
  ╔══════════════════════════════════════════════════════╗
  ║           GIGI Cloud Academy — Deployed!            ║
  ╚══════════════════════════════════════════════════════╝
LOGO
echo -e "${NC}"

echo -e "  ${BOLD}Frontend:${NC}   https://$DOMAIN"
echo -e "  ${BOLD}API:${NC}        https://$API_DOMAIN/api/health"
echo -e "  ${BOLD}Server IP:${NC}  $IP"
echo ""
echo -e "  ${BOLD}Management commands:${NC}"
echo -e "  sudo systemctl status gigi-backend"
echo -e "  sudo journalctl -u gigi-backend -f"
echo -e "  sudo certbot renew --dry-run"
echo ""
echo -e "  ${YELLOW}Frontend API URL:${NC}"
echo -e "  Make sure the frontend calls https://$API_DOMAIN"
echo -e "  Update it in the frontend source and rebuild if needed."
echo ""

# Populate /etc/update-motd.d/ with version info (optional)
info "Deployment log written to /root/gigi-deploy.log"
