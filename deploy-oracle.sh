#!/usr/bin/env bash
set -euo pipefail

# Oracle Cloud Always-Free (VM.Standard.E2.1.Micro, Ubuntu 24.04 amd64) bootstrap
# for Crossfield OJS + Cloudflare Tunnel.

if [ "$(uname -m)" != "x86_64" ]; then
  echo "Warning: pkpofficial/ojs:lts is built for linux/amd64 (x86_64). Detected $(uname -m)."
fi

# 1. Add 2 GB swap on 1 GB RAM E2.1.Micro VMs so MariaDB + Apache never OOM
if ! swapon --show | grep -q '/swapfile'; then
  echo "Creating 2G swapfile..."
  sudo fallocate -l 2G /swapfile
  sudo chmod 600 /swapfile
  sudo mkswap /swapfile
  sudo swapon /swapfile
  echo '/swapfile none swap sw 0 0' | sudo tee -a /etc/fstab >/dev/null
fi

# 2. Install Docker & Docker Compose plugin if missing
if ! command -v docker >/dev/null 2>&1; then
  echo "Installing Docker..."
  curl -fsSL https://get.docker.com | sudo sh
  sudo usermod -aG docker "$USER"
  echo "Docker installed. If permission denied below, log out and SSH back in."
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

# 3. Prepare .env
if [ ! -f .env ]; then
  cp .env.prod.example .env
  RAND_PASS="$(openssl rand -hex 16)"
  sed -i "s/REPLACE_WITH_STRONG_DB_PASSWORD/${RAND_PASS}/g" .env
  echo "Created .env with a generated DB_PASS."
fi

# 4. Extract matching config.TEMPLATE.inc.php from pkpofficial/ojs:lts
mkdir -p volumes/config
if [ ! -f volumes/config/pkp.config.inc.php ]; then
  echo "Pulling pkpofficial/ojs:lts and extracting config.TEMPLATE.inc.php..."
  docker pull pkpofficial/ojs:lts
  docker run --rm --entrypoint cat pkpofficial/ojs:lts /var/www/html/config.TEMPLATE.inc.php > volumes/config/pkp.config.inc.php

  API_SECRET="$(openssl rand -hex 24)"
  SALT_SECRET="$(openssl rand -hex 24)"
  sed -i 's|base_url = "https://pkp.sfu.ca/ojs"|base_url = "https://ojs.crossfieldjournal.org"|g' volumes/config/pkp.config.inc.php
  sed -i "s|allowed_hosts = ''|allowed_hosts = '[\"ojs.crossfieldjournal.org\", \"localhost\", \"localhost:8080\"]'|g" volumes/config/pkp.config.inc.php
  sed -i 's|trust_x_forwarded_for = Off|trust_x_forwarded_for = On|g' volumes/config/pkp.config.inc.php
  sed -i 's|time_zone = "UTC"|time_zone = "UTC"|g' volumes/config/pkp.config.inc.php
  sed -i "s|api_key_secret = \"\"|api_key_secret = \"${API_SECRET}\"|g" volumes/config/pkp.config.inc.php
  sed -i "s|salt = \"YouMustSetASecretKeyHere!!\"|salt = \"${SALT_SECRET}\"|g" volumes/config/pkp.config.inc.php
fi

# 5. Boot OJS + MariaDB bound to 127.0.0.1:8080
docker compose -f docker-compose.yml -f docker-compose.prod.yml up -d

echo ""
echo "Containers are running. Next:"
echo "1) Wait ~15s for MariaDB, then run the OJS CLI installer:"
echo "   docker exec -it pkp_app_crossfield php /var/www/html/tools/install.php"
echo "   (DB host: db | driver: mysqli | db user/name: pkp | DB_PASS is in .env)"
echo "2) After install, ensure volumes/config/pkp.config.inc.php still has:"
echo "   allowed_hosts = '[\"ojs.crossfieldjournal.org\"]'"
echo "   trust_x_forwarded_for = On"
echo "   then run: docker compose -f docker-compose.yml -f docker-compose.prod.yml restart app"
echo "3) Connect Cloudflare Tunnel (ojs.crossfieldjournal.org -> http://127.0.0.1:8080)."
