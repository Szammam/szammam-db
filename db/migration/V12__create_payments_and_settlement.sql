-- V12: payments & settlement - payment attempts, refunds, vendor payouts, commission per order (ERD v0, module 6).
-- None of these rows are ever deleted (enforced for the backend role at the end of this file).

CREATE TYPE refund_status AS ENUM ('requested', 'approved', 'processed', 'rejected');
CREATE TYPE payout_status AS ENUM ('pending', 'processing', 'paid', 'failed');

-- ---------------------------------------------------------------------------
-- payments
-- ---------------------------------------------------------------------------
CREATE TABLE payments (
    id                  uuid           PRIMARY KEY DEFAULT uuidv7(),
    order_id            uuid           NOT NULL,
    method              payment_method NOT NULL,
    amount              numeric(10,2)  NOT NULL,
    currency            currency_code  NOT NULL DEFAULT 'PLN',
    status              payment_status NOT NULL DEFAULT 'pending',
    provider            varchar(30),                 -- NULL for cash and card on pickup
    provider_payment_id varchar(100),                -- the provider's id; NULL until the provider returns it
    paid_at             timestamptz,
    failure_reason      varchar(255),
    created_at          timestamptz    NOT NULL DEFAULT now(),
    updated_at          timestamptz    NOT NULL DEFAULT now(),
    CONSTRAINT payments_order_fk               FOREIGN KEY (order_id) REFERENCES orders (id),
    CONSTRAINT payments_provider_payment_id_uq UNIQUE (provider_payment_id),
    CONSTRAINT payments_amount_chk             CHECK (amount >= 0),
    CONSTRAINT payments_paid_at_chk            CHECK (status <> 'paid' OR paid_at IS NOT NULL)
);

CREATE INDEX payments_order_id_idx ON payments (order_id);

CREATE TRIGGER payments_set_updated_at BEFORE UPDATE ON payments
    FOR EACH ROW EXECUTE FUNCTION set_updated_at();

COMMENT ON TABLE payments IS 'Payment attempts for an order (several per order if one fails). Never deleted.';

-- ---------------------------------------------------------------------------
-- refunds
-- ---------------------------------------------------------------------------
CREATE TABLE refunds (
    id                 uuid          PRIMARY KEY DEFAULT uuidv7(),
    payment_id         uuid          NOT NULL,
    amount             numeric(10,2) NOT NULL,       -- in the payment's currency
    reason             varchar(255)  NOT NULL,
    status             refund_status NOT NULL DEFAULT 'requested',
    provider_refund_id varchar(100),
    requested_by       uuid,                         -- NULL = system, or the user was deleted
    processed_at       timestamptz,
    created_at         timestamptz   NOT NULL DEFAULT now(),
    updated_at         timestamptz   NOT NULL DEFAULT now(),
    CONSTRAINT refunds_payment_fk      FOREIGN KEY (payment_id)   REFERENCES payments (id),
    CONSTRAINT refunds_requested_by_fk FOREIGN KEY (requested_by) REFERENCES users (id) ON DELETE SET NULL,
    CONSTRAINT refunds_amount_chk      CHECK (amount > 0),
    CONSTRAINT refunds_reason_chk      CHECK (btrim(reason) <> ''),
    CONSTRAINT refunds_processed_chk   CHECK (status <> 'processed' OR processed_at IS NOT NULL)
);

CREATE INDEX refunds_payment_id_idx   ON refunds (payment_id);
CREATE INDEX refunds_requested_by_idx ON refunds (requested_by);

CREATE TRIGGER refunds_set_updated_at BEFORE UPDATE ON refunds
    FOR EACH ROW EXECUTE FUNCTION set_updated_at();

COMMENT ON TABLE refunds IS 'Full or partial refunds of a payment. Never deleted.';

-- ---------------------------------------------------------------------------
-- payouts
-- ---------------------------------------------------------------------------
CREATE TABLE payouts (
    id                uuid          PRIMARY KEY DEFAULT uuidv7(),
    vendor_id         uuid          NOT NULL,
    period_start      date          NOT NULL,
    period_end        date          NOT NULL,        -- inclusive
    gross_amount      numeric(12,2) NOT NULL,        -- order totals in the period
    commission_amount numeric(12,2) NOT NULL,        -- platform commission in the period
    cash_collected    numeric(12,2) NOT NULL,        -- paid to the vendor directly (cash / card on pickup)
    net_amount        numeric(12,2) NOT NULL,        -- transferred to the vendor; negative = the vendor owes the platform
    status            payout_status NOT NULL DEFAULT 'pending',
    bank_reference    varchar(100),
    paid_at           timestamptz,
    created_at        timestamptz   NOT NULL DEFAULT now(),
    updated_at        timestamptz   NOT NULL DEFAULT now(),
    CONSTRAINT payouts_vendor_fk       FOREIGN KEY (vendor_id) REFERENCES vendors (id),
    -- Target of the composite FK from commissions.
    CONSTRAINT payouts_vendor_id_id_uq UNIQUE (vendor_id, id),
    CONSTRAINT payouts_vendor_period_uq UNIQUE (vendor_id, period_start),
    CONSTRAINT payouts_period_chk      CHECK (period_end >= period_start),
    CONSTRAINT payouts_amounts_chk     CHECK (gross_amount >= 0 AND commission_amount >= 0 AND cash_collected >= 0),
    CONSTRAINT payouts_paid_at_chk     CHECK (status <> 'paid' OR paid_at IS NOT NULL)
);

CREATE TRIGGER payouts_set_updated_at BEFORE UPDATE ON payouts
    FOR EACH ROW EXECUTE FUNCTION set_updated_at();

COMMENT ON TABLE  payouts IS 'Periodic settlement with a vendor. Never deleted.';
COMMENT ON COLUMN payouts.net_amount IS 'Amount transferred to the vendor. Negative when cash collected exceeds what the platform owes.';

-- ---------------------------------------------------------------------------
-- commissions
-- ---------------------------------------------------------------------------
CREATE TABLE commissions (
    id          uuid          PRIMARY KEY DEFAULT uuidv7(),
    order_id    uuid          NOT NULL,
    vendor_id   uuid          NOT NULL,
    payout_id   uuid,                                -- NULL = not settled yet
    rate        numeric(5,2)  NOT NULL,              -- copy of vendors.commission_rate at order time
    base_amount numeric(10,2) NOT NULL,
    amount      numeric(10,2) NOT NULL,
    created_at  timestamptz   NOT NULL DEFAULT now(),
    updated_at  timestamptz   NOT NULL DEFAULT now(),
    -- Composite FKs: the order and the payout belong to the same vendor.
    CONSTRAINT commissions_order_fk    FOREIGN KEY (vendor_id, order_id)  REFERENCES orders (vendor_id, id),
    CONSTRAINT commissions_payout_fk   FOREIGN KEY (vendor_id, payout_id) REFERENCES payouts (vendor_id, id),
    CONSTRAINT commissions_vendor_fk   FOREIGN KEY (vendor_id) REFERENCES vendors (id),
    CONSTRAINT commissions_order_id_uq UNIQUE (order_id),
    CONSTRAINT commissions_rate_chk    CHECK (rate BETWEEN 0 AND 100),
    CONSTRAINT commissions_amounts_chk CHECK (base_amount >= 0 AND amount >= 0)
);

CREATE INDEX commissions_vendor_id_idx ON commissions (vendor_id);
CREATE INDEX commissions_payout_id_idx ON commissions (payout_id);

CREATE TRIGGER commissions_set_updated_at BEFORE UPDATE ON commissions
    FOR EACH ROW EXECUTE FUNCTION set_updated_at();

COMMENT ON TABLE commissions IS 'Platform commission per order; linked to a payout once settled. Never deleted.';

-- ---------------------------------------------------------------------------
-- Privileges
-- ---------------------------------------------------------------------------
REVOKE DELETE ON payments, refunds, payouts, commissions FROM szammam_app;
