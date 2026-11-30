-- Development seed data. Repeatable Flyway migration: re-applied automatically whenever this file changes.
--
-- Rules:
--   * DEV and CI only. This folder is NOT in Flyway's locations for test/staging/production.
--   * Deterministic: fixed ids, fixed timestamps, no random values, no now().
--   * Idempotent: upserts by primary key, so re-running converges to the same state.
--   * No secrets: no real people, e-mails on example.com (reserved), no passwords, except one documented
--     dev password for the owner (user 09) so the partners panel can be tested.
--   * Phone numbers look real. The SMS/OTP provider must be stubbed in dev so nothing is sent.
--   * Reference data (roles) lives in versioned migrations, not here.
--   * Rows removed from this file stay in existing databases until a reset (scripts/db-reset).
--
-- Id pattern: 00000000-0000-7000-8000-00000000TTNN, where TT is the table and NN the row number:
--   01 users            02 vendors          03 vendor_locations   04 vehicles        05 vendor_schedules
--   06 couriers         07 menu_categories  08 menu_items         09 offers          10 user_locations
--   11 user_availability 12 stock_levels    13 carts              14 cart_items      15 orders
--   16 order_items      17 order_status_history 18 pickup_codes   19 deliveries      20 payments
--   21 commissions      22 payouts          23 notifications
-- Dictionaries (allergens, food_types) have generated ids: always look them up by code.

-- The updated_at trigger would stamp now() on every upsert. Switch it off for this transaction only
-- (Flyway runs this file in one transaction as the table owner), so timestamps stay exactly as written.
ALTER TABLE users DISABLE TRIGGER users_set_updated_at;

INSERT INTO users (id, full_name, email, phone_number, phone_verified_at, status, locale,
                   created_at, updated_at, deleted_at)
VALUES
    -- 01  admin panel user
    ('00000000-0000-7000-8000-000000000101', 'Anna Admin',     'admin@example.com',    '+48500000101',
     '2026-01-05 09:00:00+00', 'active',  'pl', '2026-01-05 09:00:00+00', '2026-01-05 09:00:00+00', NULL),
    -- 02  vendor who also orders food as a customer (two roles)
    ('00000000-0000-7000-8000-000000000102', 'Wiktor Vendor',  'vendor@example.com',   '+48500000102',
     '2026-01-05 09:05:00+00', 'active',  'pl', '2026-01-05 09:05:00+00', '2026-01-05 09:05:00+00', NULL),
    -- 03  courier
    ('00000000-0000-7000-8000-000000000103', 'Kamil Kurier',   NULL,                   '+48500000103',
     '2026-01-05 09:10:00+00', 'active',  'pl', '2026-01-05 09:10:00+00', '2026-01-05 09:10:00+00', NULL),
    -- 04  regular active customer
    ('00000000-0000-7000-8000-000000000104', 'Celina Klientka','customer@example.com', '+48500000104',
     '2026-01-05 09:15:00+00', 'active',  'pl', '2026-01-05 09:15:00+00', '2026-01-05 09:15:00+00', NULL),
    -- 05  English-speaking customer
    ('00000000-0000-7000-8000-000000000105', 'Emma English',   'emma@example.com',     '+48500000105',
     '2026-01-05 09:20:00+00', 'active',  'en', '2026-01-05 09:20:00+00', '2026-01-05 09:20:00+00', NULL),
    -- 06  signed up, phone not verified yet
    ('00000000-0000-7000-8000-000000000106', 'Piotr Pending',  NULL,                   '+48500000106',
     NULL,                     'pending', 'pl', '2026-01-05 09:25:00+00', '2026-01-05 09:25:00+00', NULL),
    -- 07  blocked by an admin
    ('00000000-0000-7000-8000-000000000107', 'Bartek Blocked', 'blocked@example.com',  '+48500000107',
     '2026-01-05 09:30:00+00', 'blocked', 'pl', '2026-01-05 09:30:00+00', '2026-01-06 12:00:00+00', NULL),
    -- 08  soft-deleted account: its phone number and e-mail are free for a new sign-up
    ('00000000-0000-7000-8000-000000000108', 'Dorota Deleted', 'deleted@example.com',  '+48500000108',
     '2026-01-05 09:35:00+00', 'active',  'pl', '2026-01-05 09:35:00+00', '2026-01-07 08:00:00+00',
     '2026-01-07 08:00:00+00'),
    -- 09  platform owner (partners panel): every ADMIN right, grants/revokes ADMIN, approves admin e-mail changes
    ('00000000-0000-7000-8000-000000000109', 'Olga Owner',     'owner@example.com',    '+48500000109',
     '2026-01-05 08:55:00+00', 'active',  'pl', '2026-01-05 08:55:00+00', '2026-01-05 08:55:00+00', NULL)
ON CONFLICT (id) DO UPDATE SET
    full_name         = EXCLUDED.full_name,
    email             = EXCLUDED.email,
    phone_number      = EXCLUDED.phone_number,
    phone_verified_at = EXCLUDED.phone_verified_at,
    status            = EXCLUDED.status,
    locale            = EXCLUDED.locale,
    created_at        = EXCLUDED.created_at,
    updated_at        = EXCLUDED.updated_at,
    deleted_at        = EXCLUDED.deleted_at;

-- The one exception to "no passwords": the owner signs in to the partners panel with password
-- OwnerDev-2026!  (dev only; bcrypt cost 10, the format of the backend's BCryptPasswordEncoder).
-- Because an OWNER now exists, the backend's OwnerBootstrap skips creating one from szammam.owner.*.
UPDATE users SET password_hash = '$2a$10$WzJB/CZpwZlQ/ndulb8zSuQ.57srFcsc4EYFCRW6hGcLMmxpUuucq'
 WHERE id = '00000000-0000-7000-8000-000000000109';

ALTER TABLE users ENABLE TRIGGER users_set_updated_at;

-- Role assignments (role ids are fixed in V1/V6: 1 ADMIN, 2 VENDOR, 3 COURIER, 4 CUSTOMER, 5 OWNER)
INSERT INTO user_roles (user_id, role_id, granted_by, granted_at)
VALUES
    ('00000000-0000-7000-8000-000000000109', 5, NULL,                                   '2026-01-05 08:55:00+00'),
    ('00000000-0000-7000-8000-000000000101', 1, NULL,                                   '2026-01-05 09:00:00+00'),
    ('00000000-0000-7000-8000-000000000102', 2, '00000000-0000-7000-8000-000000000101', '2026-01-05 09:05:00+00'),
    ('00000000-0000-7000-8000-000000000102', 4, NULL,                                   '2026-01-05 09:05:00+00'),
    ('00000000-0000-7000-8000-000000000103', 3, '00000000-0000-7000-8000-000000000101', '2026-01-05 09:10:00+00'),
    ('00000000-0000-7000-8000-000000000104', 4, NULL,                                   '2026-01-05 09:15:00+00'),
    ('00000000-0000-7000-8000-000000000105', 4, NULL,                                   '2026-01-05 09:20:00+00'),
    ('00000000-0000-7000-8000-000000000106', 4, NULL,                                   '2026-01-05 09:25:00+00'),
    ('00000000-0000-7000-8000-000000000107', 4, NULL,                                   '2026-01-05 09:30:00+00'),
    ('00000000-0000-7000-8000-000000000108', 4, NULL,                                   '2026-01-05 09:35:00+00')
ON CONFLICT (user_id, role_id) DO UPDATE SET
    granted_by = EXCLUDED.granted_by,
    granted_at = EXCLUDED.granted_at;

-- ===========================================================================
-- Tier 2: customer profile, vendor, catalog, orders, payments, notifications
-- ===========================================================================
-- One vendor (Wiktor's food truck), its courier (Kamil), a small menu, and two orders:
--   ...1501  Celina, delivery, paid by BLIK, completed and settled (commission + payout)
--   ...1502  Emma,   pickup with the lunch offer, pays on pickup, ready and waiting (pickup code)
-- Emma also has an open cart (...1302).

-- Same reason as for users above: keep the written updated_at values on re-runs.
-- DISABLE TRIGGER USER leaves the internal foreign key triggers on.
ALTER TABLE user_locations    DISABLE TRIGGER USER;
ALTER TABLE user_availability DISABLE TRIGGER USER;
ALTER TABLE vendors           DISABLE TRIGGER USER;
ALTER TABLE vendor_locations  DISABLE TRIGGER USER;
ALTER TABLE vehicles          DISABLE TRIGGER USER;
ALTER TABLE vendor_schedules  DISABLE TRIGGER USER;
ALTER TABLE couriers          DISABLE TRIGGER USER;
ALTER TABLE menu_categories   DISABLE TRIGGER USER;
ALTER TABLE menu_items        DISABLE TRIGGER USER;
ALTER TABLE stock_levels      DISABLE TRIGGER USER;
ALTER TABLE offers            DISABLE TRIGGER USER;
ALTER TABLE carts             DISABLE TRIGGER USER;
ALTER TABLE cart_items        DISABLE TRIGGER USER;
ALTER TABLE orders            DISABLE TRIGGER USER;
ALTER TABLE order_items       DISABLE TRIGGER USER;
ALTER TABLE pickup_codes      DISABLE TRIGGER USER;
ALTER TABLE deliveries        DISABLE TRIGGER USER;
ALTER TABLE payments          DISABLE TRIGGER USER;
ALTER TABLE payouts           DISABLE TRIGGER USER;
ALTER TABLE commissions       DISABLE TRIGGER USER;

-- --------------------------------------------------------------- food types
-- Admin-managed dictionary: sample rows for dev only. Allergens are reference data (V8).
INSERT INTO food_types (code, name_en, name_pl, sort_order) VALUES
    ('burgers',  'Burgers',         'Burgery',           10),
    ('pizza',    'Pizza',           'Pizza',             20),
    ('kebab',    'Kebab',           'Kebab',             30),
    ('asian',    'Asian',           'Kuchnia azjatycka', 40),
    ('polish',   'Polish',          'Kuchnia polska',    50),
    ('vegan',    'Vegan',           'Wegańskie',         60),
    ('desserts', 'Desserts',        'Desery',            70),
    ('coffee',   'Coffee & drinks', 'Kawa i napoje',     80)
ON CONFLICT (code) DO UPDATE SET
    name_en    = EXCLUDED.name_en,
    name_pl    = EXCLUDED.name_pl,
    sort_order = EXCLUDED.sort_order;

-- ------------------------------------------------------- customer profile
INSERT INTO user_locations (id, user_id, label, address_line, city, postal_code, latitude, longitude, is_default,
                            created_at, updated_at, deleted_at)
VALUES
    ('00000000-0000-7000-8000-000000001001', '00000000-0000-7000-8000-000000000104', 'Home',
     'ul. Przykładowa 10/4', 'Kraków', '31-001', 50.064650, 19.944980, true,
     '2026-01-05 09:16:00+00', '2026-01-05 09:16:00+00', NULL),
    ('00000000-0000-7000-8000-000000001002', '00000000-0000-7000-8000-000000000104', 'Work',
     'ul. Biurowa 5', 'Kraków', '30-001', 50.068740, 19.955020, false,
     '2026-01-05 09:17:00+00', '2026-01-05 09:17:00+00', NULL)
ON CONFLICT (id) DO UPDATE SET
    user_id = EXCLUDED.user_id, label = EXCLUDED.label, address_line = EXCLUDED.address_line,
    city = EXCLUDED.city, postal_code = EXCLUDED.postal_code, latitude = EXCLUDED.latitude,
    longitude = EXCLUDED.longitude, is_default = EXCLUDED.is_default, created_at = EXCLUDED.created_at,
    updated_at = EXCLUDED.updated_at, deleted_at = EXCLUDED.deleted_at;

-- Celina eats lunch at work on weekdays (...1101-1105).
INSERT INTO user_availability (id, user_id, user_location_id, weekday, start_time, end_time, created_at, updated_at)
SELECT ('00000000-0000-7000-8000-00000000110' || d)::uuid, '00000000-0000-7000-8000-000000000104',
       '00000000-0000-7000-8000-000000001002', d, '12:00', '13:00',
       '2026-01-05 09:18:00+00', '2026-01-05 09:18:00+00'
  FROM generate_series(1, 5) AS d
ON CONFLICT (id) DO UPDATE SET
    user_id = EXCLUDED.user_id, user_location_id = EXCLUDED.user_location_id, weekday = EXCLUDED.weekday,
    start_time = EXCLUDED.start_time, end_time = EXCLUDED.end_time,
    created_at = EXCLUDED.created_at, updated_at = EXCLUDED.updated_at;

INSERT INTO user_allergens (user_id, allergen_id, created_at)
SELECT '00000000-0000-7000-8000-000000000104', id, '2026-01-05 09:19:00+00' FROM allergens WHERE code = 'milk'
ON CONFLICT (user_id, allergen_id) DO UPDATE SET created_at = EXCLUDED.created_at;

INSERT INTO user_food_types (user_id, food_type_id, created_at)
SELECT u.user_id::uuid, f.id, '2026-01-05 09:19:00+00'
  FROM (VALUES ('00000000-0000-7000-8000-000000000104', 'burgers'),
               ('00000000-0000-7000-8000-000000000105', 'asian'),
               ('00000000-0000-7000-8000-000000000105', 'vegan')) AS u (user_id, code)
  JOIN food_types f ON f.code = u.code
ON CONFLICT (user_id, food_type_id) DO UPDATE SET created_at = EXCLUDED.created_at;

-- ------------------------------------------------------------------ vendor
-- NIP and IBAN are format-valid placeholders, not real accounts.
INSERT INTO vendors (id, user_id, name, legal_name, tax_id, description, contact_phone, contact_email, status,
                     offers_pickup, offers_delivery, accepts_cash, delivery_fee, min_order_amount,
                     delivery_radius_km, commission_rate, bank_account, approved_by, approved_at,
                     created_at, updated_at, deleted_at)
VALUES
    ('00000000-0000-7000-8000-000000000201', '00000000-0000-7000-8000-000000000102', 'Wiktor''s Burger Truck',
     'Wiktor Vendor Gastronomia', '0000000000', 'Smash burgers from a food truck in the city centre.',
     '+48500000102', 'vendor@example.com', 'active',
     true, true, true, 7.00, 20.00, 5.0, 12.50, 'PL00000000000000000000000000',
     '00000000-0000-7000-8000-000000000101', '2026-01-06 10:00:00+00',
     '2026-01-05 09:06:00+00', '2026-01-06 10:00:00+00', NULL)
ON CONFLICT (id) DO UPDATE SET
    user_id = EXCLUDED.user_id, name = EXCLUDED.name, legal_name = EXCLUDED.legal_name, tax_id = EXCLUDED.tax_id,
    description = EXCLUDED.description, contact_phone = EXCLUDED.contact_phone,
    contact_email = EXCLUDED.contact_email, status = EXCLUDED.status, offers_pickup = EXCLUDED.offers_pickup,
    offers_delivery = EXCLUDED.offers_delivery, accepts_cash = EXCLUDED.accepts_cash,
    delivery_fee = EXCLUDED.delivery_fee, min_order_amount = EXCLUDED.min_order_amount,
    delivery_radius_km = EXCLUDED.delivery_radius_km, commission_rate = EXCLUDED.commission_rate,
    bank_account = EXCLUDED.bank_account, approved_by = EXCLUDED.approved_by, approved_at = EXCLUDED.approved_at,
    created_at = EXCLUDED.created_at, updated_at = EXCLUDED.updated_at, deleted_at = EXCLUDED.deleted_at;

INSERT INTO vendor_food_types (vendor_id, food_type_id)
SELECT '00000000-0000-7000-8000-000000000201', id FROM food_types WHERE code IN ('burgers', 'polish')
ON CONFLICT DO NOTHING;

INSERT INTO vendor_locations (id, vendor_id, name, kind, address_line, city, postal_code, latitude, longitude,
                              is_active, created_at, updated_at)
VALUES
    ('00000000-0000-7000-8000-000000000301', '00000000-0000-7000-8000-000000000201', 'Plac Centralny',
     'fixed_point', 'Plac Centralny 1', 'Kraków', '31-002', 50.061430, 19.936580, true,
     '2026-01-05 09:07:00+00', '2026-01-05 09:07:00+00'),
    ('00000000-0000-7000-8000-000000000302', '00000000-0000-7000-8000-000000000201', 'Kampus - stop',
     'route_stop', 'ul. Studencka 2', 'Kraków', '30-060', 50.067870, 19.912430, true,
     '2026-01-05 09:07:00+00', '2026-01-05 09:07:00+00')
ON CONFLICT (id) DO UPDATE SET
    vendor_id = EXCLUDED.vendor_id, name = EXCLUDED.name, kind = EXCLUDED.kind,
    address_line = EXCLUDED.address_line, city = EXCLUDED.city, postal_code = EXCLUDED.postal_code,
    latitude = EXCLUDED.latitude, longitude = EXCLUDED.longitude, is_active = EXCLUDED.is_active,
    created_at = EXCLUDED.created_at, updated_at = EXCLUDED.updated_at;

INSERT INTO vehicles (id, vendor_id, type, name, registration_no, is_active, created_at, updated_at)
VALUES
    ('00000000-0000-7000-8000-000000000401', '00000000-0000-7000-8000-000000000201', 'food_truck', 'Truck 1',
     'KR 00000', true, '2026-01-05 09:08:00+00', '2026-01-05 09:08:00+00'),
    ('00000000-0000-7000-8000-000000000402', '00000000-0000-7000-8000-000000000201', 'bike', 'Delivery bike',
     NULL, true, '2026-01-05 09:08:00+00', '2026-01-05 09:08:00+00')
ON CONFLICT (id) DO UPDATE SET
    vendor_id = EXCLUDED.vendor_id, type = EXCLUDED.type, name = EXCLUDED.name,
    registration_no = EXCLUDED.registration_no, is_active = EXCLUDED.is_active,
    created_at = EXCLUDED.created_at, updated_at = EXCLUDED.updated_at;

-- Mon-Fri 11:00-15:00 at Plac Centralny with the truck (...0501-0505); Saturday 12:00-18:00 at the campus (...0506).
INSERT INTO vendor_schedules (id, vendor_id, vendor_location_id, vehicle_id, weekday, start_time, end_time,
                              valid_from, valid_to, created_at, updated_at)
SELECT ('00000000-0000-7000-8000-00000000050' || s.n)::uuid, '00000000-0000-7000-8000-000000000201',
       s.location_id::uuid, '00000000-0000-7000-8000-000000000401', s.n, s.start_time::time, s.end_time::time,
       '2026-01-05', NULL, '2026-01-05 09:09:00+00', '2026-01-05 09:09:00+00'
  FROM (SELECT n, '00000000-0000-7000-8000-000000000301' AS location_id, '11:00' AS start_time, '15:00' AS end_time
          FROM generate_series(1, 5) AS n
        UNION ALL
        SELECT 6, '00000000-0000-7000-8000-000000000302', '12:00', '18:00') AS s
ON CONFLICT (id) DO UPDATE SET
    vendor_id = EXCLUDED.vendor_id, vendor_location_id = EXCLUDED.vendor_location_id,
    vehicle_id = EXCLUDED.vehicle_id, weekday = EXCLUDED.weekday, start_time = EXCLUDED.start_time,
    end_time = EXCLUDED.end_time, valid_from = EXCLUDED.valid_from, valid_to = EXCLUDED.valid_to,
    created_at = EXCLUDED.created_at, updated_at = EXCLUDED.updated_at;

INSERT INTO couriers (id, user_id, vendor_id, vehicle_id, status, is_available, created_at, updated_at, deleted_at)
VALUES
    ('00000000-0000-7000-8000-000000000601', '00000000-0000-7000-8000-000000000103',
     '00000000-0000-7000-8000-000000000201', '00000000-0000-7000-8000-000000000402', 'active', true,
     '2026-01-05 09:11:00+00', '2026-01-05 09:11:00+00', NULL)
ON CONFLICT (id) DO UPDATE SET
    user_id = EXCLUDED.user_id, vendor_id = EXCLUDED.vendor_id, vehicle_id = EXCLUDED.vehicle_id,
    status = EXCLUDED.status, is_available = EXCLUDED.is_available, created_at = EXCLUDED.created_at,
    updated_at = EXCLUDED.updated_at, deleted_at = EXCLUDED.deleted_at;

-- ----------------------------------------------------------------- catalog
INSERT INTO menu_categories (id, vendor_id, name, sort_order, is_active, created_at, updated_at)
VALUES
    ('00000000-0000-7000-8000-000000000701', '00000000-0000-7000-8000-000000000201', 'Burgers', 10, true,
     '2026-01-05 09:12:00+00', '2026-01-05 09:12:00+00'),
    ('00000000-0000-7000-8000-000000000702', '00000000-0000-7000-8000-000000000201', 'Drinks',  20, true,
     '2026-01-05 09:12:00+00', '2026-01-05 09:12:00+00')
ON CONFLICT (id) DO UPDATE SET
    vendor_id = EXCLUDED.vendor_id, name = EXCLUDED.name, sort_order = EXCLUDED.sort_order,
    is_active = EXCLUDED.is_active, created_at = EXCLUDED.created_at, updated_at = EXCLUDED.updated_at;

INSERT INTO menu_items (id, vendor_id, category_id, food_type_id, name, description, price, currency, vat_rate,
                        is_available, created_at, updated_at, deleted_at)
VALUES
    ('00000000-0000-7000-8000-000000000801', '00000000-0000-7000-8000-000000000201',
     '00000000-0000-7000-8000-000000000701', (SELECT id FROM food_types WHERE code = 'burgers'),
     'Classic burger', 'Beef, onion, pickles, house sauce.', 29.00, 'PLN', 8.00, true,
     '2026-01-05 09:13:00+00', '2026-01-05 09:13:00+00', NULL),
    ('00000000-0000-7000-8000-000000000802', '00000000-0000-7000-8000-000000000201',
     '00000000-0000-7000-8000-000000000701', (SELECT id FROM food_types WHERE code = 'burgers'),
     'Cheeseburger', 'Beef, cheddar, onion, pickles.', 32.00, 'PLN', 8.00, true,
     '2026-01-05 09:13:00+00', '2026-01-05 09:13:00+00', NULL),
    ('00000000-0000-7000-8000-000000000803', '00000000-0000-7000-8000-000000000201',
     '00000000-0000-7000-8000-000000000702', (SELECT id FROM food_types WHERE code = 'coffee'),
     'Lemonade', 'Homemade, 0.4 l.', 12.00, 'PLN', 8.00, true,
     '2026-01-05 09:13:00+00', '2026-01-05 09:13:00+00', NULL),
    -- removed from the menu: soft-deleted
    ('00000000-0000-7000-8000-000000000804', '00000000-0000-7000-8000-000000000201',
     '00000000-0000-7000-8000-000000000701', (SELECT id FROM food_types WHERE code = 'burgers'),
     'Winter special', 'Seasonal burger, no longer sold.', 35.00, 'PLN', 8.00, false,
     '2026-01-05 09:13:00+00', '2026-01-08 10:00:00+00', '2026-01-08 10:00:00+00')
ON CONFLICT (id) DO UPDATE SET
    vendor_id = EXCLUDED.vendor_id, category_id = EXCLUDED.category_id, food_type_id = EXCLUDED.food_type_id,
    name = EXCLUDED.name, description = EXCLUDED.description, price = EXCLUDED.price,
    currency = EXCLUDED.currency, vat_rate = EXCLUDED.vat_rate, is_available = EXCLUDED.is_available,
    created_at = EXCLUDED.created_at, updated_at = EXCLUDED.updated_at, deleted_at = EXCLUDED.deleted_at;

INSERT INTO menu_item_allergens (menu_item_id, allergen_id)
SELECT m.menu_item_id::uuid, a.id
  FROM (VALUES ('00000000-0000-7000-8000-000000000801', 'gluten'),
               ('00000000-0000-7000-8000-000000000801', 'sesame'),
               ('00000000-0000-7000-8000-000000000801', 'mustard'),
               ('00000000-0000-7000-8000-000000000802', 'gluten'),
               ('00000000-0000-7000-8000-000000000802', 'sesame'),
               ('00000000-0000-7000-8000-000000000802', 'milk'),
               ('00000000-0000-7000-8000-000000000804', 'gluten')) AS m (menu_item_id, code)
  JOIN allergens a ON a.code = m.code
ON CONFLICT DO NOTHING;

INSERT INTO stock_levels (id, menu_item_id, vendor_location_id, stock_date, quantity_total, quantity_reserved,
                          quantity_sold, created_at, updated_at)
VALUES
    ('00000000-0000-7000-8000-000000001201', '00000000-0000-7000-8000-000000000801',
     '00000000-0000-7000-8000-000000000301', '2026-01-12', 60, 0, 2,
     '2026-01-12 08:00:00+00', '2026-01-12 11:30:00+00'),
    ('00000000-0000-7000-8000-000000001202', '00000000-0000-7000-8000-000000000802',
     '00000000-0000-7000-8000-000000000301', '2026-01-12', 40, 1, 0,
     '2026-01-12 08:00:00+00', '2026-01-12 11:40:00+00')
ON CONFLICT (id) DO UPDATE SET
    menu_item_id = EXCLUDED.menu_item_id, vendor_location_id = EXCLUDED.vendor_location_id,
    stock_date = EXCLUDED.stock_date, quantity_total = EXCLUDED.quantity_total,
    quantity_reserved = EXCLUDED.quantity_reserved, quantity_sold = EXCLUDED.quantity_sold,
    created_at = EXCLUDED.created_at, updated_at = EXCLUDED.updated_at;

INSERT INTO offers (id, vendor_id, menu_item_id, title, description, offer_price, quantity_limit, quantity_sold,
                    starts_at, ends_at, status, created_at, updated_at)
VALUES
    ('00000000-0000-7000-8000-000000000901', '00000000-0000-7000-8000-000000000201',
     '00000000-0000-7000-8000-000000000802', 'Lunch deal: cheeseburger', 'Weekday lunch price.', 25.00, 20, 1,
     '2026-01-12 10:00:00+00', '2026-01-12 14:00:00+00', 'active',
     '2026-01-11 18:00:00+00', '2026-01-12 11:40:00+00')
ON CONFLICT (id) DO UPDATE SET
    vendor_id = EXCLUDED.vendor_id, menu_item_id = EXCLUDED.menu_item_id, title = EXCLUDED.title,
    description = EXCLUDED.description, offer_price = EXCLUDED.offer_price,
    quantity_limit = EXCLUDED.quantity_limit, quantity_sold = EXCLUDED.quantity_sold,
    starts_at = EXCLUDED.starts_at, ends_at = EXCLUDED.ends_at, status = EXCLUDED.status,
    created_at = EXCLUDED.created_at, updated_at = EXCLUDED.updated_at;

-- ----------------------------------------------------------- carts, orders
INSERT INTO carts (id, user_id, vendor_id, status, expires_at, created_at, updated_at)
VALUES
    -- Celina's cart, turned into order ...1501
    ('00000000-0000-7000-8000-000000001301', '00000000-0000-7000-8000-000000000104',
     '00000000-0000-7000-8000-000000000201', 'converted', NULL,
     '2026-01-12 11:25:00+00', '2026-01-12 11:30:00+00'),
    -- Emma's open cart
    ('00000000-0000-7000-8000-000000001302', '00000000-0000-7000-8000-000000000105',
     '00000000-0000-7000-8000-000000000201', 'open', '2026-01-13 11:00:00+00',
     '2026-01-12 12:00:00+00', '2026-01-12 12:00:00+00')
ON CONFLICT (id) DO UPDATE SET
    user_id = EXCLUDED.user_id, vendor_id = EXCLUDED.vendor_id, status = EXCLUDED.status,
    expires_at = EXCLUDED.expires_at, created_at = EXCLUDED.created_at, updated_at = EXCLUDED.updated_at;

INSERT INTO cart_items (id, cart_id, menu_item_id, offer_id, quantity, note, created_at, updated_at)
VALUES
    ('00000000-0000-7000-8000-000000001401', '00000000-0000-7000-8000-000000001301',
     '00000000-0000-7000-8000-000000000801', NULL, 2, NULL, '2026-01-12 11:25:00+00', '2026-01-12 11:25:00+00'),
    ('00000000-0000-7000-8000-000000001402', '00000000-0000-7000-8000-000000001302',
     '00000000-0000-7000-8000-000000000803', NULL, 1, 'No ice, please', '2026-01-12 12:00:00+00', '2026-01-12 12:00:00+00')
ON CONFLICT (id) DO UPDATE SET
    cart_id = EXCLUDED.cart_id, menu_item_id = EXCLUDED.menu_item_id, offer_id = EXCLUDED.offer_id,
    quantity = EXCLUDED.quantity, note = EXCLUDED.note,
    created_at = EXCLUDED.created_at, updated_at = EXCLUDED.updated_at;

INSERT INTO orders (id, order_number, user_id, vendor_id, cart_id, vendor_location_id, user_location_id,
                    fulfillment_type, status, payment_method, payment_status,
                    subtotal, discount_total, delivery_fee, total, currency,
                    scheduled_for, customer_note, cancel_reason,
                    placed_at, accepted_at, ready_at, completed_at, cancelled_at, created_at, updated_at)
VALUES
    ('00000000-0000-7000-8000-000000001501', 'SZ-260112-0001', '00000000-0000-7000-8000-000000000104',
     '00000000-0000-7000-8000-000000000201', '00000000-0000-7000-8000-000000001301',
     '00000000-0000-7000-8000-000000000301', '00000000-0000-7000-8000-000000001002',
     'delivery', 'completed', 'online_blik', 'paid',
     58.00, 0.00, 7.00, 65.00, 'PLN',
     NULL, 'Please call when you are downstairs.', NULL,
     '2026-01-12 11:30:00+00', '2026-01-12 11:32:00+00', '2026-01-12 11:50:00+00', '2026-01-12 12:10:00+00', NULL,
     '2026-01-12 11:30:00+00', '2026-01-12 12:10:00+00'),
    ('00000000-0000-7000-8000-000000001502', 'SZ-260112-0002', '00000000-0000-7000-8000-000000000105',
     '00000000-0000-7000-8000-000000000201', NULL,
     '00000000-0000-7000-8000-000000000301', NULL,
     'pickup', 'ready', 'card_on_pickup', 'unpaid',
     25.00, 0.00, 0.00, 25.00, 'PLN',
     NULL, NULL, NULL,
     '2026-01-12 11:40:00+00', '2026-01-12 11:41:00+00', '2026-01-12 11:55:00+00', NULL, NULL,
     '2026-01-12 11:40:00+00', '2026-01-12 11:55:00+00')
ON CONFLICT (id) DO UPDATE SET
    order_number = EXCLUDED.order_number, user_id = EXCLUDED.user_id, vendor_id = EXCLUDED.vendor_id,
    cart_id = EXCLUDED.cart_id, vendor_location_id = EXCLUDED.vendor_location_id,
    user_location_id = EXCLUDED.user_location_id, fulfillment_type = EXCLUDED.fulfillment_type,
    status = EXCLUDED.status, payment_method = EXCLUDED.payment_method,
    payment_status = EXCLUDED.payment_status, subtotal = EXCLUDED.subtotal,
    discount_total = EXCLUDED.discount_total, delivery_fee = EXCLUDED.delivery_fee, total = EXCLUDED.total,
    currency = EXCLUDED.currency, scheduled_for = EXCLUDED.scheduled_for,
    customer_note = EXCLUDED.customer_note, cancel_reason = EXCLUDED.cancel_reason,
    placed_at = EXCLUDED.placed_at, accepted_at = EXCLUDED.accepted_at, ready_at = EXCLUDED.ready_at,
    completed_at = EXCLUDED.completed_at, cancelled_at = EXCLUDED.cancelled_at,
    created_at = EXCLUDED.created_at, updated_at = EXCLUDED.updated_at;

INSERT INTO order_items (id, order_id, menu_item_id, offer_id, item_name, unit_price, vat_rate, quantity,
                         line_total, note, created_at, updated_at)
VALUES
    ('00000000-0000-7000-8000-000000001601', '00000000-0000-7000-8000-000000001501',
     '00000000-0000-7000-8000-000000000801', NULL, 'Classic burger', 29.00, 8.00, 2, 58.00, NULL,
     '2026-01-12 11:30:00+00', '2026-01-12 11:30:00+00'),
    ('00000000-0000-7000-8000-000000001602', '00000000-0000-7000-8000-000000001502',
     '00000000-0000-7000-8000-000000000802', '00000000-0000-7000-8000-000000000901',
     'Cheeseburger', 25.00, 8.00, 1, 25.00, 'No onion',
     '2026-01-12 11:40:00+00', '2026-01-12 11:40:00+00')
ON CONFLICT (id) DO UPDATE SET
    order_id = EXCLUDED.order_id, menu_item_id = EXCLUDED.menu_item_id, offer_id = EXCLUDED.offer_id,
    item_name = EXCLUDED.item_name, unit_price = EXCLUDED.unit_price, vat_rate = EXCLUDED.vat_rate,
    quantity = EXCLUDED.quantity, line_total = EXCLUDED.line_total, note = EXCLUDED.note,
    created_at = EXCLUDED.created_at, updated_at = EXCLUDED.updated_at;

INSERT INTO order_status_history (id, order_id, from_status, to_status, changed_by, note, created_at)
VALUES
    ('00000000-0000-7000-8000-000000001701', '00000000-0000-7000-8000-000000001501', NULL, 'pending',
     '00000000-0000-7000-8000-000000000104', NULL, '2026-01-12 11:30:00+00'),
    ('00000000-0000-7000-8000-000000001702', '00000000-0000-7000-8000-000000001501', 'pending', 'accepted',
     '00000000-0000-7000-8000-000000000102', NULL, '2026-01-12 11:32:00+00'),
    ('00000000-0000-7000-8000-000000001703', '00000000-0000-7000-8000-000000001501', 'accepted', 'preparing',
     '00000000-0000-7000-8000-000000000102', NULL, '2026-01-12 11:33:00+00'),
    ('00000000-0000-7000-8000-000000001704', '00000000-0000-7000-8000-000000001501', 'preparing', 'ready',
     '00000000-0000-7000-8000-000000000102', NULL, '2026-01-12 11:50:00+00'),
    ('00000000-0000-7000-8000-000000001705', '00000000-0000-7000-8000-000000001501', 'ready', 'out_for_delivery',
     '00000000-0000-7000-8000-000000000103', NULL, '2026-01-12 11:55:00+00'),
    ('00000000-0000-7000-8000-000000001706', '00000000-0000-7000-8000-000000001501', 'out_for_delivery', 'completed',
     '00000000-0000-7000-8000-000000000103', NULL, '2026-01-12 12:10:00+00'),
    ('00000000-0000-7000-8000-000000001707', '00000000-0000-7000-8000-000000001502', NULL, 'pending',
     '00000000-0000-7000-8000-000000000105', NULL, '2026-01-12 11:40:00+00'),
    ('00000000-0000-7000-8000-000000001708', '00000000-0000-7000-8000-000000001502', 'pending', 'accepted',
     '00000000-0000-7000-8000-000000000102', NULL, '2026-01-12 11:41:00+00'),
    ('00000000-0000-7000-8000-000000001709', '00000000-0000-7000-8000-000000001502', 'accepted', 'preparing',
     '00000000-0000-7000-8000-000000000102', NULL, '2026-01-12 11:42:00+00'),
    ('00000000-0000-7000-8000-000000001710', '00000000-0000-7000-8000-000000001502', 'preparing', 'ready',
     '00000000-0000-7000-8000-000000000102', NULL, '2026-01-12 11:55:00+00')
ON CONFLICT (id) DO UPDATE SET
    order_id = EXCLUDED.order_id, from_status = EXCLUDED.from_status, to_status = EXCLUDED.to_status,
    changed_by = EXCLUDED.changed_by, note = EXCLUDED.note, created_at = EXCLUDED.created_at;

-- Not a real hash: dev has no pickup-code secret, so the backend can never accept this code.
INSERT INTO pickup_codes (id, order_id, code_hash, expires_at, used_at, scanned_by, created_at, updated_at)
VALUES
    ('00000000-0000-7000-8000-000000001801', '00000000-0000-7000-8000-000000001502', 'dev-seed-not-a-real-hash',
     '2026-01-12 15:00:00+00', NULL, NULL, '2026-01-12 11:55:00+00', '2026-01-12 11:55:00+00')
ON CONFLICT (id) DO UPDATE SET
    order_id = EXCLUDED.order_id, code_hash = EXCLUDED.code_hash, expires_at = EXCLUDED.expires_at,
    used_at = EXCLUDED.used_at, scanned_by = EXCLUDED.scanned_by,
    created_at = EXCLUDED.created_at, updated_at = EXCLUDED.updated_at;

INSERT INTO deliveries (id, order_id, courier_id, vehicle_id, status, address_line, city, postal_code,
                        latitude, longitude, assigned_at, picked_up_at, delivered_at, failure_reason,
                        created_at, updated_at)
VALUES
    ('00000000-0000-7000-8000-000000001901', '00000000-0000-7000-8000-000000001501',
     '00000000-0000-7000-8000-000000000601', '00000000-0000-7000-8000-000000000402', 'delivered',
     'ul. Biurowa 5', 'Kraków', '30-001', 50.068740, 19.955020,
     '2026-01-12 11:45:00+00', '2026-01-12 11:55:00+00', '2026-01-12 12:10:00+00', NULL,
     '2026-01-12 11:30:00+00', '2026-01-12 12:10:00+00')
ON CONFLICT (id) DO UPDATE SET
    order_id = EXCLUDED.order_id, courier_id = EXCLUDED.courier_id, vehicle_id = EXCLUDED.vehicle_id,
    status = EXCLUDED.status, address_line = EXCLUDED.address_line, city = EXCLUDED.city,
    postal_code = EXCLUDED.postal_code, latitude = EXCLUDED.latitude, longitude = EXCLUDED.longitude,
    assigned_at = EXCLUDED.assigned_at, picked_up_at = EXCLUDED.picked_up_at,
    delivered_at = EXCLUDED.delivered_at, failure_reason = EXCLUDED.failure_reason,
    created_at = EXCLUDED.created_at, updated_at = EXCLUDED.updated_at;

-- ------------------------------------------------- payments and settlement
INSERT INTO payments (id, order_id, method, amount, currency, status, provider, provider_payment_id, paid_at,
                      failure_reason, created_at, updated_at)
VALUES
    ('00000000-0000-7000-8000-000000002001', '00000000-0000-7000-8000-000000001501', 'online_blik', 65.00, 'PLN',
     'paid', 'dev-stub', 'dev-stub-payment-0001', '2026-01-12 11:31:00+00', NULL,
     '2026-01-12 11:30:00+00', '2026-01-12 11:31:00+00')
ON CONFLICT (id) DO UPDATE SET
    order_id = EXCLUDED.order_id, method = EXCLUDED.method, amount = EXCLUDED.amount,
    currency = EXCLUDED.currency, status = EXCLUDED.status, provider = EXCLUDED.provider,
    provider_payment_id = EXCLUDED.provider_payment_id, paid_at = EXCLUDED.paid_at,
    failure_reason = EXCLUDED.failure_reason, created_at = EXCLUDED.created_at, updated_at = EXCLUDED.updated_at;

-- Week 12-18 Jan: one online order of 65.00; commission 12.5 % of the 58.00 subtotal = 7.25.
INSERT INTO payouts (id, vendor_id, period_start, period_end, gross_amount, commission_amount, cash_collected,
                     net_amount, status, bank_reference, paid_at, created_at, updated_at)
VALUES
    ('00000000-0000-7000-8000-000000002201', '00000000-0000-7000-8000-000000000201', '2026-01-12', '2026-01-18',
     65.00, 7.25, 0.00, 57.75, 'pending', NULL, NULL, '2026-01-19 06:00:00+00', '2026-01-19 06:00:00+00')
ON CONFLICT (id) DO UPDATE SET
    vendor_id = EXCLUDED.vendor_id, period_start = EXCLUDED.period_start, period_end = EXCLUDED.period_end,
    gross_amount = EXCLUDED.gross_amount, commission_amount = EXCLUDED.commission_amount,
    cash_collected = EXCLUDED.cash_collected, net_amount = EXCLUDED.net_amount, status = EXCLUDED.status,
    bank_reference = EXCLUDED.bank_reference, paid_at = EXCLUDED.paid_at,
    created_at = EXCLUDED.created_at, updated_at = EXCLUDED.updated_at;

INSERT INTO commissions (id, order_id, vendor_id, payout_id, rate, base_amount, amount, created_at, updated_at)
VALUES
    ('00000000-0000-7000-8000-000000002101', '00000000-0000-7000-8000-000000001501',
     '00000000-0000-7000-8000-000000000201', '00000000-0000-7000-8000-000000002201', 12.50, 58.00, 7.25,
     '2026-01-12 12:10:00+00', '2026-01-19 06:00:00+00')
ON CONFLICT (id) DO UPDATE SET
    order_id = EXCLUDED.order_id, vendor_id = EXCLUDED.vendor_id, payout_id = EXCLUDED.payout_id,
    rate = EXCLUDED.rate, base_amount = EXCLUDED.base_amount, amount = EXCLUDED.amount,
    created_at = EXCLUDED.created_at, updated_at = EXCLUDED.updated_at;

-- ----------------------------------------------------------- notifications
INSERT INTO notifications (id, user_id, order_id, type, channel, title, body, data, sent_at, read_at, created_at)
VALUES
    ('00000000-0000-7000-8000-000000002301', '00000000-0000-7000-8000-000000000104',
     '00000000-0000-7000-8000-000000001501', 'order_delivered', 'push', 'Smacznego!',
     'Your order SZ-260112-0001 has been delivered.', '{"screen": "order", "order_number": "SZ-260112-0001"}',
     '2026-01-12 12:10:05+00', '2026-01-12 12:15:00+00', '2026-01-12 12:10:00+00'),
    ('00000000-0000-7000-8000-000000002302', '00000000-0000-7000-8000-000000000105',
     '00000000-0000-7000-8000-000000001502', 'order_ready', 'push', 'Ready for pickup',
     'Order SZ-260112-0002 is waiting for you at Plac Centralny.', '{"screen": "pickup_code"}',
     '2026-01-12 11:55:05+00', NULL, '2026-01-12 11:55:00+00')
ON CONFLICT (id) DO UPDATE SET
    user_id = EXCLUDED.user_id, order_id = EXCLUDED.order_id, type = EXCLUDED.type, channel = EXCLUDED.channel,
    title = EXCLUDED.title, body = EXCLUDED.body, data = EXCLUDED.data, sent_at = EXCLUDED.sent_at,
    read_at = EXCLUDED.read_at, created_at = EXCLUDED.created_at;

ALTER TABLE user_locations    ENABLE TRIGGER USER;
ALTER TABLE user_availability ENABLE TRIGGER USER;
ALTER TABLE vendors           ENABLE TRIGGER USER;
ALTER TABLE vendor_locations  ENABLE TRIGGER USER;
ALTER TABLE vehicles          ENABLE TRIGGER USER;
ALTER TABLE vendor_schedules  ENABLE TRIGGER USER;
ALTER TABLE couriers          ENABLE TRIGGER USER;
ALTER TABLE menu_categories   ENABLE TRIGGER USER;
ALTER TABLE menu_items        ENABLE TRIGGER USER;
ALTER TABLE stock_levels      ENABLE TRIGGER USER;
ALTER TABLE offers            ENABLE TRIGGER USER;
ALTER TABLE carts             ENABLE TRIGGER USER;
ALTER TABLE cart_items        ENABLE TRIGGER USER;
ALTER TABLE orders            ENABLE TRIGGER USER;
ALTER TABLE order_items       ENABLE TRIGGER USER;
ALTER TABLE pickup_codes      ENABLE TRIGGER USER;
ALTER TABLE deliveries        ENABLE TRIGGER USER;
ALTER TABLE payments          ENABLE TRIGGER USER;
ALTER TABLE payouts           ENABLE TRIGGER USER;
ALTER TABLE commissions       ENABLE TRIGGER USER;
