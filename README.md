# Szammam database

PostgreSQL 18 schema managed with Flyway. Local development runs in Docker.

- Conventions for tables and migrations: [docs/database-conventions.md](docs/database-conventions.md)
- Migrations: `db/migration` (every environment)
- Dev seed data: `db/seed/dev` (local dev and CI only)

## Quick start

Requirements: Docker Desktop (or Docker Engine with the Compose plugin). Nothing else: PostgreSQL and Flyway run in containers.

```bash
cp .env.example .env                     # Windows PowerShell: Copy-Item .env.example .env
docker compose run --rm flyway migrate   # starts PostgreSQL, waits until ready, applies migrations + dev seed
```

The database is now on **localhost:5433**, database `szammam`.

| Who | User | Password (from `.env`) | Use for |
| --- | --- | --- | --- |
| Backend | `szammam_app` | `SZAMMAM_APP_PASSWORD` | the application, browsing data |
| Migrations | `szammam_owner` | `SZAMMAM_OWNER_PASSWORD` | Flyway only |
| Emergencies | `postgres` | `POSTGRES_PASSWORD` | local superuser |

Backend connection string: `jdbc:postgresql://localhost:5433/szammam`, user `szammam_app`.
In a desktop pgAdmin or DBeaver: host `localhost`, port `5433`, database `szammam`.

## pgAdmin in the browser (optional)

```bash
docker compose --profile gui up -d
```

Open **http://localhost:5050**. No login is needed. In the tree on the left, open **Szammam local**. Two connections are already registered, with passwords taken from `.env`:

| Connection | Use it for |
| --- | --- |
| **Szammam (app) - browse data** (green) | Browsing and editing rows, running queries. Use this one by default. |
| **Szammam (owner) - inspect only** (orange) | Viewing table definitions and `flyway_schema_history`. Never change the schema here: write a migration. |

Useful views:

- **Data:** `szammam` > Schemas > `app` > Tables, then right-click a table > **View/Edit Data**.
- **Diagram of the live schema:** right-click the `szammam` database > **ERD For Database**. Compare it with the ERD in draw.io after each migration.
- **SQL:** **Tools > Query Tool**.
- **psql:** **Tools > PSQL Tool**. It uses the container's own psql, so nothing has to be installed on your computer.

pgAdmin keeps its settings in the `pgadmin-data` volume, which `db-reset` also deletes. To stop only pgAdmin: `docker compose --profile gui stop pgadmin`.

pgAdmin runs without a login, so its port is bound to `127.0.0.1`: only your own computer can open it. Do not change that binding or use this setup on a shared server.

## Everyday commands

| Task | Command |
| --- | --- |
| Start the database | `docker compose up -d` |
| Stop it (data is kept) | `docker compose stop` |
| Apply new migrations | `docker compose run --rm flyway migrate` |
| What is applied / pending | `docker compose run --rm flyway info` |
| Check files against applied checksums | `docker compose run --rm flyway validate` |
| **Rebuild from scratch: empty DB + all migrations + seed** | `scripts/db-reset.sh` (Windows: `scripts\db-reset.ps1`) |
| Smoke test | `scripts/db-test.sh` |
| psql shell inside the container | `docker compose exec db psql -U szammam_app -d szammam` |
| Database logs | `docker compose logs -f db` |
| Start database + pgAdmin | `docker compose --profile gui up -d`, then open http://localhost:5050 |

`db-reset` deletes all local data. Every developer gets byte-identical data after a reset.

## Adding a migration

1. Read [the conventions](docs/database-conventions.md), section 5.
2. Create `db/migration/V<next number>__<verb>_<what>.sql`.
3. Run `docker compose run --rm flyway migrate`, then `scripts/db-test.sh`.
4. If the new table needs sample data, extend `db/seed/dev/R__dev_seed.sql`. Flyway re-applies it automatically because its checksum changed.
5. Open a PR. CI rebuilds an empty database and runs everything again.

## Dev seed data

`db/seed/dev/R__dev_seed.sql` creates 9 users with fixed ids covering the Sprint 0 scenarios, plus sample data for every tier-2 table:

| Id ends in | Name | Roles | State | Scenario |
| --- | --- | --- | --- | --- |
| `...0101` | Anna Admin | ADMIN | active | admin panel |
| `...0102` | Wiktor Vendor | VENDOR, CUSTOMER | active | vendor panel; user with two roles |
| `...0103` | Kamil Kurier | COURIER | active | courier app |
| `...0104` | Celina Klientka | CUSTOMER | active | standard customer |
| `...0105` | Emma English | CUSTOMER | active | locale `en` |
| `...0106` | Piotr Pending | CUSTOMER | pending, phone not verified | sign-up / OTP verification |
| `...0107` | Bartek Blocked | CUSTOMER | blocked | blocked user cannot sign in |
| `...0108` | Dorota Deleted | CUSTOMER | soft-deleted | re-registration with a used number |
| `...0109` | Olga Owner | OWNER | active | platform owner in the partners panel: `owner@example.com` or `+48500000109`, password `OwnerDev-2026!` |

On top of the users, the seed has one complete vendor flow (ids follow `00000000-0000-7000-8000-00000000TTNN`, table codes are listed at the top of the seed file):

| What | Rows |
| --- | --- |
| Vendor | **Wiktor's Burger Truck** (owned by Wiktor, approved by Anna): 2 locations, truck + bike, Mon-Sat schedule, courier Kamil |
| Menu | 2 categories, 4 items (one soft-deleted), allergens per item, stock for 12 Jan, a lunch offer |
| Customer profile | Celina: home + work address, weekday lunch availability, milk allergy; food preferences for Celina and Emma |
| Order `SZ-260112-0001` | Celina, delivery, BLIK, completed: status history, delivery by Kamil, payment, commission, payout |
| Order `SZ-260112-0002` | Emma, pickup with the lunch offer, card on pickup, ready: pickup code |
| Other | Emma's open cart, 2 push notifications, 8 sample food types |

The 14 EU allergens are reference data in `V8`, so every environment gets them; food types are admin-managed and only seeded in dev.

Phones are `+48500000101` to `+48500000109`; e-mails are on `example.com`. There are no tokens in the seed, and the only password is the owner's dev password above (stored as a bcrypt hash). It exists only in dev and CI; never reuse it elsewhere. **Stub the SMS provider in dev**: the phone numbers have a real format.

The seed loads only locally and in CI. Other environments configure Flyway with `db/migration` alone.

## CI

`.github/workflows/database.yml` runs on every PR that touches `db/`:

1. starts an empty PostgreSQL 18 service container
2. runs `db/bootstrap/bootstrap.sql` (roles, database, schema)
3. `flyway migrate`, then `migrate` again and checks that nothing was applied
4. `flyway validate` and `flyway info`
5. the smoke test as `szammam_app`

On another CI system (GitLab, Azure DevOps, Jenkins), repeat the same five steps: a `postgres:18` service, `psql` for bootstrap, `db/ci/flyway.sh` for Flyway.

## How it fits together

- `docker-compose.yml`: `db` (PostgreSQL 18), `flyway` (run on demand) and `pgadmin` (profile `gui`, optional).
- `db/pgadmin/servers.json`: the connections pgAdmin registers on start. Passwords are not in it; Compose writes them from `.env` into a pgpass file inside the container.
- `db/docker/initdb/00-bootstrap.sh` runs **only when the volume is empty**. It executes `db/bootstrap/bootstrap.sql`, which creates the roles, the database, schema `app` and default privileges.
- Flyway connects as `szammam_owner` and records history in `app.flyway_schema_history`.
- Shared and production servers: a DBA runs `bootstrap.sql` once with real passwords from the secret store. The deployment pipeline runs Flyway with `db/migration` only.

## Troubleshooting

| Symptom | Cause | Fix |
| --- | --- | --- |
| `required variable POSTGRES_PASSWORD is missing` | No `.env` | `cp .env.example .env` |
| `Bind for 0.0.0.0:5433 failed: port is already allocated` | Port in use | Change `DB_PORT` in `.env`, then `docker compose up -d` |
| `dependency failed to start: container szammam-db-1 is unhealthy` | Bootstrap failed on first start | `docker compose logs db`, fix the cause, then `scripts/db-reset.sh` |
| `password authentication failed for user "szammam_owner"` | `.env` passwords changed after the volume was created (init runs only once) | `scripts/db-reset.sh` |
| Error mounting `/var/lib/postgresql/data` | An old compose file or volume from PostgreSQL 17 | PostgreSQL 18 images use `/var/lib/postgresql`. Use this compose file and reset |
| `Validate failed: Migration checksum mismatch for migration version N` | An applied versioned migration was edited | Revert the edit and put the change in a new migration. Locally, if the file was never merged: `scripts/db-reset.sh` |
| `Found more than one migration with version N` | Two branches picked the same number | Renumber your (unmerged) migration |
| `Detected applied migration not resolved locally` | Your branch lacks a migration your local DB already has | Pull `main`, or `scripts/db-reset.sh` |
| `Found non-empty schema(s) "app" but no schema history table` | Tables were created by hand | `scripts/db-reset.sh` |
| `permission denied for table ...` as `szammam_app` | Table created by a role other than `szammam_owner`, or a deliberate `REVOKE` | Create objects only via Flyway; check the conventions, section 4 |
| `service "pgadmin" refers to undefined config` or `configs.content` not allowed | Docker Compose older than 2.23.1 | Update Docker Desktop |
| http://localhost:5050 does not open | pgAdmin not started, or still starting (first start takes about 20 s) | `docker compose --profile gui up -d`, then `docker compose logs -f pgadmin` |
| pgAdmin asks for a password | `.env` passwords changed after pgAdmin started, or your pgAdmin version ignores `PGPASS_FILE` | `docker compose --profile gui up -d --force-recreate pgadmin`. If it still asks, type the password from `.env` once and tick **Save password** |
| Warnings `uid/gid/mode is not supported outside Swarm mode` | Older compose file | Use the current `docker-compose.yml`; these keys were removed |
| The two Szammam connections are missing | `db/pgadmin/servers.json` not mounted (wrong working directory) | Run compose commands from the repository root |
| `function uuidv7() does not exist` | Server older than PostgreSQL 18 | Use the `postgres:18` image |
| Shell script fails with `\r: command not found` | Windows line endings | `.gitattributes` forces LF; commit your work, then `git add --renormalize .` and commit again |

Health check by hand:

```bash
docker compose ps                              # db should be "healthy"
docker compose exec db pg_isready -h localhost
docker compose run --rm flyway info            # every migration "Success"
```
