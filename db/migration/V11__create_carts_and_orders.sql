-- V11: orders module - carts, orders with snapshots, status history, pickup codes, deliveries (ERD v0, module 5).
-- Orders and their lines are never deleted (enforced for the backend role at the end of this file).

CREATE TYPE cart_status      AS ENUM ('open', 'converted', 'abandoned');
CREATE TYPE fulfillment_type AS ENUM ('pickup', 'delivery');
CREATE TYPE order_status     AS ENUM ('pending', 'accepted', 'rejected', 'preparing', 'ready',
                                      'out_for_delivery', 'completed', 'cancelled', 'no_show');
CREATE TYPE payment_method   AS ENUM ('online_blik', 'online_card', 'online_transfer', 'cash_on_pickup', 'card_on_pickup');
CREATE TYPE payment_status   AS ENUM ('unpaid', 'pending', 'paid', 'failed', 'refunded', 'partially_refunded');
CREATE TYPE delivery_status  AS ENUM ('pending', 'assigned', 'picked_up', 'delivered', 'failed');

-- ---------------------------------------------------------------------------
-- carts
-- ---------------------------------------------------------------------------
CREATE TABLE carts (
    id         uuid        PRIMARY KEY DEFAULT uuidv7(),
    user_id    uuid        NOT NULL,
    vendor_id  uuid        NOT NULL,
    status     cart_status NOT NULL DEFAULT 'open',
    expires_at timestamptz,                          -- NULL = does not expire
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT carts_user_fk   FOREIGN KEY (user_id)   REFERENCES users (id) ON DELETE CASCADE,
    CONSTRAINT carts_vendor_fk FOREIGN KEY (vendor_id) REFERENCES vendors (id),
    -- Target of the composite FK from orders: the order has the cart's customer and vendor.
    CONSTRAINT carts_user_vendor_id_uq UNIQUE (user_id, vendor_id, id)
);

-- One open cart per customer and vendor.
CREATE UNIQUE INDEX carts_open_uq ON carts (user_id, vendor_id) WHERE status = 'open';
CREATE INDEX carts_vendor_id_idx ON carts (vendor_id);

CREATE TRIGGER carts_set_updated_at BEFORE UPDATE ON carts
    FOR EACH ROW EXECUTE FUNCTION set_updated_at();

COMMENT ON TABLE carts IS 'A customer''s cart at one vendor. Becomes "converted" when an order is placed from it.';

-- ---------------------------------------------------------------------------
-- cart_items
-- ---------------------------------------------------------------------------
CREATE TABLE cart_items (
    id           uuid         PRIMARY KEY DEFAULT uuidv7(),
    cart_id      uuid         NOT NULL,
    menu_item_id uuid         NOT NULL,
    offer_id     uuid,                               -- NULL = regular price
    quantity     integer      NOT NULL,
    note         varchar(255),
    created_at   timestamptz  NOT NULL DEFAULT now(),
    updated_at   timestamptz  NOT NULL DEFAULT now(),
    CONSTRAINT cart_items_cart_fk      FOREIGN KEY (cart_id)      REFERENCES carts (id) ON DELETE CASCADE,
    CONSTRAINT cart_items_menu_item_fk FOREIGN KEY (menu_item_id) REFERENCES menu_items (id),
    -- The offer must be for the same menu item.
    CONSTRAINT cart_items_offer_fk     FOREIGN KEY (menu_item_id, offer_id) REFERENCES offers (menu_item_id, id),
    CONSTRAINT cart_items_quantity_chk CHECK (quantity > 0)
);

CREATE INDEX cart_items_cart_id_idx      ON cart_items (cart_id);
CREATE INDEX cart_items_menu_item_id_idx ON cart_items (menu_item_id);
CREATE INDEX cart_items_offer_id_idx     ON cart_items (offer_id);

CREATE TRIGGER cart_items_set_updated_at BEFORE UPDATE ON cart_items
    FOR EACH ROW EXECUTE FUNCTION set_updated_at();

COMMENT ON TABLE cart_items IS 'Lines in a cart. Prices are not stored here: they are read live until the order is placed.';

-- ---------------------------------------------------------------------------
-- orders (never deleted)
-- ---------------------------------------------------------------------------
CREATE TABLE orders (
    id                 uuid             PRIMARY KEY DEFAULT uuidv7(),
    order_number       varchar(20)      NOT NULL,    -- human-readable number shown to customer and vendor
    user_id            uuid             NOT NULL,
    vendor_id          uuid             NOT NULL,
    cart_id            uuid,                         -- NULL = not placed from a cart
    vendor_location_id uuid,                         -- pickup point; NULL = not tied to a location
    user_location_id   uuid,                         -- delivery address; required for delivery
    fulfillment_type   fulfillment_type NOT NULL,
    status             order_status     NOT NULL DEFAULT 'pending',
    payment_method     payment_method   NOT NULL,
    payment_status     payment_status   NOT NULL DEFAULT 'unpaid',
    subtotal           numeric(10,2)    NOT NULL,    -- sum of order_items.line_total
    discount_total     numeric(10,2)    NOT NULL DEFAULT 0,
    delivery_fee       numeric(10,2)    NOT NULL DEFAULT 0,
    total              numeric(10,2)    NOT NULL,
    currency           currency_code    NOT NULL DEFAULT 'PLN',
    scheduled_for      timestamptz,                  -- NULL = as soon as possible
    customer_note      text,
    cancel_reason      varchar(255),
    placed_at          timestamptz      NOT NULL DEFAULT now(),
    accepted_at        timestamptz,
    ready_at           timestamptz,
    completed_at       timestamptz,
    cancelled_at       timestamptz,
    created_at         timestamptz      NOT NULL DEFAULT now(),
    updated_at         timestamptz      NOT NULL DEFAULT now(),
    CONSTRAINT orders_user_fk          FOREIGN KEY (user_id)   REFERENCES users (id),
    CONSTRAINT orders_vendor_fk        FOREIGN KEY (vendor_id) REFERENCES vendors (id),
    -- Composite FKs: the cart, pickup point and address belong to this customer / vendor.
    CONSTRAINT orders_cart_fk          FOREIGN KEY (user_id, vendor_id, cart_id) REFERENCES carts (user_id, vendor_id, id),
    CONSTRAINT orders_vendor_location_fk FOREIGN KEY (vendor_id, vendor_location_id)
        REFERENCES vendor_locations (vendor_id, id),
    CONSTRAINT orders_user_location_fk FOREIGN KEY (user_id, user_location_id) REFERENCES user_locations (user_id, id),
    CONSTRAINT orders_order_number_uq  UNIQUE (order_number),
    CONSTRAINT orders_cart_id_uq       UNIQUE (cart_id),
    -- Target of the composite FK from commissions.
    CONSTRAINT orders_vendor_id_id_uq  UNIQUE (vendor_id, id),
    CONSTRAINT orders_amounts_chk      CHECK (subtotal >= 0 AND discount_total >= 0 AND delivery_fee >= 0 AND total >= 0),
    CONSTRAINT orders_discount_chk     CHECK (discount_total <= subtotal),
    CONSTRAINT orders_total_chk        CHECK (total = subtotal - discount_total + delivery_fee),
    CONSTRAINT orders_delivery_address_chk CHECK (fulfillment_type = 'pickup' OR user_location_id IS NOT NULL),
    CONSTRAINT orders_pickup_fee_chk   CHECK (fulfillment_type = 'delivery' OR delivery_fee = 0),
    CONSTRAINT orders_pay_on_pickup_chk
        CHECK (payment_method NOT IN ('cash_on_pickup', 'card_on_pickup') OR fulfillment_type = 'pickup'),
    CONSTRAINT orders_completed_at_chk CHECK (status <> 'completed' OR completed_at IS NOT NULL),
    CONSTRAINT orders_cancelled_at_chk CHECK (status <> 'cancelled' OR cancelled_at IS NOT NULL)
);

CREATE INDEX orders_user_placed_idx        ON orders (user_id, placed_at DESC);
CREATE INDEX orders_vendor_placed_idx      ON orders (vendor_id, placed_at DESC);
CREATE INDEX orders_vendor_location_id_idx ON orders (vendor_location_id);
CREATE INDEX orders_user_location_id_idx   ON orders (user_location_id);

CREATE TRIGGER orders_set_updated_at BEFORE UPDATE ON orders
    FOR EACH ROW EXECUTE FUNCTION set_updated_at();

COMMENT ON TABLE  orders IS 'Placed orders with totals and status. Never deleted.';
COMMENT ON COLUMN orders.total IS 'subtotal - discount_total + delivery_fee (checked by the database).';

-- ---------------------------------------------------------------------------
-- order_items (snapshots; never deleted)
-- ---------------------------------------------------------------------------
CREATE TABLE order_items (
    id           uuid          PRIMARY KEY DEFAULT uuidv7(),
    order_id     uuid          NOT NULL,
    menu_item_id uuid          NOT NULL,
    offer_id     uuid,                               -- NULL = regular price
    item_name    varchar(120)  NOT NULL,             -- snapshot of menu_items.name
    unit_price   numeric(10,2) NOT NULL,             -- snapshot: menu price or offer price
    vat_rate     numeric(4,2)  NOT NULL,             -- snapshot of menu_items.vat_rate
    quantity     integer       NOT NULL,
    line_total   numeric(10,2) NOT NULL,
    note         varchar(255),
    created_at   timestamptz   NOT NULL DEFAULT now(),
    updated_at   timestamptz   NOT NULL DEFAULT now(),
    CONSTRAINT order_items_order_fk       FOREIGN KEY (order_id)     REFERENCES orders (id),
    CONSTRAINT order_items_menu_item_fk   FOREIGN KEY (menu_item_id) REFERENCES menu_items (id),
    CONSTRAINT order_items_offer_fk       FOREIGN KEY (menu_item_id, offer_id) REFERENCES offers (menu_item_id, id),
    CONSTRAINT order_items_quantity_chk   CHECK (quantity > 0),
    CONSTRAINT order_items_unit_price_chk CHECK (unit_price >= 0),
    CONSTRAINT order_items_vat_rate_chk   CHECK (vat_rate >= 0),
    CONSTRAINT order_items_line_total_chk CHECK (line_total = unit_price * quantity)
);

CREATE INDEX order_items_order_id_idx     ON order_items (order_id);
CREATE INDEX order_items_menu_item_id_idx ON order_items (menu_item_id);
CREATE INDEX order_items_offer_id_idx     ON order_items (offer_id);

CREATE TRIGGER order_items_set_updated_at BEFORE UPDATE ON order_items
    FOR EACH ROW EXECUTE FUNCTION set_updated_at();

COMMENT ON TABLE order_items IS 'Order lines with name, price and VAT snapshots, so history survives menu edits.';

-- ---------------------------------------------------------------------------
-- order_status_history (append-only)
-- ---------------------------------------------------------------------------
CREATE TABLE order_status_history (
    id          uuid         PRIMARY KEY DEFAULT uuidv7(),
    order_id    uuid         NOT NULL,
    from_status order_status,                        -- NULL = the order was just placed
    to_status   order_status NOT NULL,
    changed_by  uuid,                                -- NULL = system, or the user was deleted
    note        varchar(255),
    created_at  timestamptz  NOT NULL DEFAULT now(),
    CONSTRAINT order_status_history_order_fk      FOREIGN KEY (order_id)   REFERENCES orders (id),
    CONSTRAINT order_status_history_changed_by_fk FOREIGN KEY (changed_by) REFERENCES users (id) ON DELETE SET NULL,
    CONSTRAINT order_status_history_change_chk    CHECK (from_status IS DISTINCT FROM to_status)
);

CREATE INDEX order_status_history_order_idx      ON order_status_history (order_id, created_at);
CREATE INDEX order_status_history_changed_by_idx ON order_status_history (changed_by);

COMMENT ON TABLE order_status_history IS 'Every status change of an order. Append-only.';

-- ---------------------------------------------------------------------------
-- pickup_codes
-- ---------------------------------------------------------------------------
CREATE TABLE pickup_codes (
    id         uuid         PRIMARY KEY DEFAULT uuidv7(),
    order_id   uuid         NOT NULL,
    code_hash  varchar(255) NOT NULL,                -- hash of the code; the code itself is never stored
    expires_at timestamptz  NOT NULL,
    used_at    timestamptz,                          -- NULL = not scanned yet
    scanned_by uuid,                                 -- vendor staff who scanned it; NULL if not scanned or deleted
    created_at timestamptz  NOT NULL DEFAULT now(),
    updated_at timestamptz  NOT NULL DEFAULT now(),
    CONSTRAINT pickup_codes_order_fk      FOREIGN KEY (order_id)   REFERENCES orders (id),
    CONSTRAINT pickup_codes_scanned_by_fk FOREIGN KEY (scanned_by) REFERENCES users (id) ON DELETE SET NULL,
    CONSTRAINT pickup_codes_order_id_uq   UNIQUE (order_id),
    CONSTRAINT pickup_codes_expiry_chk    CHECK (expires_at > created_at)
);

CREATE INDEX pickup_codes_scanned_by_idx ON pickup_codes (scanned_by);

CREATE TRIGGER pickup_codes_set_updated_at BEFORE UPDATE ON pickup_codes
    FOR EACH ROW EXECUTE FUNCTION set_updated_at();

COMMENT ON TABLE pickup_codes IS 'Code the customer shows and the vendor scans at pickup. Only a hash is stored.';

-- ---------------------------------------------------------------------------
-- deliveries
-- ---------------------------------------------------------------------------
CREATE TABLE deliveries (
    id             uuid            PRIMARY KEY DEFAULT uuidv7(),
    order_id       uuid            NOT NULL,
    courier_id     uuid,                             -- NULL until a courier is assigned
    vehicle_id     uuid,
    status         delivery_status NOT NULL DEFAULT 'pending',
    address_line   varchar(255)    NOT NULL,         -- snapshot of the delivery address
    city           varchar(100)    NOT NULL,
    postal_code    varchar(10)     NOT NULL,
    latitude       numeric(9,6),
    longitude      numeric(9,6),
    assigned_at    timestamptz,
    picked_up_at   timestamptz,
    delivered_at   timestamptz,
    failure_reason varchar(255),
    created_at     timestamptz     NOT NULL DEFAULT now(),
    updated_at     timestamptz     NOT NULL DEFAULT now(),
    CONSTRAINT deliveries_order_fk        FOREIGN KEY (order_id)   REFERENCES orders (id),
    CONSTRAINT deliveries_courier_fk      FOREIGN KEY (courier_id) REFERENCES couriers (id),
    CONSTRAINT deliveries_vehicle_fk      FOREIGN KEY (vehicle_id) REFERENCES vehicles (id),
    CONSTRAINT deliveries_order_id_uq     UNIQUE (order_id),
    CONSTRAINT deliveries_coordinates_chk CHECK ((latitude IS NULL) = (longitude IS NULL)),
    CONSTRAINT deliveries_latitude_chk    CHECK (latitude  BETWEEN -90  AND 90),
    CONSTRAINT deliveries_longitude_chk   CHECK (longitude BETWEEN -180 AND 180),
    CONSTRAINT deliveries_courier_chk     CHECK (status IN ('pending', 'failed') OR courier_id IS NOT NULL),
    CONSTRAINT deliveries_delivered_chk   CHECK (status <> 'delivered' OR delivered_at IS NOT NULL),
    CONSTRAINT deliveries_failed_chk      CHECK (status <> 'failed' OR failure_reason IS NOT NULL)
);

CREATE INDEX deliveries_courier_id_idx ON deliveries (courier_id);
CREATE INDEX deliveries_vehicle_id_idx ON deliveries (vehicle_id);

CREATE TRIGGER deliveries_set_updated_at BEFORE UPDATE ON deliveries
    FOR EACH ROW EXECUTE FUNCTION set_updated_at();

COMMENT ON TABLE deliveries IS 'Delivery run of an order: courier, address snapshot and timestamps.';

-- ---------------------------------------------------------------------------
-- Privileges
-- ---------------------------------------------------------------------------
-- Orders are never deleted; status history is append-only.
REVOKE DELETE ON orders, order_items FROM szammam_app;
REVOKE UPDATE, DELETE ON order_status_history FROM szammam_app;
