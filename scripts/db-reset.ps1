# Windows PowerShell version of db-reset.sh.
# Rebuilds the local database from scratch: drops the volume, re-creates roles and schema,
# applies all migrations and the dev seed.
$ErrorActionPreference = 'Stop'
Set-Location (Join-Path $PSScriptRoot '..')

if (-not (Test-Path '.env')) { Write-Error 'Missing .env - run: Copy-Item .env.example .env' }

docker compose --profile gui --profile tools down --volumes --remove-orphans
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
docker compose run --rm flyway migrate
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
docker compose run --rm flyway info
