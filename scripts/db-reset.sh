#!/usr/bin/env bash
# Rebuilds the local database from scratch: drops the volume, re-creates roles and schema,
# applies all migrations and the dev seed. Same result on every machine.
set -euo pipefail
cd "$(dirname "$0")/.."

[ -f .env ] || { echo "Missing .env - run: cp .env.example .env"; exit 1; }

docker compose --profile gui --profile tools down --volumes --remove-orphans
docker compose run --rm flyway migrate
docker compose run --rm flyway info
echo "Local database ready: localhost, port DB_PORT from .env, database szammam"
