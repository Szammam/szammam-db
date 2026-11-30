-- V10: catalog - menu sections, menu items with price and VAT, allergens per item, daily stock, offers (ERD v0, module 4).

-- ISO 4217 currency code, stored next to every money amount.
CREATE DOMAIN currency_code AS char(3)
    CONSTRAINT currency_code_format_chk CHECK (VALUE ~ '^[A-Z]{3}$');

CREATE TYPE offer_status AS ENUM ('draft', 'active', 'sold_out', 'expired', 'cancelled');

-- ---------------------------------------------------------------------------
-- menu_categories
-- ---------------------------------------------------------------------------
CREATE TABLE menu_categories (
    id         uuid        PRIMARY KEY DEFAULT uuidv7(),
    vendor_id  uuid        NOT NULL,
    name       varchar(80) NOT NULL,
    sort_order smallint    NOT NULL DEFAULT 0,
    is_active  boolean     NOT NULL DEFAULT true,
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT menu_categories_vendor_fk       FOREIGN KEY (vendor_id) REFERENCES vendors (id),
    CONSTRAINT menu_categories_vendor_id_id_uq UNIQUE (vendor_id, id),
    CONSTRAINT menu_categories_name_chk        CHECK (btrim(name) <> '')
);

CREATE TRIGGER menu_categories_set_updated_at BEFORE UPDATE ON menu_categories
    FOR EACH ROW EXECUTE FUNCTION set_updated_at();

COMMENT ON TABLE menu_categories IS 'Sections of a vendor''s menu (e.g. Burgers, Drinks).';

-- ---------------------------------------------------------------------------
-- menu_items (soft delete)
-- ---------------------------------------------------------------------------
CREATE TABLE menu_items (
    id           uuid          PRIMARY KEY DEFAULT uuidv7(),
    vendor_id    uuid          NOT NULL,
    category_id  uuid,                               -- NULL = not in any section
    food_type_id smallint,                           -- NULL = not classified
    name         varchar(120)  NOT NULL,
    description  text,
    price        numeric(10,2) NOT NULL,             -- gross price, VAT included
    currency     currency_code NOT NULL DEFAULT 'PLN',
    vat_rate     numeric(4,2)  NOT NULL,             -- 8.00 = 8 %
    image_url    varchar(500),
    is_available boolean       NOT NULL DEFAULT true,
    created_at   timestamptz   NOT NULL DEFAULT now(),
    updated_at   timestamptz   NOT NULL DEFAULT now(),
    deleted_at   timestamptz,
    CONSTRAINT menu_items_vendor_fk       FOREIGN KEY (vendor_id) REFERENCES vendors (id),
    -- The category must belong to the same vendor.
    CONSTRAINT menu_items_category_fk     FOREIGN KEY (vendor_id, category_id) REFERENCES menu_categories (vendor_id, id),
    CONSTRAINT menu_items_food_type_fk    FOREIGN KEY (food_type_id) REFERENCES food_types (id),
    CONSTRAINT menu_items_vendor_id_id_uq UNIQUE (vendor_id, id),
    CONSTRAINT menu_items_name_chk        CHECK (btrim(name) <> ''),
    CONSTRAINT menu_items_price_chk       CHECK (price >= 0),
    CONSTRAINT menu_items_vat_rate_chk    CHECK (vat_rate >= 0)
);

CREATE INDEX menu_items_category_id_idx  ON menu_items (category_id);
CREATE INDEX menu_items_food_type_id_idx ON menu_items (food_type_id);

CREATE TRIGGER menu_items_set_updated_at BEFORE UPDATE ON menu_items
    FOR EACH ROW EXECUTE FUNCTION set_updated_at();

COMMENT ON TABLE  menu_items IS 'Dishes and products. Soft-deleted via deleted_at; order_items keep name/price/VAT snapshots.';
COMMENT ON COLUMN menu_items.price    IS 'Gross price (VAT included) in currency.';
COMMENT ON COLUMN menu_items.vat_rate IS 'VAT in percent: 8.00 = 8 %.';

-- ---------------------------------------------------------------------------
-- menu_item_allergens (many-to-many)
-- ---------------------------------------------------------------------------
CREATE TABLE menu_item_allergens (
    menu_item_id uuid     NOT NULL,
    allergen_id  smallint NOT NULL,
    CONSTRAINT menu_item_allergens_pk           PRIMARY KEY (menu_item_id, allergen_id),
    CONSTRAINT menu_item_allergens_menu_item_fk FOREIGN KEY (menu_item_id) REFERENCES menu_items (id) ON DELETE CASCADE,
    CONSTRAINT menu_item_allergens_allergen_fk  FOREIGN KEY (allergen_id)  REFERENCES allergens (id)
);
CREATE INDEX menu_item_allergens_allergen_id_idx ON menu_item_allergens (allergen_id);

COMMENT ON TABLE menu_item_allergens IS 'Allergens contained in a menu item.';

-- ---------------------------------------------------------------------------
-- stock_levels
-- ---------------------------------------------------------------------------
CREATE TABLE stock_levels (
    id                 uuid        PRIMARY KEY DEFAULT uuidv7(),
    menu_item_id       uuid        NOT NULL,
    vendor_location_id uuid,                         -- NULL = stock for the whole vendor, not per location
    stock_date         date        NOT NULL,
    quantity_total     integer     NOT NULL,
    quantity_reserved  integer     NOT NULL DEFAULT 0,   -- in open orders, not handed over yet
    quantity_sold      integer     NOT NULL DEFAULT 0,
    created_at         timestamptz NOT NULL DEFAULT now(),
    updated_at         timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT stock_levels_menu_item_fk FOREIGN KEY (menu_item_id)       REFERENCES menu_items (id),
    CONSTRAINT stock_levels_location_fk  FOREIGN KEY (vendor_location_id) REFERENCES vendor_locations (id),
    -- NULLS NOT DISTINCT: also only one vendor-wide row per item and day.
    CONSTRAINT stock_levels_item_location_date_uq
        UNIQUE NULLS NOT DISTINCT (menu_item_id, vendor_location_id, stock_date),
    CONSTRAINT stock_levels_quantities_chk
        CHECK (quantity_total >= 0 AND quantity_reserved >= 0 AND quantity_sold >= 0),
    CONSTRAINT stock_levels_not_oversold_chk CHECK (quantity_reserved + quantity_sold <= quantity_total)
);

CREATE INDEX stock_levels_location_id_idx ON stock_levels (vendor_location_id);

CREATE TRIGGER stock_levels_set_updated_at BEFORE UPDATE ON stock_levels
    FOR EACH ROW EXECUTE FUNCTION set_updated_at();

COMMENT ON TABLE stock_levels IS 'Daily stock per menu item and location. reserved + sold can never exceed total.';

-- ---------------------------------------------------------------------------
-- offers
-- ---------------------------------------------------------------------------
CREATE TABLE offers (
    id             uuid          PRIMARY KEY DEFAULT uuidv7(),
    vendor_id      uuid          NOT NULL,
    menu_item_id   uuid          NOT NULL,
    title          varchar(120)  NOT NULL,
    description    text,
    offer_price    numeric(10,2) NOT NULL,           -- in the menu item's currency
    quantity_limit integer,                          -- NULL = unlimited
    quantity_sold  integer       NOT NULL DEFAULT 0,
    starts_at      timestamptz   NOT NULL,
    ends_at        timestamptz   NOT NULL,
    status         offer_status  NOT NULL DEFAULT 'draft',
    created_at     timestamptz   NOT NULL DEFAULT now(),
    updated_at     timestamptz   NOT NULL DEFAULT now(),
    -- The menu item must belong to the same vendor.
    CONSTRAINT offers_menu_item_fk         FOREIGN KEY (vendor_id, menu_item_id) REFERENCES menu_items (vendor_id, id),
    -- Target of composite FKs: "this offer is for this menu item".
    CONSTRAINT offers_menu_item_id_id_uq   UNIQUE (menu_item_id, id),
    CONSTRAINT offers_title_chk            CHECK (btrim(title) <> ''),
    CONSTRAINT offers_offer_price_chk      CHECK (offer_price >= 0),
    CONSTRAINT offers_period_chk           CHECK (ends_at > starts_at),
    CONSTRAINT offers_quantity_limit_chk   CHECK (quantity_limit > 0),
    CONSTRAINT offers_quantity_sold_chk    CHECK (quantity_sold >= 0 AND quantity_sold <= coalesce(quantity_limit, quantity_sold))
);

CREATE INDEX offers_vendor_status_idx ON offers (vendor_id, status, ends_at);

CREATE TRIGGER offers_set_updated_at BEFORE UPDATE ON offers
    FOR EACH ROW EXECUTE FUNCTION set_updated_at();

COMMENT ON TABLE offers IS 'Time-limited deals on one menu item, optionally limited in quantity.';
