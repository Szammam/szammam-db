-- V4: sessions (refresh tokens), one per sign-in, bound to the API surface that issued them.

-- Which API surface a session belongs to. A token is only accepted by the surface that issued it,
-- so an SMS sign-in on mobile can never be exchanged for a password-protected partners-panel session.
CREATE TYPE client_type AS ENUM ('partners', 'mobile', 'landing');

CREATE TABLE refresh_tokens (
    id          uuid         PRIMARY KEY DEFAULT uuidv7(),
    user_id     uuid         NOT NULL,
    device_id   uuid,                               -- NULL = web session, or mobile without a registered device
    client_type client_type  NOT NULL,
    token_hash  varchar(64)  NOT NULL,              -- SHA-256 (hex) of the token; the token itself is never stored
    expires_at  timestamptz  NOT NULL,
    revoked_at  timestamptz,                        -- NULL = not revoked
    created_at  timestamptz  NOT NULL DEFAULT now(),
    updated_at  timestamptz  NOT NULL DEFAULT now(),
    CONSTRAINT refresh_tokens_user_fk       FOREIGN KEY (user_id)   REFERENCES users (id)   ON DELETE CASCADE,
    CONSTRAINT refresh_tokens_device_fk     FOREIGN KEY (device_id) REFERENCES devices (id) ON DELETE CASCADE,
    CONSTRAINT refresh_tokens_token_hash_uq UNIQUE (token_hash),
    CONSTRAINT refresh_tokens_expiry_chk    CHECK (expires_at > created_at)
);

CREATE INDEX refresh_tokens_user_id_idx   ON refresh_tokens (user_id);
CREATE INDEX refresh_tokens_device_id_idx ON refresh_tokens (device_id);

CREATE TRIGGER refresh_tokens_set_updated_at BEFORE UPDATE ON refresh_tokens
    FOR EACH ROW EXECUTE FUNCTION set_updated_at();

COMMENT ON TABLE  refresh_tokens IS 'Sessions. Rotated on every refresh; reuse of a revoked token revokes all sessions of the user.';
COMMENT ON COLUMN refresh_tokens.client_type IS 'API surface that issued the token; only that surface accepts it.';
