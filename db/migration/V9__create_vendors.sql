-- V9: vendor module - business profile, locations, weekly schedule, vehicles and couriers (ERD v0, module 3).

CREATE TYPE vendor_status  AS ENUM ('pending_review', 'active', 'paused', 'suspended', 'closed');
CREATE TYPE location_kind  AS ENUM ('fixed_point', 'route_stop');
CREATE TYPE vehicle_type   AS ENUM ('cart', 'bike', 'car', 'van', 'food_truck');
CREATE TYPE courier_status AS ENUM ('active', 'inactive');

-- ---------------------------------------------------------------------------
-- vendors (soft delete; one account = one vendor)
-- ---------------------------------------------------------------------------
CREATE TABLE vendors (
    id                 uuid          PRIMARY KEY DEFAULT uuidv7(),
    user_id            uuid          NOT NULL,                   -- the account that owns the business
    name               varchar(120)  NOT NULL,                   -- name shown to customers
    legal_name         varchar(255),
    tax_id             varchar(10),                              -- Polish NIP, 10 digits; NULL until provided
    description        text,
    logo_url           varchar(500),
    contact_phone      phone_e164    NOT NULL,
    contact_email      varchar(255),
    status             vendor_status NOT NULL DEFAULT 'pending_review',
    offers_pickup      boolean       NOT NULL DEFAULT true,
    offers_delivery    boolean       NOT NULL DEFAULT false,
    accepts_cash       boolean       NOT NULL DEFAULT false,
    delivery_fee       numeric(10,2) NOT NULL DEFAULT 0,
    min_order_amount   numeric(10,2) NOT NULL DEFAULT 0,
    delivery_radius_km numeric(4,1),                             -- NULL = no radius set
    commission_rate    numeric(5,2)  NOT NULL,                   -- 12.50 = 12.5 %
    bank_account       varchar(34),                              -- IBAN without spaces
    approved_by        uuid,                                     -- admin who approved; NULL = not yet or deleted
    approved_at        timestamptz,
    created_at         timestamptz   NOT NULL DEFAULT now(),
    updated_at         timestamptz   NOT NULL DEFAULT now(),
    deleted_at         timestamptz,
    CONSTRAINT vendors_user_fk              FOREIGN KEY (user_id)     REFERENCES users (id),
    CONSTRAINT vendors_approved_by_fk       FOREIGN KEY (approved_by) REFERENCES users (id) ON DELETE SET NULL,
    CONSTRAINT vendors_name_chk             CHECK (btrim(name) <> ''),
    CONSTRAINT vendors_tax_id_format_chk    CHECK (tax_id ~ '^[0-9]{10}$'),
    CONSTRAINT vendors_contact_email_chk    CHECK (contact_email ~ '^[^@\s]+@[^@\s]+$'),
    CONSTRAINT vendors_bank_account_chk     CHECK (bank_account ~ '^[A-Z]{2}[0-9]{2}[A-Z0-9]{11,30}$'),
    CONSTRAINT vendors_fulfillment_chk      CHECK (offers_pickup OR offers_delivery),
    CONSTRAINT vendors_delivery_fee_chk     CHECK (delivery_fee >= 0),
    CONSTRAINT vendors_min_order_amount_chk CHECK (min_order_amount >= 0),
    CONSTRAINT vendors_delivery_radius_chk  CHECK (delivery_radius_km > 0),
    CONSTRAINT vendors_commission_rate_chk  CHECK (commission_rate BETWEEN 0 AND 100)
);

-- One live vendor per account; a NIP belongs to one live vendor.
CREATE UNIQUE INDEX vendors_user_id_live_uq ON vendors (user_id) WHERE deleted_at IS NULL;
CREATE UNIQUE INDEX vendors_tax_id_live_uq  ON vendors (tax_id)  WHERE deleted_at IS NULL;
CREATE INDEX vendors_user_id_idx     ON vendors (user_id);
CREATE INDEX vendors_approved_by_idx ON vendors (approved_by);

CREATE TRIGGER vendors_set_updated_at BEFORE UPDATE ON vendors
    FOR EACH ROW EXECUTE FUNCTION set_updated_at();

COMMENT ON TABLE  vendors IS 'Vendor business profile. One account owns at most one live vendor. Soft-deleted via deleted_at.';
COMMENT ON COLUMN vendors.commission_rate IS 'Platform commission in percent: 12.50 = 12.5 %. Copied to commissions per order.';

-- ---------------------------------------------------------------------------
-- vendor_food_types (many-to-many)
-- ---------------------------------------------------------------------------
CREATE TABLE vendor_food_types (
    vendor_id    uuid     NOT NULL,
    food_type_id smallint NOT NULL,
    CONSTRAINT vendor_food_types_pk           PRIMARY KEY (vendor_id, food_type_id),
    CONSTRAINT vendor_food_types_vendor_fk    FOREIGN KEY (vendor_id)    REFERENCES vendors (id) ON DELETE CASCADE,
    CONSTRAINT vendor_food_types_food_type_fk FOREIGN KEY (food_type_id) REFERENCES food_types (id)
);
CREATE INDEX vendor_food_types_food_type_id_idx ON vendor_food_types (food_type_id);

COMMENT ON TABLE vendor_food_types IS 'Food types a vendor serves (used for search and matching).';

-- ---------------------------------------------------------------------------
-- vendor_locations
-- ---------------------------------------------------------------------------
CREATE TABLE vendor_locations (
    id           uuid          PRIMARY KEY DEFAULT uuidv7(),
    vendor_id    uuid          NOT NULL,
    name         varchar(120)  NOT NULL,
    kind         location_kind NOT NULL,
    address_line varchar(255)  NOT NULL,
    city         varchar(100)  NOT NULL,
    postal_code  varchar(10)   NOT NULL,
    latitude     numeric(9,6),                       -- NULL = not geocoded yet
    longitude    numeric(9,6),
    is_active    boolean       NOT NULL DEFAULT true,
    created_at   timestamptz   NOT NULL DEFAULT now(),
    updated_at   timestamptz   NOT NULL DEFAULT now(),
    CONSTRAINT vendor_locations_vendor_fk       FOREIGN KEY (vendor_id) REFERENCES vendors (id),
    CONSTRAINT vendor_locations_vendor_id_id_uq UNIQUE (vendor_id, id),
    CONSTRAINT vendor_locations_name_chk        CHECK (btrim(name) <> ''),
    CONSTRAINT vendor_locations_coordinates_chk CHECK ((latitude IS NULL) = (longitude IS NULL)),
    CONSTRAINT vendor_locations_latitude_chk    CHECK (latitude  BETWEEN -90  AND 90),
    CONSTRAINT vendor_locations_longitude_chk   CHECK (longitude BETWEEN -180 AND 180)
);

CREATE TRIGGER vendor_locations_set_updated_at BEFORE UPDATE ON vendor_locations
    FOR EACH ROW EXECUTE FUNCTION set_updated_at();

COMMENT ON TABLE vendor_locations IS 'Where a vendor sells: fixed points and stops on a route. Deactivate with is_active.';

-- ---------------------------------------------------------------------------
-- vehicles
-- ---------------------------------------------------------------------------
CREATE TABLE vehicles (
    id              uuid         PRIMARY KEY DEFAULT uuidv7(),
    vendor_id       uuid         NOT NULL,
    type            vehicle_type NOT NULL,
    name            varchar(80)  NOT NULL,
    registration_no varchar(15),                     -- NULL for carts and bikes
    is_active       boolean      NOT NULL DEFAULT true,
    created_at      timestamptz  NOT NULL DEFAULT now(),
    updated_at      timestamptz  NOT NULL DEFAULT now(),
    CONSTRAINT vehicles_vendor_fk       FOREIGN KEY (vendor_id) REFERENCES vendors (id),
    CONSTRAINT vehicles_vendor_id_id_uq UNIQUE (vendor_id, id),
    CONSTRAINT vehicles_name_chk        CHECK (btrim(name) <> '')
);

CREATE TRIGGER vehicles_set_updated_at BEFORE UPDATE ON vehicles
    FOR EACH ROW EXECUTE FUNCTION set_updated_at();

COMMENT ON TABLE vehicles IS 'A vendor''s carts, bikes, cars, vans and food trucks.';

-- ---------------------------------------------------------------------------
-- vendor_schedules
-- ---------------------------------------------------------------------------
CREATE TABLE vendor_schedules (
    id                 uuid        PRIMARY KEY DEFAULT uuidv7(),
    vendor_id          uuid        NOT NULL,
    vendor_location_id uuid        NOT NULL,
    vehicle_id         uuid,                         -- NULL = no specific vehicle
    weekday            smallint    NOT NULL,         -- ISO: 1 = Monday ... 7 = Sunday
    start_time         time        NOT NULL,         -- local Warsaw time
    end_time           time        NOT NULL,
    valid_from         date,                         -- NULL = since always
    valid_to           date,                         -- NULL = until further notice
    created_at         timestamptz NOT NULL DEFAULT now(),
    updated_at         timestamptz NOT NULL DEFAULT now(),
    -- Composite FKs: the location and the vehicle must belong to the same vendor.
    CONSTRAINT vendor_schedules_location_fk FOREIGN KEY (vendor_id, vendor_location_id)
        REFERENCES vendor_locations (vendor_id, id),
    CONSTRAINT vendor_schedules_vehicle_fk  FOREIGN KEY (vendor_id, vehicle_id)
        REFERENCES vehicles (vendor_id, id),
    CONSTRAINT vendor_schedules_weekday_chk CHECK (weekday BETWEEN 1 AND 7),
    CONSTRAINT vendor_schedules_time_chk    CHECK (end_time > start_time),
    CONSTRAINT vendor_schedules_valid_chk   CHECK (valid_to >= valid_from)
);

CREATE INDEX vendor_schedules_vendor_weekday_idx ON vendor_schedules (vendor_id, weekday);
CREATE INDEX vendor_schedules_location_id_idx    ON vendor_schedules (vendor_location_id);
CREATE INDEX vendor_schedules_vehicle_id_idx     ON vendor_schedules (vehicle_id);

CREATE TRIGGER vendor_schedules_set_updated_at BEFORE UPDATE ON vendor_schedules
    FOR EACH ROW EXECUTE FUNCTION set_updated_at();

COMMENT ON TABLE  vendor_schedules IS 'Weekly timetable: at which location (and with which vehicle) a vendor sells, and when.';
COMMENT ON COLUMN vendor_schedules.weekday IS 'ISO weekday: 1 = Monday ... 7 = Sunday.';

-- ---------------------------------------------------------------------------
-- couriers (soft delete; each courier has their own account)
-- ---------------------------------------------------------------------------
CREATE TABLE couriers (
    id           uuid           PRIMARY KEY DEFAULT uuidv7(),
    user_id      uuid           NOT NULL,
    vendor_id    uuid           NOT NULL,
    vehicle_id   uuid,                               -- NULL = no default vehicle
    status       courier_status NOT NULL DEFAULT 'active',
    is_available boolean        NOT NULL DEFAULT false,  -- on shift and ready to take a delivery
    created_at   timestamptz    NOT NULL DEFAULT now(),
    updated_at   timestamptz    NOT NULL DEFAULT now(),
    deleted_at   timestamptz,
    CONSTRAINT couriers_user_fk    FOREIGN KEY (user_id)   REFERENCES users (id),
    CONSTRAINT couriers_vendor_fk  FOREIGN KEY (vendor_id) REFERENCES vendors (id),
    CONSTRAINT couriers_vehicle_fk FOREIGN KEY (vendor_id, vehicle_id) REFERENCES vehicles (vendor_id, id)
);

-- A user is at most one live courier.
CREATE UNIQUE INDEX couriers_user_id_live_uq ON couriers (user_id) WHERE deleted_at IS NULL;
CREATE INDEX couriers_user_id_idx    ON couriers (user_id);
CREATE INDEX couriers_vendor_id_idx  ON couriers (vendor_id);
CREATE INDEX couriers_vehicle_id_idx ON couriers (vehicle_id);

CREATE TRIGGER couriers_set_updated_at BEFORE UPDATE ON couriers
    FOR EACH ROW EXECUTE FUNCTION set_updated_at();

COMMENT ON TABLE couriers IS 'A vendor''s couriers, each with their own user account. Soft-deleted via deleted_at.';
