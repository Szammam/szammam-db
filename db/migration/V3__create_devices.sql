-- V3: mobile and web installs of a user, with their push tokens (ERD v0, module 1).

CREATE TYPE device_platform AS ENUM ('android', 'ios', 'web');

CREATE TABLE devices (
    id           uuid            PRIMARY KEY DEFAULT uuidv7(),
    user_id      uuid            NOT NULL,
    platform     device_platform NOT NULL,
    push_token   varchar(255),                      -- NULL = push not allowed or not registered yet
    app_version  varchar(20),
    last_seen_at timestamptz,
    created_at   timestamptz     NOT NULL DEFAULT now(),
    updated_at   timestamptz     NOT NULL DEFAULT now(),
    CONSTRAINT devices_user_fk       FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE,
    CONSTRAINT devices_push_token_uq UNIQUE (push_token)
);

CREATE INDEX devices_user_id_idx ON devices (user_id);

CREATE TRIGGER devices_set_updated_at BEFORE UPDATE ON devices
    FOR EACH ROW EXECUTE FUNCTION set_updated_at();

COMMENT ON TABLE devices IS 'App installs of a user. A push token identifies one physical install.';
