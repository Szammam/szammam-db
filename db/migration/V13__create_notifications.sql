-- V13: notifications - push, SMS, e-mail and in-app messages sent to a user (ERD v0, module 8).

CREATE TYPE notification_channel AS ENUM ('push', 'sms', 'email', 'in_app');

CREATE TABLE notifications (
    id         uuid                 PRIMARY KEY DEFAULT uuidv7(),
    user_id    uuid                 NOT NULL,
    order_id   uuid,                                 -- NULL = not about an order
    type       varchar(50)          NOT NULL,        -- e.g. 'order_ready', 'order_delivered'
    channel    notification_channel NOT NULL,
    title      varchar(150)         NOT NULL,
    body       text                 NOT NULL,
    data       jsonb,                                -- payload for the app (deep link etc.); never filtered on
    sent_at    timestamptz,                          -- NULL = queued, not sent yet
    read_at    timestamptz,                          -- NULL = unread
    created_at timestamptz          NOT NULL DEFAULT now(),
    CONSTRAINT notifications_user_fk  FOREIGN KEY (user_id)  REFERENCES users (id) ON DELETE CASCADE,
    CONSTRAINT notifications_order_fk FOREIGN KEY (order_id) REFERENCES orders (id)
);

CREATE INDEX notifications_user_created_idx ON notifications (user_id, created_at DESC);
CREATE INDEX notifications_unread_idx       ON notifications (user_id) WHERE read_at IS NULL;
CREATE INDEX notifications_order_id_idx     ON notifications (order_id);

COMMENT ON TABLE notifications IS 'Messages sent to a user. Content is immutable; only sent_at and read_at are set later.';
