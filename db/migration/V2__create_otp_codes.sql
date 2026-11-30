-- V2: SMS one-time codes for sign-in, phone verification, phone change and e-mail change (ERD v0, module 1).

CREATE TYPE otp_purpose AS ENUM ('login', 'phone_verification', 'phone_change', 'email_change');

CREATE TABLE otp_codes (
    id           uuid         PRIMARY KEY DEFAULT uuidv7(),
    user_id      uuid,                              -- NULL = sign-in of a phone with no account yet (sign-up)
    phone_number phone_e164   NOT NULL,             -- where the code was sent
    code_hash    varchar(255) NOT NULL,             -- bcrypt hash; the code itself is never stored
    purpose      otp_purpose  NOT NULL,
    attempts     smallint     NOT NULL DEFAULT 0,
    expires_at   timestamptz  NOT NULL,
    used_at      timestamptz,                       -- NULL = not used yet
    created_at   timestamptz  NOT NULL DEFAULT now(),
    updated_at   timestamptz  NOT NULL DEFAULT now(),
    CONSTRAINT otp_codes_user_fk      FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE,
    CONSTRAINT otp_codes_attempts_chk CHECK (attempts >= 0),
    CONSTRAINT otp_codes_expiry_chk   CHECK (expires_at > created_at)
);

CREATE INDEX otp_codes_user_id_idx ON otp_codes (user_id);
-- Hot query: the latest unused code for a phone and purpose.
CREATE INDEX otp_codes_pending_idx ON otp_codes (phone_number, purpose, created_at DESC) WHERE used_at IS NULL;

CREATE TRIGGER otp_codes_set_updated_at BEFORE UPDATE ON otp_codes
    FOR EACH ROW EXECUTE FUNCTION set_updated_at();

COMMENT ON TABLE  otp_codes IS 'SMS one-time codes. Only a hash of the code is stored.';
COMMENT ON COLUMN otp_codes.user_id IS 'NULL when a phone with no account signs in: the account is created on success.';
