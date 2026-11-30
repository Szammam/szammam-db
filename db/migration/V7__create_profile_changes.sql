-- V7: changes of a user's own name or e-mail that wait for confirmation (access matrix: VENDOR name by e-mail
-- link; VENDOR and customer e-mail by e-mail link or SMS code; ADMIN e-mail by OWNER approval).

CREATE TYPE profile_field_type    AS ENUM ('full_name', 'email');
CREATE TYPE confirmation_type     AS ENUM ('email_link', 'sms_otp', 'owner_approval');
CREATE TYPE profile_change_status AS ENUM ('pending', 'confirmed', 'rejected', 'superseded');

CREATE TABLE profile_changes (
    id           uuid                  PRIMARY KEY DEFAULT uuidv7(),
    user_id      uuid                  NOT NULL,
    field        profile_field_type    NOT NULL,
    new_value    varchar(255)          NOT NULL,
    confirmation confirmation_type     NOT NULL,
    token_hash   varchar(64),                        -- SHA-256 (hex) of the e-mailed link token; email_link only
    status       profile_change_status NOT NULL DEFAULT 'pending',
    expires_at   timestamptz           NOT NULL,
    decided_at   timestamptz,                        -- NULL while pending
    decided_by   uuid,                               -- who confirmed or rejected; NULL while pending or if deleted
    created_at   timestamptz           NOT NULL DEFAULT now(),
    updated_at   timestamptz           NOT NULL DEFAULT now(),
    CONSTRAINT profile_changes_user_fk       FOREIGN KEY (user_id)    REFERENCES users (id) ON DELETE CASCADE,
    CONSTRAINT profile_changes_decided_by_fk FOREIGN KEY (decided_by) REFERENCES users (id) ON DELETE SET NULL,
    CONSTRAINT profile_changes_token_hash_uq UNIQUE (token_hash),
    CONSTRAINT profile_changes_new_value_chk CHECK (btrim(new_value) <> ''),
    CONSTRAINT profile_changes_email_chk     CHECK (field <> 'email' OR new_value ~ '^[^@\s]+@[^@\s]+$'),
    CONSTRAINT profile_changes_token_chk     CHECK ((confirmation = 'email_link') = (token_hash IS NOT NULL)),
    CONSTRAINT profile_changes_expiry_chk    CHECK (expires_at > created_at),
    CONSTRAINT profile_changes_decision_chk  CHECK ((status = 'pending') = (decided_at IS NULL))
);

-- At most one open change per user and field: a new request supersedes the previous one.
CREATE UNIQUE INDEX profile_changes_pending_uq ON profile_changes (user_id, field) WHERE status = 'pending';
CREATE INDEX profile_changes_user_id_idx    ON profile_changes (user_id);
CREATE INDEX profile_changes_decided_by_idx ON profile_changes (decided_by);

CREATE TRIGGER profile_changes_set_updated_at BEFORE UPDATE ON profile_changes
    FOR EACH ROW EXECUTE FUNCTION set_updated_at();

COMMENT ON TABLE  profile_changes IS 'Own name / e-mail changes waiting for confirmation by e-mail link, SMS code or OWNER approval.';
COMMENT ON COLUMN profile_changes.token_hash IS 'Only for email_link: SHA-256 of the token sent in the confirmation link.';
