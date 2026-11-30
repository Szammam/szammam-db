-- V5: append-only audit trail: who changed what, with old and new values (ERD v0, module 8).

CREATE TABLE audit_logs (
    id            bigint      GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    actor_user_id uuid,                              -- NULL = system (bootstrap, scheduled job)
    action        varchar(50) NOT NULL,              -- e.g. 'update', 'grant_role'
    entity_type   varchar(50) NOT NULL,              -- table name, e.g. 'users'
    entity_id     varchar(40) NOT NULL,              -- text on purpose: fits uuid, smallint and bigint keys
    old_values    jsonb,
    new_values    jsonb,
    ip_address    inet,
    user_agent    varchar(255),
    created_at    timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT audit_logs_actor_fk FOREIGN KEY (actor_user_id) REFERENCES users (id) ON DELETE SET NULL
);

CREATE INDEX audit_logs_entity_idx ON audit_logs (entity_type, entity_id, created_at DESC);
CREATE INDEX audit_logs_actor_idx  ON audit_logs (actor_user_id, created_at DESC);

COMMENT ON TABLE audit_logs IS 'Append-only audit trail. The only table with a polymorphic reference (entity_type + entity_id).';

-- Append-only for the backend.
REVOKE UPDATE, DELETE ON audit_logs FROM szammam_app;
