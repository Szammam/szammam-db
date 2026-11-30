# Database and migration conventions

Applies to every table, column, constraint and Flyway migration in this repository.
When a rule here and an older migration disagree, this document wins for new work; old migrations are never edited.

Target: **PostgreSQL 18** (built-in `uuidv7()`), schema **`app`**, migrations with **Flyway**.

## 1. Naming

| Object | Rule | Example |
| --- | --- | --- |
| All identifiers | `snake_case`, lowercase, ASCII, no quotes needed, max 63 characters | `phone_verified_at` |
| Tables | Plural noun | `users`, `menu_items` |
| Link (many-to-many) tables | `<first table singular>_<second table plural>` | `user_roles`, `menu_item_allergens` |
| Primary key column | `id` | `users.id` |
| Foreign key column | `<referenced table singular>_id`; a role-specific name when there are two FKs to one table | `user_id`, `granted_by`, `approved_by` |
| Booleans | `is_` / `has_` / verb form, never negative | `is_active`, `offers_delivery` |
| Moments | `<event>_at` (timestamptz) | `created_at`, `paid_at` |
| Calendar dates | `<name>_date` or `valid_from` / `valid_to` (date) | `stock_date` |
| Enum types | singular, `<concept>_status` / `<concept>_type` | `order_status` |
| Dictionary codes | upper-case `code` column for roles, lower-case for content dictionaries | `ADMIN`, `gluten` |

### Constraint and index names

Pattern: `<table>_<column(s) or meaning>_<suffix>`. Always name constraints explicitly; generated names differ between environments and appear in error messages and future `ALTER` statements.

| Suffix | Kind | Example |
| --- | --- | --- |
| `_pk` | primary key (composite PKs only; a column-level `PRIMARY KEY` on `id` may stay unnamed) | `user_roles_pk` |
| `_fk` | foreign key, named after the referenced concept | `user_roles_role_fk` |
| `_uq` | unique constraint or unique index | `users_phone_number_live_uq` |
| `_chk` | check constraint | `users_email_format_chk` |
| `_idx` | non-unique index | `user_roles_role_id_idx` |
| `_set_updated_at`, `_log_...` | triggers: `<table>_<what it does>` | `users_set_updated_at` |

## 2. Keys and relations

- **Entity tables:** `id uuid PRIMARY KEY DEFAULT uuidv7()`. Time-ordered UUIDs index well and are safe to expose in URLs. They reveal creation time, so anything secret (OTP, tokens, pickup codes) is stored as a hash, never as an id.
- **Dictionaries with fixed meaning in code** (`roles`): `smallint` id set explicitly in the migration.
- **Dictionaries edited by admins** (`allergens`, `food_types`): `smallint GENERATED ALWAYS AS IDENTITY` plus a unique `code`; code looks rows up by `code`, never by id.
- **Append-only logs** (`audit_logs`): `bigint GENERATED ALWAYS AS IDENTITY`.
- **Link tables:** composite primary key of the two FKs, plus an index on the second column.
- **Index every FK column** unless the left edge of an existing PK/unique index already covers it. PostgreSQL does not do this automatically.
- **"Belongs to the same vendor":** a child that has both `vendor_id` and a reference to another vendor-owned row uses a composite FK `(vendor_id, x_id) REFERENCES x (vendor_id, id)`; the parent declares `UNIQUE (vendor_id, id)`.
- **ON DELETE:** default `NO ACTION`. `CASCADE` only for rows meaningless without the parent (link tables, a user's devices). `SET NULL` only for optional "who did it" columns.
- **No polymorphic FKs** (`entity_type` + `entity_id`) except in `audit_logs`.

## 3. Columns and types

| Data | Type | Notes |
| --- | --- | --- |
| Moments in time | `timestamptz` | Stored in UTC. Never `timestamp` without time zone. |
| Opening hours | `time` | Local Warsaw wall-clock time. |
| Money | `numeric(10,2)` (+ `currency_code`) | Never `float`/`real`, never the `money` type. Add `CHECK (x >= 0)`. |
| Percentages | `numeric(5,2)` | `12.50` means 12.5 %. |
| Short text with a limit from the ERD | `varchar(n)` | |
| Long text | `text` | |
| Phone | domain `phone_e164` | `+48500000001` |
| Fixed set of states used in code | native `ENUM` type | Adding a value later: `ALTER TYPE ... ADD VALUE` in its own migration. |
| Admin-managed list | dictionary table | |
| Flexible payload not filtered on | `jsonb` | Anything you filter, join or sum on is a real column. |

- `NOT NULL` on every column unless NULL has a defined meaning; document that meaning in a comment.
- Business rules the database can check (ranges, formats, totals, "A or B") are `CHECK` constraints.
- Add `COMMENT ON TABLE` for every new table, and `COMMENT ON COLUMN` where the name alone is ambiguous.

## 4. Audit columns and soft delete

- Every table: `created_at timestamptz NOT NULL DEFAULT now()`.
- Every table whose rows change: `updated_at timestamptz NOT NULL DEFAULT now()` plus the trigger
  `CREATE TRIGGER <table>_set_updated_at BEFORE UPDATE ON <table> FOR EACH ROW EXECUTE FUNCTION set_updated_at();`
- Append-only tables (history, audit, notifications) have `created_at` only.
- **Soft delete** (`deleted_at timestamptz`, NULL = live) only on: `users`, `user_locations`, `vendors`, `couriers`, `menu_items`. Everything else is either hard-deleted or never deleted.
- On soft-deleted tables, uniqueness uses partial indexes: `CREATE UNIQUE INDEX ... WHERE deleted_at IS NULL`. Queries filter `deleted_at IS NULL`.
- Orders, payments, refunds, payouts, commissions, status history and audit logs are never deleted. Enforced with `REVOKE DELETE ... FROM szammam_app`.

## 5. Flyway migrations

### Locations

| Folder | Flyway location | Used in |
| --- | --- | --- |
| `db/migration` | `filesystem:db/migration` | every environment |
| `db/seed/dev` | `filesystem:db/seed/dev` | local dev and CI only |

### File names

| Kind | Pattern | Example |
| --- | --- | --- |
| Versioned (schema change, reference data) | `V<n>__<description>.sql` | `V1__create_users_and_roles.sql` |
| Repeatable (views, functions, dev seed) | `R__<description>.sql` | `R__dev_seed.sql` |

- `<n>`: whole numbers, no padding, no dots: `V1`, `V2`, ... `V10`. Flyway sorts them numerically.
- Two underscores between version and description.
- `<description>`: lowercase `snake_case`, starts with a verb: `create_`, `add_`, `alter_`, `drop_`, `rename_`, `backfill_`, `seed_`. Name what the file does, not the ticket: `V4__add_vendor_website_url.sql`, not `V4__SZ-123.sql` (put the ticket number in the first comment line).
- **Undo (`U__`) migrations are not used.** A mistake is fixed with a new forward migration.

### Rules

1. **Never edit or rename a versioned migration once it is merged to the main branch.** Flyway stores a checksum; `validate` fails if the file changes. Fix with a new migration.
2. **One logical change per file.** A table with its indexes, constraints, trigger and comments is one change.
3. **Choose the version number when you open the PR:** the next free number on `main`. If someone merges the same number first, CI fails on the duplicate version: rebase and renumber your file (it has not run anywhere shared yet). `outOfOrder` stays off.
4. **Reference data every environment needs** (roles, allergens) goes in a versioned migration. **Dev/test data** goes in `db/seed/dev` as a repeatable migration.
5. **Repeatable migrations must be idempotent:** `CREATE OR REPLACE` for views/functions, upserts for seed rows. Flyway re-runs them whenever their content changes, after all versioned migrations.
6. **No GRANT boilerplate:** default privileges give `szammam_app` access to every new table. Write `REVOKE` only where a table is stricter (append-only, reference data).
7. **No `SET search_path` in migrations.** Flyway runs them with `defaultSchema=app`. Reference objects outside `app` with their schema name.
8. **Statements that cannot run in a transaction** (`CREATE INDEX CONCURRENTLY`, `ALTER TYPE ... ADD VALUE` followed by use of the value) go alone in their own migration. For `CONCURRENTLY`, add a script config file next to it, `V7__add_orders_index.sql.conf`, containing `executeInTransaction=false`.
9. **Changes to large, live tables:** add columns nullable or with a constant default; add constraints as `NOT VALID` then `VALIDATE` in a later migration; rename or drop columns in two releases (expand, then contract). Start such a migration with `SET lock_timeout = '5s';`.
10. **Every migration runs in CI** on an empty database, then a second `migrate` must be a no-op and `validate` must pass.

### Migration review checklist

- [ ] File name follows the pattern; version is the next free number
- [ ] Names follow section 1; every constraint named
- [ ] `NOT NULL`, checks, FK `ON DELETE` chosen deliberately
- [ ] Every FK covered by an index
- [ ] `created_at` / `updated_at` + trigger where applicable
- [ ] Soft delete only where section 4 allows, with partial unique indexes
- [ ] Privileges tightened if needed (section 4)
- [ ] `COMMENT ON TABLE` present
- [ ] Smoke test (`db/tests/smoke_test.sql`) extended with a happy path and a must-fail case
- [ ] Dev seed (`db/seed/dev/R__dev_seed.sql`) extended if the new table needs sample rows
- [ ] ERD updated
