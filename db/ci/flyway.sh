#!/usr/bin/env bash
# Runs Flyway in Docker against the CI service database on localhost:5432.
# Usage: db/ci/flyway.sh <migrate|validate|info|...>
set -euo pipefail
cd "$(dirname "$0")/../.."

docker run --rm --network host \
  -v "$PWD/db/migration:/flyway/sql/migration:ro" \
  -v "$PWD/db/seed/dev:/flyway/sql/seed:ro" \
  -e FLYWAY_URL="jdbc:postgresql://localhost:${PGPORT:-5432}/szammam" \
  -e FLYWAY_USER=szammam_owner \
  -e FLYWAY_PASSWORD="${OWNER_PASSWORD:?OWNER_PASSWORD not set}" \
  -e FLYWAY_SCHEMAS=app \
  -e FLYWAY_DEFAULT_SCHEMA=app \
  -e FLYWAY_LOCATIONS="filesystem:/flyway/sql/migration,filesystem:/flyway/sql/seed" \
  -e FLYWAY_CLEAN_DISABLED=true \
  "${FLYWAY_IMAGE:-flyway/flyway:12}" "$@"
