# GIGI Cloud Academy — End-to-End Deployment Guide

Deploy the full-stack application (React frontend + Node.js API + PostgreSQL) on a Linux server (Ubuntu 20.04/22.04) with Nginx reverse proxy and Let's Encrypt SSL.

---

## Table of Contents

1. [Prerequisites](#1-prerequisites)
2. [Server Setup](#2-server-setup)
3. [Install & Configure PostgreSQL](#3-install--configure-postgresql)
4. [Add SSH Key to GitHub](#4-add-ssh-key-to-github)
5. [Deploy Frontend (React App)](#5-deploy-frontend-react-app)
6. [Configure Nginx for Frontend](#6-configure-nginx-for-frontend)
7. [Set Up SSL with Let's Encrypt](#7-set-up-ssl-with-lets-encrypt)
8. [Deploy Backend (Node.js API)](#8-deploy-backend-nodejs-api)
9. [Configure Nginx Reverse Proxy for Backend](#9-configure-nginx-reverse-proxy-for-backend)
10. [Run Backend as a Systemd Service](#10-run-backend-as-a-systemd-service)
11. [Verify the Full Stack](#11-verify-the-full-stack)
12. [Monitoring & Maintenance](#12-monitoring--maintenance)

---

## 1. Prerequisites

- A Linux server (Ubuntu 20.04 or 22.04 recommended)
- A domain name pointing to your server's IP address (A record)
- A GitHub account with access to the following repos:
  - `https://github.com/Moscow04/GiGI-Frontend`
  - `https://github.com/Moscow04/GiGi-Backend`
- SSH access to your server

---

## 2. Server Setup

```bash
# Update system packages
sudo apt update && sudo apt upgrade -y

# Install essential tools
sudo apt install git curl -y

# Install Node.js 20.x LTS
curl -fsSL https://deb.nodesource.com/setup_20.x | sudo -E bash -
sudo apt install -y nodejs

# Verify Node.js and npm
node --version   # v20.x
npm --version    # 10.x

# Install Nginx
sudo apt install nginx -y
```

---

## 3. Install & Configure PostgreSQL

```bash
# Install PostgreSQL
sudo apt update
sudo apt install postgresql postgresql-contrib -y

# Enable and start the service
sudo systemctl enable postgresql
sudo systemctl start postgresql
sudo systemctl status postgresql

# Switch to the postgres user
sudo -i -u postgres

# Launch the PostgreSQL shell
psql

# Create the application user and database
CREATE USER moscow WITH ENCRYPTED PASSWORD 'AlphaTango2025';
CREATE DATABASE gigi_academy OWNER moscow;
GRANT ALL PRIVILEGES ON DATABASE gigi_academy TO moscow;

# Exit PostgreSQL
\q
exit
```

### (Optional) Allow External Database Connections

```bash
# Edit postgresql.conf
sudo nano /etc/postgresql/$(ls /etc/postgresql)/main/postgresql.conf

# Change:
listen_addresses = '*'

# Save and exit (CTRL+X, Y, Enter)

# Edit pg_hba.conf
sudo nano /etc/postgresql/$(ls /etc/postgresql)/main/pg_hba.conf

# Add at the bottom:
host    all             all             0.0.0.0/0               md5

# Restart PostgreSQL
sudo systemctl restart postgresql
```

---

## 4. Add SSH Key to GitHub

```bash
cd ~/.ssh

# Generate SSH key (press Enter to accept defaults)
ssh-keygen -t ed25519 -C "your-email@example.com"

# Display the public key
cat ~/.ssh/id_ed25519.pub
```

1. Copy the output
2. Go to **GitHub → Settings → SSH and GPG keys → New SSH key**
3. Paste the key and save
4. Clone using SSH: `git clone git@github.com:Moscow04/GiGI-Frontend.git`

---

## 5. Deploy Frontend (React App)

```bash
# Go home
cd ~

# Clone the frontend repo
git clone https://github.com/Moscow04/GiGI-Frontend.git

# Move to /var/www
sudo mv GiGI-Frontend /var/www/
cd /var/www/GiGI-Frontend

# Install dependencies
npm install

# Build production bundle
npm run build
```

---

## 6. Configure Nginx for Frontend

```bash
# Create Nginx config
sudo nano /etc/nginx/sites-available/gigi-frontend
```

Paste the following configuration:

```nginx
server {
    listen 80;
    server_name yourdomain.com www.yourdomain.com;

    root /var/www/GiGI-Frontend/dist;
    index index.html;

    location / {
        try_files $uri /index.html;
    }

    error_page 404 /index.html;

    location ~* \.(?:manifest|json|xml)$ {
        add_header Access-Control-Allow-Origin *;
        try_files $uri /index.html;
    }
}
```

```bash
# Enable the site
sudo ln -s /etc/nginx/sites-available/gigi-frontend /etc/nginx/sites-enabled/

# Test configuration
sudo nginx -t

# Restart Nginx
sudo systemctl restart nginx
```

---

## 7. Set Up SSL with Let's Encrypt

```bash
# Install Certbot
sudo apt install certbot python3-certbot-nginx -y

# Obtain and install SSL certificate
sudo certbot --nginx -d yourdomain.com -d www.yourdomain.com

# Test automatic renewal
sudo certbot renew --dry-run
```

After this step, your frontend is live at `https://yourdomain.com`.

---

## 8. Deploy Backend (Node.js API)

```bash
# Go home
cd ~

# Clone the backend repo
git clone https://github.com/Moscow04/GiGi-Backend.git

# Move to /var/www
sudo mv GiGi-Backend /var/www/
cd /var/www/GiGi-Backend

# Install dependencies
npm install

# Create environment file
sudo nano .env
```

Example `.env`:

```env
PORT=5000
DATABASE_URL=postgresql://moscow:AlphaTango2025@localhost:5432/gigi_academy
JWT_SECRET=replace-this-with-a-strong-random-secret
JWT_EXPIRES_IN=7d
CORS_ORIGIN=https://yourdomain.com
```

```bash
# Initialize the database (creates tables and seeds course data)
npm run db:init
```

---

## 9. Configure Nginx Reverse Proxy for Backend

```bash
sudo nano /etc/nginx/sites-available/gigi-backend
```

Paste:

```nginx
server {
    listen 80;
    server_name api.yourdomain.com;

    location / {
        proxy_pass http://127.0.0.1:5000;
        proxy_http_version 1.1;
        proxy_set_header Upgrade $http_upgrade;
        proxy_set_header Connection 'upgrade';
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_cache_bypass $http_upgrade;
    }
}
```

```bash
# Enable the site
sudo ln -s /etc/nginx/sites-available/gigi-backend /etc/nginx/sites-enabled/

# Test and restart
sudo nginx -t
sudo systemctl restart nginx

# Get SSL for the API subdomain too
sudo certbot --nginx -d api.yourdomain.com
```

**Important:** Update your frontend's API base URL to point to `https://api.yourdomain.com`.  
Edit `/var/www/GiGI-Frontend/src/config.js` (or the relevant file where API calls are made) and rebuild:

```bash
cd /var/www/GiGI-Frontend
npm run build
```

---

## 10. Run Backend as a Systemd Service

```bash
sudo nano /etc/systemd/system/gigi-backend.service
```

Paste:

```ini
[Unit]
Description=GIGI Cloud Academy Backend API
After=network.target postgresql.service
Requires=postgresql.service

[Service]
ExecStart=/usr/bin/node /var/www/GiGi-Backend/src/index.js
Restart=always
RestartSec=5
User=www-data
Group=www-data
Environment=NODE_ENV=production
WorkingDirectory=/var/www/GiGi-Backend

[Install]
WantedBy=multi-user.target
```

```bash
# Reload systemd, enable and start the service
sudo systemctl daemon-reload
sudo systemctl enable gigi-backend.service
sudo systemctl start gigi-backend.service

# Check status
sudo systemctl status gigi-backend.service
```

---

## 11. Verify the Full Stack

| Component | URL | Expected Result |
|-----------|-----|-----------------|
| Frontend | `https://yourdomain.com` | GIGI Cloud Academy landing page loads |
| Registration | `https://yourdomain.com/register` | Able to create an account |
| Login | `https://yourdomain.com/login` | Able to sign in |
| Dashboard | `https://yourdomain.com/dashboard` | Protected page shows after login |
| API Health | `https://api.yourdomain.com/api/health` | Returns `{ "status": "ok", ... }` |
| API Courses | `https://api.yourdomain.com/api/courses` | Returns JSON array of courses |

Test the backend directly:

```bash
curl https://api.yourdomain.com/api/health
curl https://api.yourdomain.com/api/courses
```

---

## 12. Monitoring & Maintenance

### View logs

```bash
# Backend service logs
sudo journalctl -u gigi-backend -f

# Nginx access logs
sudo tail -f /var/log/nginx/access.log

# Nginx error logs
sudo tail -f /var/log/nginx/error.log
```

### Restart services

```bash
sudo systemctl restart gigi-backend
sudo systemctl restart nginx
```

### Update the application

```bash
# Frontend
cd /var/www/GiGI-Frontend
git pull
npm install
npm run build
sudo systemctl restart nginx

# Backend
cd /var/www/GiGi-Backend
git pull
npm install
npm run db:init    # if database schema changed
sudo systemctl restart gigi-backend
```

### SSL certificate renewal (automatic)

```bash
# Test the auto-renewal cron job
sudo certbot renew --dry-run
```

### Check disk and memory

```bash
df -h
free -h
```

---

## Troubleshooting

| Symptom | Likely Cause | Fix |
|---------|-------------|-----|
| `502 Bad Gateway` | Backend not running | `sudo systemctl restart gigi-backend` |
| Frontend loads but API calls fail | CORS or wrong API URL | Check `.env` `CORS_ORIGIN` and frontend API base URL |
| `Cannot connect to PostgreSQL` | DB credentials wrong or service down | `sudo systemctl status postgresql` |
| `npm run build` fails | Outdated dependencies | `rm -rf node_modules && npm install` |
| SSL not renewing | Port 80 blocked | Check firewall: `sudo ufw allow 80/tcp` |

---

*Happy deploying! — GIGI Cloud Academy Team*
