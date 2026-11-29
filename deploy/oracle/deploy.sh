#!/usr/bin/env bash
# Pull the latest commit, rebuild the image on the VM, restart (the migrate service runs first). Run on the VM.
set -euo pipefail
cd "$(dirname "$0")"

git -C ../.. pull --ff-only
docker compose build app
docker compose up -d --remove-orphans
docker image prune -f >/dev/null
docker compose ps
