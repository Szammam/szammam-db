-- V1: identity core - users, roles and the user-role relation (ERD v0, module 1).
-- Also creates the shared objects these tables need. Later migrations reuse them.
-- Runs as szammam_owner in schema "app" (Flyway: schemas=app, defaultSchema=app).

-- ---------------------------------------------------------------------------
-- Shared objects
-- ---------------------------------------------------------------------------

-- Phone numbers are stored in E.164 only (+48500000001). The backend normalises input before saving.
CREATE DOMAIN phone_e164 AS varchar(20)
    CONSTRAINT phone_e164_format_chk CHECK (VALUE ~ '^\+[1-9][0-9]{6,14}$');

CREATE TYPE user_status AS ENUM ('pending', 'active', 'blocked');

-- Keeps updated_at correct no matter which client writes the row.
CREATE FUNCTION set_updated_at() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
    NEW.updated_at := now();
    RETURN NEW;
END;
$$;

-- ---------------------------------------------------------------------------
-- users
-- ---------------------------------------------------------------------------
CREATE TABLE users (
    id                uuid         PRIMARY KEY DEFAULT uuidv7(),
    full_name         varchar(120) NOT NULL,
    email             varchar(255),
    phone_number      phone_e164   NOT NULL,
    phone_verified_at timestamptz,
    password_hash     varchar(255),               -- web-panel users only (admin, vendor)
    status            user_status  NOT NULL DEFAULT 'pending',
    locale            varchar(5)   NOT NULL DEFAULT 'pl',
    last_login_at     timestamptz,
    created_at        timestamptz  NOT NULL DEFAULT now(),
    updated_at        timestamptz  NOT NULL DEFAULT now(),
    deleted_at        timestamptz,
    CONSTRAINT users_email_format_chk  CHECK (email ~ '^[^@\s]+@[^@\s]+$'),
    CONSTRAINT users_locale_format_chk CHECK (locale ~ '^[a-z]{2}(-[A-Z]{2})?$'),
    CONSTRAINT users_full_name_chk     CHECK (btrim(full_name) <> '')
);

-- Unique among live accounts only: a soft-deleted user does not block re-registration.
-- E-mail is compared case-insensitively; query with lower(email) = lower($1) AND deleted_at IS NULL.
CREATE UNIQUE INDEX users_phone_number_live_uq ON users (phone_number) WHERE deleted_at IS NULL;
CREATE UNIQUE INDEX users_email_live_uq        ON users (lower(email)) WHERE deleted_at IS NULL;

CREATE TRIGGER users_set_updated_at BEFORE UPDATE ON users
    FOR EACH ROW EXECUTE FUNCTION set_updated_at();

COMMENT ON TABLE  users IS 'Every person who signs in: customers, vendors, couriers, admins. Soft-deleted via deleted_at.';
COMMENT ON COLUMN users.phone_number IS 'E.164 format; unique among live (not soft-deleted) users.';

-- ---------------------------------------------------------------------------
-- roles (dictionary with fixed ids: code may rely on them)
-- ---------------------------------------------------------------------------
CREATE TABLE roles (
    id   smallint    PRIMARY KEY,
    code varchar(30) NOT NULL,
    name varchar(60) NOT NULL,
    CONSTRAINT roles_code_uq        UNIQUE (code),
    CONSTRAINT roles_code_upper_chk CHECK (code = upper(code))
);

COMMENT ON TABLE roles IS 'Permission roles. Reference data, identical in every environment.';

-- Reference data belongs in the versioned migration: every environment needs it.
INSERT INTO roles (id, code, name) VALUES
    (1, 'ADMIN',    'Administrator'),
    (2, 'VENDOR',   'Vendor'),
    (3, 'COURIER',  'Courier'),
    (4, 'CUSTOMER', 'Customer');

-- ---------------------------------------------------------------------------
-- user_roles (many-to-many)
-- ---------------------------------------------------------------------------
CREATE TABLE user_roles (
    user_id    uuid        NOT NULL,
    role_id    smallint    NOT NULL,
    granted_by uuid,                               -- NULL = granted by the system (e.g. sign-up)
    granted_at timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT user_roles_pk            PRIMARY KEY (user_id, role_id),
    CONSTRAINT user_roles_user_fk       FOREIGN KEY (user_id)    REFERENCES users (id) ON DELETE CASCADE,
    CONSTRAINT user_roles_role_fk       FOREIGN KEY (role_id)    REFERENCES roles (id),
    CONSTRAINT user_roles_granted_by_fk FOREIGN KEY (granted_by) REFERENCES users (id) ON DELETE SET NULL
);
-- PK covers lookups by user_id; this one covers "all users with role X".
CREATE INDEX user_roles_role_id_idx ON user_roles (role_id);

-- ---------------------------------------------------------------------------
-- Privileges
-- ---------------------------------------------------------------------------
-- Default privileges give the backend role DML on every new table, including Flyway's own history table.
-- The backend must never touch migration history.
REVOKE ALL ON flyway_schema_history FROM szammam_app;
-- Roles are reference data: changed only by migrations.
REVOKE INSERT, UPDATE, DELETE ON roles FROM szammam_app;
