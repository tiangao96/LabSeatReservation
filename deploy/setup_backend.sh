#!/bin/bash
# Server-side bootstrap: install Redis, generate the backend config (app.env / RSA key pair), start the backend and probe it.
# Note: this script contains no real credentials; the DB password and JWT secret come from environment variables or interactive input.
set -e

echo "===== 1. install Redis ====="
if ! command -v redis-server >/dev/null 2>&1; then
  (dnf install -y redis 2>&1 || yum install -y redis 2>&1 || echo "REPOS_FAIL")
fi
if command -v redis-server >/dev/null 2>&1; then
  systemctl enable --now redis 2>/dev/null || systemctl enable --now redis-server 2>/dev/null || true
  sleep 2
  echo "redis ping => $(redis-cli ping 2>&1)"
else
  echo "!!! redis-server is still unavailable; manual handling required (optional, only for the session whitelist)"
fi

echo "===== 2. generate config/app.env ====="
cd "$(dirname "$0")"          # deploy/ (lab-deploy.sh looks for config/ here)
mkdir -p config
if [[ -f config/app.env ]]; then
  echo "config/app.env already exists, skipping (back up and delete it first to rebuild)"
else
  DB_PASS_IN="${DB_PASS:?run this script with the environment variable DB_PASS=<password> to avoid committing credentials}"
  JWT=$(openssl rand -hex 48)
  cat > config/app.env <<ENVEOF
DB_HOST=${DB_HOST:-127.0.0.1}
DB_PORT=${DB_PORT:-3306}
DB_NAME=${DB_NAME:-lab_reservation}
DB_USER=${DB_USER:-lab_reservation}
DB_PASS=$DB_PASS_IN
JWT_SECRET=$JWT
PORT=${PORT:-8090}
SERVER_PORT=${SERVER_PORT:-8090}
ENVEOF
  chmod 600 config/app.env
  echo "config/app.env generated (port=${SERVER_PORT:-8090})"
fi

echo "===== 3. generate the RSA login key pair ====="
if [[ -f config/rsa.env ]]; then
  echo "config/rsa.env already exists, skipping"
else
  openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:2048 -out config/rsa.priv.pem
  openssl pkey -in config/rsa.priv.pem -pubout -out config/rsa.pub.pem
  { printf 'RSA_PUBLIC_KEY='; sed '1d;$d' config/rsa.pub.pem | tr -d "\n"; echo
    printf 'RSA_PRIVATE_KEY='; sed '1d;$d' config/rsa.priv.pem | tr -d "\n"; echo; } > config/rsa.env
  chmod 600 config/rsa.env
  rm -f config/rsa.priv.pem config/rsa.pub.pem
  echo "config/rsa.env generated (not committed)"
fi

echo "===== 4. start the backend ====="
chmod +x lab-deploy.sh
./lab-deploy.sh start

echo "===== 5. backend status ====="
./lab-deploy.sh status
PORT="${SERVER_PORT:-8090}"
echo "===== public-key endpoint probe ====="
curl -s "http://127.0.0.1:$PORT/api/auth/public-key" | head -c 120
echo
