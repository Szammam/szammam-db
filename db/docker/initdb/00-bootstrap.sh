#!/usr/bin/env bash
# Runs automatically, once, when the Docker volume is empty (first "docker compose up" or after a reset).
# Passwords come from .env through docker-compose.yml.
set -euo pipefail

psql -v ON_ERROR_STOP=1 \
     --username "$POSTGRES_USER" --dbname postgres \
     -v owner_password="$SZAMMAM_OWNER_PASSWORD" \
     -v app_password="$SZAMMAM_APP_PASSWORD" \
     -f /bootstrap/bootstrap.sql
