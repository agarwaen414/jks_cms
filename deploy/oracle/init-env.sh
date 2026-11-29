#!/usr/bin/env bash
# Writes deploy/oracle/.env with fresh secrets. Run once on the VM; refuses to overwrite.
#   ./init-env.sh cms.example.com you@example.com
set -euo pipefail
cd "$(dirname "$0")"

if [ -e .env ]; then
  echo ".env already exists; not overwriting (it holds your database password and secrets)." >&2
  exit 1
fi
if [ $# -lt 2 ]; then
  echo "usage: $0 <domain[,domain2,...]> <email for Let's Encrypt>" >&2
  exit 1
fi

pg_password=$(openssl rand -hex 24)

umask 077
cat > .env <<EOF
CMS_DOMAINS=$1
ACME_EMAIL=$2

POSTGRES_PASSWORD=$pg_password
DATABASE_URL=ecto://mishka:$pg_password@db/mishka_cms
DATABASE_SSL=false

SECRET_KEY_BASE=$(openssl rand -base64 64 | tr -d '\n')
TOKEN_SIGNING_SECRET=$(openssl rand -base64 32 | tr -d '\n')
SESSION_SIGNING_SALT=$(openssl rand -hex 16)
CODE_SIGNING_KEY=$(openssl rand -base64 32 | tr -d '\n')

# Needed once, to open /install?token=... and create the master user.
MISHKA_SETUP_TOKEN=$(openssl rand -hex 16)
EOF

echo "Wrote $(pwd)/.env. Back it up somewhere safe (a password manager)."
