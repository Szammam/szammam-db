-- V8: customer profile - saved addresses, availability windows, allergens and food preferences (ERD v0, module 2).
-- Also creates the allergen and food type dictionaries, which the vendor and catalog modules reuse.

-- ---------------------------------------------------------------------------
-- allergens (dictionary edited by admins; code looks rows up by code, never by id)
-- ---------------------------------------------------------------------------
CREATE TABLE allergens (
    id         smallint    GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    code       varchar(30) NOT NULL,
    name_en    varchar(60) NOT NULL,
    name_pl    varchar(60) NOT NULL,
    icon_key   varchar(60),                          -- NULL = no icon, the UI shows the name only
    sort_order smallint    NOT NULL DEFAULT 0,
    is_active  boolean     NOT NULL DEFAULT true,
    CONSTRAINT allergens_code_uq        UNIQUE (code),
    CONSTRAINT allergens_code_format_chk CHECK (code ~ '^[a-z][a-z0-9_]*$')
);

COMMENT ON TABLE allergens IS 'Allergen dictionary (EN/PL). Deactivate with is_active instead of deleting: rows are referenced.';

-- The 14 allergens every food business in the EU must declare (Regulation (EU) No 1169/2011, Annex II).
-- Reference data: every environment needs it.
INSERT INTO allergens (code, name_en, name_pl, sort_order) VALUES
    ('gluten',      'Cereals containing gluten',    'Zboża zawierające gluten',      10),
    ('crustaceans', 'Crustaceans',                  'Skorupiaki',                    20),
    ('eggs',        'Eggs',                         'Jaja',                          30),
    ('fish',        'Fish',                         'Ryby',                          40),
    ('peanuts',     'Peanuts',                      'Orzeszki ziemne (arachidowe)',  50),
    ('soybeans',    'Soybeans',                     'Soja',                          60),
    ('milk',        'Milk',                         'Mleko',                         70),
    ('nuts',        'Tree nuts',                    'Orzechy',                       80),
    ('celery',      'Celery',                       'Seler',                         90),
    ('mustard',     'Mustard',                      'Gorczyca',                     100),
    ('sesame',      'Sesame seeds',                 'Nasiona sezamu',               110),
    ('sulphites',   'Sulphur dioxide and sulphites', 'Dwutlenek siarki i siarczyny', 120),
    ('lupin',       'Lupin',                        'Łubin',                        130),
    ('molluscs',    'Molluscs',                     'Mięczaki',                     140);

-- ---------------------------------------------------------------------------
-- food_types (dictionary edited by admins)
-- ---------------------------------------------------------------------------
CREATE TABLE food_types (
    id         smallint    GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    code       varchar(30) NOT NULL,
    name_en    varchar(60) NOT NULL,
    name_pl    varchar(60) NOT NULL,
    icon_key   varchar(60),                          -- NULL = no icon
    sort_order smallint    NOT NULL DEFAULT 0,
    is_active  boolean     NOT NULL DEFAULT true,
    CONSTRAINT food_types_code_uq         UNIQUE (code),
    CONSTRAINT food_types_code_format_chk CHECK (code ~ '^[a-z][a-z0-9_]*$')
);

COMMENT ON TABLE food_types IS 'Cuisine / food type dictionary, managed by admins in the panel. Deactivate instead of deleting.';

-- ---------------------------------------------------------------------------
-- user_locations (soft delete)
-- ---------------------------------------------------------------------------
CREATE TABLE user_locations (
    id           uuid         PRIMARY KEY DEFAULT uuidv7(),
    user_id      uuid         NOT NULL,
    label        varchar(60)  NOT NULL,              -- e.g. 'Home', 'Work'
    address_line varchar(255) NOT NULL,
    city         varchar(100) NOT NULL,
    postal_code  varchar(10)  NOT NULL,
    latitude     numeric(9,6),                       -- NULL = not geocoded yet
    longitude    numeric(9,6),
    is_default   boolean      NOT NULL DEFAULT false,
    created_at   timestamptz  NOT NULL DEFAULT now(),
    updated_at   timestamptz  NOT NULL DEFAULT now(),
    deleted_at   timestamptz,
    CONSTRAINT user_locations_user_fk         FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE,
    -- Target of composite FKs: "this location belongs to this user".
    CONSTRAINT user_locations_user_id_id_uq   UNIQUE (user_id, id),
    CONSTRAINT user_locations_label_chk       CHECK (btrim(label) <> ''),
    CONSTRAINT user_locations_coordinates_chk CHECK ((latitude IS NULL) = (longitude IS NULL)),
    CONSTRAINT user_locations_latitude_chk    CHECK (latitude  BETWEEN -90  AND 90),
    CONSTRAINT user_locations_longitude_chk   CHECK (longitude BETWEEN -180 AND 180)
);

-- At most one default address among a user's live addresses.
CREATE UNIQUE INDEX user_locations_default_uq ON user_locations (user_id) WHERE is_default AND deleted_at IS NULL;

CREATE TRIGGER user_locations_set_updated_at BEFORE UPDATE ON user_locations
    FOR EACH ROW EXECUTE FUNCTION set_updated_at();

COMMENT ON TABLE user_locations IS 'A customer''s saved delivery addresses. Soft-deleted via deleted_at; orders keep their own snapshot.';

-- ---------------------------------------------------------------------------
-- user_availability
-- ---------------------------------------------------------------------------
CREATE TABLE user_availability (
    id               uuid        PRIMARY KEY DEFAULT uuidv7(),
    user_id          uuid        NOT NULL,
    user_location_id uuid,                           -- NULL = at any of the user's addresses
    weekday          smallint    NOT NULL,           -- ISO: 1 = Monday ... 7 = Sunday
    start_time       time        NOT NULL,           -- local Warsaw time
    end_time         time        NOT NULL,
    created_at       timestamptz NOT NULL DEFAULT now(),
    updated_at       timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT user_availability_user_fk     FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE,
    CONSTRAINT user_availability_location_fk FOREIGN KEY (user_id, user_location_id)
        REFERENCES user_locations (user_id, id) ON DELETE CASCADE,
    CONSTRAINT user_availability_weekday_chk CHECK (weekday BETWEEN 1 AND 7),
    CONSTRAINT user_availability_time_chk    CHECK (end_time > start_time)
);

CREATE INDEX user_availability_user_weekday_idx ON user_availability (user_id, weekday);
CREATE INDEX user_availability_location_id_idx  ON user_availability (user_location_id);

CREATE TRIGGER user_availability_set_updated_at BEFORE UPDATE ON user_availability
    FOR EACH ROW EXECUTE FUNCTION set_updated_at();

COMMENT ON TABLE  user_availability IS 'Weekly windows when (and optionally where) a customer can receive food.';
COMMENT ON COLUMN user_availability.weekday IS 'ISO weekday: 1 = Monday ... 7 = Sunday.';

-- ---------------------------------------------------------------------------
-- user_allergens, user_food_types (many-to-many)
-- ---------------------------------------------------------------------------
CREATE TABLE user_allergens (
    user_id     uuid        NOT NULL,
    allergen_id smallint    NOT NULL,
    created_at  timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT user_allergens_pk          PRIMARY KEY (user_id, allergen_id),
    CONSTRAINT user_allergens_user_fk     FOREIGN KEY (user_id)     REFERENCES users (id) ON DELETE CASCADE,
    CONSTRAINT user_allergens_allergen_fk FOREIGN KEY (allergen_id) REFERENCES allergens (id)
);
CREATE INDEX user_allergens_allergen_id_idx ON user_allergens (allergen_id);

COMMENT ON TABLE user_allergens IS 'Allergens a customer wants to avoid.';

CREATE TABLE user_food_types (
    user_id      uuid        NOT NULL,
    food_type_id smallint    NOT NULL,
    created_at   timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT user_food_types_pk           PRIMARY KEY (user_id, food_type_id),
    CONSTRAINT user_food_types_user_fk      FOREIGN KEY (user_id)      REFERENCES users (id) ON DELETE CASCADE,
    CONSTRAINT user_food_types_food_type_fk FOREIGN KEY (food_type_id) REFERENCES food_types (id)
);
CREATE INDEX user_food_types_food_type_id_idx ON user_food_types (food_type_id);

COMMENT ON TABLE user_food_types IS 'Food types a customer prefers.';
