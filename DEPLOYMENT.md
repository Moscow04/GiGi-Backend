# GIGI Cloud Academy — End-to-End Deployment Guide

> **Beginner-friendly guide** to deploying a full-stack React + Node.js + PostgreSQL application on Ubuntu with Nginx, SSL, systemd, and GitHub Actions CI/CD.

---

## Table of Contents

1. [Architecture Overview](#architecture-overview)
2. [How It All Connects](#how-it-all-connects)
3. [Automated Script: `deploy.sh`](#automated-script-deploysh)
4. [Manual Step-by-Step](#manual-step-by-step)
5. [CI/CD with GitHub Actions](#cicd-with-github-actions)
6. [Monitoring & Maintenance](#monitoring--maintenance)
7. [Troubleshooting](#troubleshooting)

---

## Architecture Overview

Understanding *how the pieces fit together* is the first step to becoming a confident developer.

```
┌─────────────────────────────────────────────────────────────┐
│                      Internet Users                          │
│           (browser at https://yourdomain.com)                │
└──────────────────────────┬──────────────────────────────────┘
                           │
                           ▼
┌──────────────────────────────────────────────────────────────┐
│                    Cloud DNS (A Record)                       │
│   yourdomain.com  ──►  server-ip                             │
│   api.yourdomain.com ──►  server-ip                          │
└──────────────────────────┬───────────────────────────────────┘
                           │
                           ▼
┌──────────────────────────────────────────────────────────────┐
│               Ubuntu Server (your VPS / bare metal)           │
│                                                               │
│   ┌──────────────────────┐    ┌──────────────────────────┐   │
│   │   Nginx (port 80/443) │    │   Nginx (port 80/443)    │   │
│   │   Frontend config     │    │   Backend reverse-proxy  │   │
│   │   serves static files │    │   proxies to localhost   │   │
│   │   /var/www/.../dist   │    │   :5000                  │   │
│   └──────────┬───────────┘    └──────────┬────────────────┘   │
│              │                            │                    │
│              ▼                            ▼                    │
│   ┌──────────────────────┐    ┌──────────────────────────┐   │
│   │   React SPA (Vite)   │    │  Node.js (Express) API   │   │
│   │   ─────────────────  │    │  ─────────────────────── │   │
│   │   Static HTML/CSS/JS │    │  Handles:                │   │
│   │   served by Nginx    │    │  • Auth (JWT)            │   │
│   │                      │    │  • Courses               │   │
│   │   API calls go to    │◄───│  • Enrollments           │   │
│   │   api.yourdomain.com │    │  • Contact form          │   │
│   └──────────────────────┘    └──────────┬────────────────┘   │
│                                          │                    │
│                                          ▼                    │
│                               ┌──────────────────────────┐   │
│                               │   PostgreSQL (port 5432)  │   │
│                               │   Database: gigi_academy  │   │
│                               │   Tables: users, courses, │   │
│                               │   enrollments, contacts   │   │
│                               └──────────────────────────┘   │
│                                                               │
└───────────────────────────────────────────────────────────────┘
```

### What each component does

| Component | Role | How it runs |
|-----------|------|-------------|
| **React SPA** | The user interface — what you see in the browser | Built into static files with `npm run build`, served by Nginx |
| **Nginx** | Web server + reverse proxy | System service (`systemctl`), listens on ports 80 (HTTP) and 443 (HTTPS) |
| **Node.js API** | Backend logic — handles data, auth, business rules | Managed by `systemd` (auto-restarts if it crashes) |
| **PostgreSQL** | Database — stores all persistent data | System service, listens on port 5432 |
| **Let's Encrypt** | Free SSL/TLS certificates | Certbot runs periodically to renew before expiry |
| **GitHub Actions** | CI/CD pipeline | Runs in the cloud when you push code; deploys automatically to your server |

---

## How It All Connects

Here's the flow when a user visits your site:

```
User's Browser
      │
      │ 1. Types https://yourdomain.com
      ▼
   DNS resolves to your server IP
      │
      ▼
   Nginx (port 443 — HTTPS)
      │
      ├── If path is /, /courses, /login, etc.
      │     → Serves the React app (index.html)
      │       → Browser loads the SPA
      │         → React Router handles navigation client-side
      │
      ├── If path is /api/*
      │     → Reverse-proxies to localhost:5000 (Node.js)
      │       → Express routes handle the request
      │         → Queries PostgreSQL if needed
      │         → Returns JSON response
      │
      └── If path doesn't match any file
            → Returns index.html (so React Router can handle it)
```

---

## Automated Script: `deploy.sh`

For a **one-command deployment**, use the provided shell script:

```bash
# Download and run (you'll be prompted for configuration)
bash <(curl -fsSL https://raw.githubusercontent.com/Moscow04/GiGi-Backend/master/deploy.sh)
```

Or pass everything upfront:

```bash
export DOMAIN="yourdomain.com"
export API_DOMAIN="api.yourdomain.com"
export DB_PASSWORD="your-secure-password"
export JWT_SECRET="your-random-secret"
export EMAIL="admin@yourdomain.com"
bash deploy.sh
```

### What `deploy.sh` does (in order)

| Step | What happens |
|------|-------------|
| **Pre-flight** | Checks root, detects OS, prompts for any missing config |
| **System packages** | Updates apt, installs git, curl, nginx, certbot, Node.js 20.x |
| **PostgreSQL** | Installs PostgreSQL, creates database `gigi_academy` and user, grants privileges |
| **Frontend** | Clones repo, runs `npm install && npm run build` into `dist/` |
| **Nginx (frontend)** | Creates config that serves the `dist/` folder for your domain |
| **SSL (frontend)** | Runs Certbot to get HTTPS certificate for your domain |
| **Backend** | Clones repo, installs deps, creates `.env` with DB/JWT config |
| **Database init** | Runs `npm run db:init` to create tables and seed course data |
| **Nginx (backend)** | Creates reverse-proxy config so `api.yourdomain.com` forwards to port 5000 |
| **SSL (backend)** | Gets separate HTTPS certificate for the API subdomain |
| **Systemd service** | Creates `gigi-backend.service` so the API runs as a daemon (auto-starts on boot, auto-restarts on crash) |
| **Auto-renewal** | Verifies Certbot's automatic SSL renewal is working |

### What the script creates on your server

```
/etc/nginx/
  ├── sites-available/
  │   ├── gigi-frontend       # serves React app for yourdomain.com
  │   └── gigi-backend        # reverse-proxy to Node.js for api.yourdomain.com
  └── sites-enabled/
      ├── gigi-frontend → ../sites-available/gigi-frontend
      └── gigi-backend  → ../sites-available/gigi-backend

/var/www/
  ├── GiGI-Frontend/
  │   ├── dist/               # built static files (served by Nginx)
  │   ├── src/                # React source code
  │   └── package.json
  └── GiGi-Backend/
      ├── src/                # Express API source code
      ├── .env                # environment variables (DB, JWT, CORS)
      └── package.json

/etc/systemd/system/
  └── gigi-backend.service    # ensures Node.js runs continuously
```

---

## Manual Step-by-Step

If you prefer to do things manually to understand every command, follow the steps below.

### 1. Prerequisites

- A Linux server (Ubuntu 20.04 or 22.04 recommended)
- A domain name pointing to your server's IP address (A record)
- A GitHub account with access to:
  - `https://github.com/Moscow04/GiGI-Frontend`
  - `https://github.com/Moscow04/GiGi-Backend`
- SSH access to your server

### 2. Server Setup

```bash
sudo apt update && sudo apt upgrade -y
sudo apt install git curl -y

# Install Node.js 20.x LTS
curl -fsSL https://deb.nodesource.com/setup_20.x | sudo -E bash -
sudo apt install -y nodejs
node --version   # v20.x
npm --version    # 10.x

# Install Nginx
sudo apt install nginx -y
```

### 3. Install & Configure PostgreSQL

```bash
sudo apt install postgresql postgresql-contrib -y
sudo systemctl enable postgresql
sudo systemctl start postgresql

# Create database and user
sudo -i -u postgres
psql

CREATE USER gigi_user WITH ENCRYPTED PASSWORD 'your-password';
CREATE DATABASE gigi_academy OWNER gigi_user;
GRANT ALL PRIVILEGES ON DATABASE gigi_academy TO gigi_user;
\q
exit
```

### 4. Add SSH Key to GitHub

```bash
cd ~/.ssh
ssh-keygen -t ed25519 -C "your-email@example.com"
cat ~/.ssh/id_ed25519.pub
```

Copy the output and add it at **GitHub → Settings → SSH and GPG keys → New SSH key**.

### 5. Deploy Frontend

```bash
cd ~
git clone https://github.com/Moscow04/GiGI-Frontend.git
sudo mv GiGI-Frontend /var/www/
cd /var/www/GiGI-Frontend
npm install
npm run build
```

### 6. Configure Nginx for Frontend

```bash
sudo nano /etc/nginx/sites-available/gigi-frontend
```

```nginx
server {
    listen 80;
    server_name yourdomain.com www.yourdomain.com;
    root /var/www/GiGI-Frontend/dist;
    index index.html;
    location / { try_files $uri /index.html; }
    error_page 404 /index.html;
}
```

```bash
sudo ln -s /etc/nginx/sites-available/gigi-frontend /etc/nginx/sites-enabled/
sudo nginx -t && sudo systemctl restart nginx
```

### 7. Set Up SSL

```bash
sudo apt install certbot python3-certbot-nginx -y
sudo certbot --nginx -d yourdomain.com -d www.yourdomain.com
sudo certbot renew --dry-run
```

### 8. Deploy Backend

```bash
cd ~
git clone https://github.com/Moscow04/GiGi-Backend.git
sudo mv GiGi-Backend /var/www/
cd /var/www/GiGi-Backend
npm install
sudo nano .env   # configure your database URL, JWT secret, CORS origin
npm run db:init
```

Example `.env`:

```env
PORT=5000
DATABASE_URL=postgresql://gigi_user:your-password@localhost:5432/gigi_academy
JWT_SECRET=your-random-secret
JWT_EXPIRES_IN=7d
CORS_ORIGIN=https://yourdomain.com
```

### 9. Configure Nginx Reverse Proxy for Backend

```bash
sudo nano /etc/nginx/sites-available/gigi-backend
```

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
sudo ln -s /etc/nginx/sites-available/gigi-backend /etc/nginx/sites-enabled/
sudo nginx -t && sudo systemctl restart nginx
sudo certbot --nginx -d api.yourdomain.com
```

### 10. Run Backend as a Systemd Service

```bash
sudo nano /etc/systemd/system/gigi-backend.service
```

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
sudo systemctl daemon-reload
sudo systemctl enable gigi-backend.service
sudo systemctl start gigi-backend.service
sudo systemctl status gigi-backend.service
```

### 11. Verify

| Component | URL | Expected Result |
|-----------|-----|-----------------|
| Frontend | `https://yourdomain.com` | Landing page loads |
| Registration | `https://yourdomain.com/register` | Account creation works |
| Login | `https://yourdomain.com/login` | Sign-in works |
| Dashboard | `https://yourdomain.com/dashboard` | Protected page after login |
| API Health | `https://api.yourdomain.com/api/health` | `{ "status": "ok" }` |

```bash
curl https://api.yourdomain.com/api/health
curl https://api.yourdomain.com/api/courses
```

---

## CI/CD with GitHub Actions

### What is CI/CD?

- **CI** (Continuous Integration) — every time you push code, GitHub automatically checks that it builds and passes tests. This catches bugs early.
- **CD** (Continuous Deployment) — after CI passes, the new code is automatically deployed to your production server.

### Pipeline structure

```
You push code ──► GitHub ──► GitHub Actions runner (cloud)
                                │
                                ├── 1. Checkout code
                                ├── 2. Setup Node.js
                                ├── 3. npm ci (clean install)
                                ├── 4. npm run build
                                ├── 5. npm test (optional)
                                │
                                └── 6. Deploy via SSH
                                      │
                                      └── Server: rsync new files
                                              └── Restart service / reload Nginx
```

### Files

| File | Location | Purpose |
|------|----------|---------|
| `deploy.yml` | `GiGI-Frontend/.github/workflows/deploy.yml` | Builds the React app and syncs `dist/` to the server |
| `deploy.yml` | `GiGi-Backend/.github/workflows/deploy.yml` | Syncs backend source, installs deps, runs migrations, restarts the service |

### How the workflow files work

```yaml
# Simplified explanation of .github/workflows/deploy.yml
name: Deploy Frontend       # Name shown in GitHub Actions tab

on:                          # When does this run?
  push:                      # On every push...
    branches: [ main ]       # ...to the main branch
  workflow_dispatch:         # Also can run manually from GitHub UI

jobs:
  build-and-deploy:          # A single job named "build-and-deploy"
    runs-on: ubuntu-latest   # Runs on GitHub's Ubuntu machines (free)

    steps:
      # Step 1: Download your code to the runner
      - uses: actions/checkout@v4

      # Step 2: Install Node.js on the runner
      - uses: actions/setup-node@v4
        with:
          node-version: 20

      # Step 3: Install dependencies (npm ci is faster than npm install)
      - run: npm ci

      # Step 4: Build the production bundle
      - run: npm run build

      # Step 5: Upload dist/ to your server via rsync over SSH
      - uses: easingthemes/ssh-deploy@v4
        with:
          SSH_PRIVATE_KEY: ${{ secrets.SSH_PRIVATE_KEY }}
          REMOTE_HOST:     ${{ secrets.SSH_HOST }}
          REMOTE_USER:     ${{ secrets.SSH_USER }}
          SOURCE:          dist/
          TARGET:          /var/www/GiGI-Frontend/dist/
```

### Setting up GitHub Secrets

For the CI/CD to access your server, GitHub needs SSH credentials. These are stored as **secrets** (encrypted environment variables).

1. Go to your GitHub repo → **Settings → Secrets and variables → Actions**
2. Click **New repository secret**
3. Add these secrets (both repos need them):

| Secret Name | Value | Where to get it |
|------------|-------|----------------|
| `SSH_PRIVATE_KEY` | Your private SSH key | `cat ~/.ssh/id_ed25519` from your *local machine* |
| `SSH_HOST` | Your server's IP or domain | e.g. `192.168.1.100` or `yourdomain.com` |
| `SSH_USER` | SSH username | Usually `ubuntu`, `root`, or `deploy` |

> **Security tip:** Create a dedicated deploy key with limited permissions rather than using your personal SSH key. See [GitHub's guide on deploy keys](https://docs.github.com/en/authentication/connecting-to-github-with-ssh/managing-deploy-keys).

### What happens on each push

**Frontend repo** — when you push to `main`:

1. GitHub spins up a fresh Ubuntu VM
2. Checks out your frontend code
3. Runs `npm ci` (clean install)
4. Runs `npm run build` → produces `dist/`
5. Rsyncs `dist/` to your server at `/var/www/GiGI-Frontend/dist/`
6. Runs `sudo systemctl reload nginx` to serve the new files

**Backend repo** — when you push to `main`:

1. GitHub spins up a fresh Ubuntu VM
2. Checks out your backend code
3. Runs `npm ci`
4. Starts a temporary PostgreSQL container for tests (optional)
5. Rsyncs all backend source (excluding `node_modules`, `.env`, `.git`) to `/var/www/GiGi-Backend/`
6. SSHs into the server and runs:
   - `npm install --production`
   - `npm run db:init` (apply any new migrations)
   - `sudo systemctl restart gigi-backend`

---

## Monitoring & Maintenance

### View logs

```bash
# Backend API logs (real-time)
sudo journalctl -u gigi-backend -f

# Nginx access and error logs
sudo tail -f /var/log/nginx/access.log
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
npm run db:init    # only if database schema changed
sudo systemctl restart gigi-backend
```

Or just push to GitHub — the CI/CD pipeline does all of this automatically!

### SSL auto-renewal

```bash
# Certbot runs daily via systemd timer — verify it works:
sudo certbot renew --dry-run
```

---

## Troubleshooting

| Symptom | Likely Cause | Fix |
|---------|-------------|-----|
| `502 Bad Gateway` | Backend not running | `sudo systemctl restart gigi-backend` |
| Frontend loads but API calls fail | CORS or wrong API URL | Check `.env` `CORS_ORIGIN` matches your domain |
| `Cannot connect to PostgreSQL` | DB credentials wrong or service down | `sudo systemctl status postgresql` |
| `npm run build` fails | Outdated node_modules | `rm -rf node_modules && npm install` |
| SSL not renewing | Port 80 blocked by firewall | `sudo ufw allow 80/tcp` |
| CI/CD deploy fails | SSH key not added to server | Run `ssh-copy-id user@server` from the machine that generated the key |

### Common Nginx debugging commands

```bash
sudo nginx -t                # Test config syntax
sudo systemctl status nginx  # Check if Nginx is running
sudo journalctl -u nginx -f  # Nginx error logs in real-time
```

---

## Repository File Reference

```
GiGI-Frontend/
├── .github/workflows/
│   └── deploy.yml          # CI/CD: build + deploy frontend on push
├── src/                     # React source code
├── public/                  # Static assets
├── package.json             # Dependencies and scripts
└── README.md

GiGi-Backend/
├── .github/workflows/
│   └── deploy.yml          # CI/CD: test + deploy backend on push
├── src/
│   ├── index.js            # Express server entry point
│   ├── config/database.js  # PostgreSQL connection pool
│   ├── controllers/        # Route handlers (auth, courses, etc.)
│   ├── middleware/          # JWT auth, validation
│   ├── routes/             # Express router definitions
│   └── migrations/         # SQL schema + seed data
├── deploy.sh               # One-command full-stack deployment script
├── .env.example            # Environment variable template
├── DEPLOYMENT.md           # This guide
└── package.json
```

---

> **You've made it!** You now understand the full architecture, can deploy with one command or step-by-step, and have automated CI/CD so every code push updates your live site.  
>
> *Happy deploying! — GIGI Cloud Academy Team*
