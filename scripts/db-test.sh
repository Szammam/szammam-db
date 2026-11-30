#!/usr/bin/env bash
# Runs the smoke test inside the running container, as the application role. Rolls back; leaves no data.
set -euo pipefail
cd "$(dirname "$0")/.."
docker compose exec -T db psql -U szammam_app -d szammam -v ON_ERROR_STOP=1 -f - < db/tests/smoke_test.sql
