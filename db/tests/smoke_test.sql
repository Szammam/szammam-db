-- Smoke test for the schema. Run as the APPLICATION role (szammam_app) so privileges are tested too.
-- Runs in one transaction and rolls back: leaves no data behind. Independent of the dev seed
-- (uses phone numbers +48600...), so it passes with or without seed data.
--
--   scripts/db-test.sh                         (local Docker)
--   psql -d szammam -U szammam_app -v ON_ERROR_STOP=1 -f db/tests/smoke_test.sql
--
-- Add a happy-path line and a must_fail line here for every new rule in the schema.
\set QUIET on
\pset tuples_only on
BEGIN;
SET LOCAL search_path = app, public;

CREATE FUNCTION pg_temp.must_fail(label text, stmt text, expected_state text) RETURNS void
LANGUAGE plpgsql AS $$
BEGIN
    BEGIN
        EXECUTE stmt;
    EXCEPTION WHEN OTHERS THEN
        IF SQLSTATE = expected_state THEN
            RAISE NOTICE 'ok   rejected: %', label;
            RETURN;
        END IF;
        RAISE EXCEPTION 'FAIL %: expected SQLSTATE %, got % (%)', label, expected_state, SQLSTATE, SQLERRM;
    END;
    RAISE EXCEPTION 'FAIL %: statement was accepted', label;
END;
$$;

-- ---------------------------------------------------------------- happy path
INSERT INTO users (id, full_name, phone_number, email, status) VALUES
    ('00000000-0000-7000-8000-00000000f001', 'Test Admin',    '+48600000001', 'Test.Admin@Example.com', 'active'),
    ('00000000-0000-7000-8000-00000000f002', 'Test Customer', '+48600000002', NULL, 'pending');

INSERT INTO user_roles (user_id, role_id, granted_by)
SELECT '00000000-0000-7000-8000-00000000f002', id, '00000000-0000-7000-8000-00000000f001'
  FROM roles WHERE code = 'CUSTOMER';

UPDATE users SET status = 'active', phone_verified_at = now()
 WHERE id = '00000000-0000-7000-8000-00000000f002';

DO $$
BEGIN
    ASSERT (SELECT count(*) FROM roles) = 5, 'expected the 5 reference roles';
    ASSERT (SELECT string_agg(code, ',' ORDER BY id) FROM roles) = 'ADMIN,VENDOR,COURIER,CUSTOMER,OWNER',
           'role ids/codes changed';
    ASSERT (SELECT substr(id::text, 15, 1) FROM users WHERE id = '00000000-0000-7000-8000-00000000f001') = '7';
    ASSERT (SELECT substr(uuidv7()::text, 15, 1)) = '7', 'uuidv7() is not producing version 7 UUIDs';
    ASSERT (SELECT status FROM users WHERE id = '00000000-0000-7000-8000-00000000f002') = 'active';
    ASSERT (SELECT locale FROM users WHERE id = '00000000-0000-7000-8000-00000000f002') = 'pl', 'default locale';
    RAISE NOTICE 'ok   happy path: users, roles, user_roles';
END;
$$;

-- ------------------------------------------- happy path: V2..V7 (sessions, devices, audit, profile changes)
INSERT INTO otp_codes (phone_number, code_hash, purpose, expires_at)
VALUES ('+48600000003', 'hash', 'login', now() + interval '5 minutes');
INSERT INTO devices (id, user_id, platform, push_token)
VALUES ('00000000-0000-7000-8000-00000000f101', '00000000-0000-7000-8000-00000000f002', 'android', 'push-f101');
INSERT INTO refresh_tokens (user_id, device_id, client_type, token_hash, expires_at)
VALUES ('00000000-0000-7000-8000-00000000f002', '00000000-0000-7000-8000-00000000f101', 'mobile',
        repeat('a', 64), now() + interval '30 days');
INSERT INTO audit_logs (actor_user_id, action, entity_type, entity_id, new_values)
VALUES ('00000000-0000-7000-8000-00000000f001', 'update', 'users', '00000000-0000-7000-8000-00000000f002', '{"x": 1}');
INSERT INTO profile_changes (user_id, field, new_value, confirmation, token_hash, expires_at)
VALUES ('00000000-0000-7000-8000-00000000f002', 'email', 'new@example.com', 'email_link', repeat('b', 64),
        now() + interval '1 day');
UPDATE profile_changes SET status = 'confirmed', decided_at = now()
 WHERE user_id = '00000000-0000-7000-8000-00000000f002';
INSERT INTO profile_changes (user_id, field, new_value, confirmation, expires_at)
VALUES ('00000000-0000-7000-8000-00000000f002', 'email', 'newer@example.com', 'owner_approval', now() + interval '1 day');
DO $$ BEGIN RAISE NOTICE 'ok   happy path: otp_codes, devices, refresh_tokens, audit_logs, profile_changes'; END; $$;

-- V14: the admin panel has its own client type.
INSERT INTO refresh_tokens (user_id, client_type, token_hash, expires_at)
VALUES ('00000000-0000-7000-8000-00000000f001', 'admin', repeat('d', 64), now() + interval '7 days');
DO $$ BEGIN
    ASSERT (SELECT string_agg(e::text, ',' ORDER BY e) FROM unnest(enum_range(NULL::client_type)) e)
         = 'partners,mobile,landing,admin', 'expected the 4 client types';
    RAISE NOTICE 'ok   happy path: admin refresh token';
END; $$;

-- ------------------------------------------- happy path: V8..V13 (tier 2)
-- Ids: f003/f004 users (owners of vendor A/B), f201/f202 vendors, f301/f302 vendor locations, f401 vehicle,
-- f402 courier, f501 category, f601/f602 menu items (A/B), f701 offer, f801 user location, f901/f902 carts,
-- fa01 order, fb01 payout, fc01 payment.
INSERT INTO users (id, full_name, phone_number, status) VALUES
    ('00000000-0000-7000-8000-00000000f003', 'Test Vendor A', '+48600000003', 'active'),
    ('00000000-0000-7000-8000-00000000f004', 'Test Vendor B', '+48600000004', 'active');

-- Dictionaries are edited by admins through the backend, so the app role may write them.
INSERT INTO food_types (code, name_en, name_pl) VALUES ('smoke_test', 'Smoke test', 'Test');

INSERT INTO user_locations (id, user_id, label, address_line, city, postal_code, is_default)
VALUES ('00000000-0000-7000-8000-00000000f801', '00000000-0000-7000-8000-00000000f002', 'Home',
        'ul. Testowa 1', 'Kraków', '30-003', true);
INSERT INTO user_availability (user_id, user_location_id, weekday, start_time, end_time)
VALUES ('00000000-0000-7000-8000-00000000f002', '00000000-0000-7000-8000-00000000f801', 1, '12:00', '13:00');
INSERT INTO user_allergens (user_id, allergen_id)
SELECT '00000000-0000-7000-8000-00000000f002', id FROM allergens WHERE code = 'milk';
INSERT INTO user_food_types (user_id, food_type_id)
SELECT '00000000-0000-7000-8000-00000000f002', id FROM food_types WHERE code = 'smoke_test';

INSERT INTO vendors (id, user_id, name, contact_phone, commission_rate, offers_delivery, tax_id) VALUES
    ('00000000-0000-7000-8000-00000000f201', '00000000-0000-7000-8000-00000000f003', 'Vendor A', '+48600000003',
     10.00, true, '1111111111'),
    ('00000000-0000-7000-8000-00000000f202', '00000000-0000-7000-8000-00000000f004', 'Vendor B', '+48600000004',
     10.00, false, NULL);
INSERT INTO vendor_food_types (vendor_id, food_type_id)
SELECT '00000000-0000-7000-8000-00000000f201', id FROM food_types WHERE code = 'smoke_test';
INSERT INTO vendor_locations (id, vendor_id, name, kind, address_line, city, postal_code) VALUES
    ('00000000-0000-7000-8000-00000000f301', '00000000-0000-7000-8000-00000000f201', 'A point', 'fixed_point',
     'ul. A 1', 'Kraków', '30-001'),
    ('00000000-0000-7000-8000-00000000f302', '00000000-0000-7000-8000-00000000f202', 'B point', 'route_stop',
     'ul. B 1', 'Kraków', '30-002');
INSERT INTO vehicles (id, vendor_id, type, name)
VALUES ('00000000-0000-7000-8000-00000000f401', '00000000-0000-7000-8000-00000000f201', 'bike', 'A bike');
INSERT INTO vendor_schedules (vendor_id, vendor_location_id, vehicle_id, weekday, start_time, end_time)
VALUES ('00000000-0000-7000-8000-00000000f201', '00000000-0000-7000-8000-00000000f301',
        '00000000-0000-7000-8000-00000000f401', 1, '11:00', '15:00');
INSERT INTO couriers (id, user_id, vendor_id, vehicle_id, is_available)
VALUES ('00000000-0000-7000-8000-00000000f402', '00000000-0000-7000-8000-00000000f004',
        '00000000-0000-7000-8000-00000000f201', '00000000-0000-7000-8000-00000000f401', true);

INSERT INTO menu_categories (id, vendor_id, name)
VALUES ('00000000-0000-7000-8000-00000000f501', '00000000-0000-7000-8000-00000000f201', 'Mains');
INSERT INTO menu_items (id, vendor_id, category_id, name, price, vat_rate) VALUES
    ('00000000-0000-7000-8000-00000000f601', '00000000-0000-7000-8000-00000000f201',
     '00000000-0000-7000-8000-00000000f501', 'Item A', 20.00, 8.00),
    ('00000000-0000-7000-8000-00000000f602', '00000000-0000-7000-8000-00000000f202', NULL, 'Item B', 15.00, 8.00);
INSERT INTO menu_item_allergens (menu_item_id, allergen_id)
SELECT '00000000-0000-7000-8000-00000000f601', id FROM allergens WHERE code = 'gluten';
INSERT INTO stock_levels (menu_item_id, vendor_location_id, stock_date, quantity_total) VALUES
    ('00000000-0000-7000-8000-00000000f601', '00000000-0000-7000-8000-00000000f301', '2026-01-12', 10),
    ('00000000-0000-7000-8000-00000000f601', NULL,                                   '2026-01-12', 10);
INSERT INTO offers (id, vendor_id, menu_item_id, title, offer_price, quantity_limit, starts_at, ends_at, status)
VALUES ('00000000-0000-7000-8000-00000000f701', '00000000-0000-7000-8000-00000000f201',
        '00000000-0000-7000-8000-00000000f601', 'Deal', 18.00, 5, now(), now() + interval '2 hours', 'active');

INSERT INTO carts (id, user_id, vendor_id) VALUES
    ('00000000-0000-7000-8000-00000000f901', '00000000-0000-7000-8000-00000000f002', '00000000-0000-7000-8000-00000000f201'),
    ('00000000-0000-7000-8000-00000000f902', '00000000-0000-7000-8000-00000000f002', '00000000-0000-7000-8000-00000000f202');
INSERT INTO cart_items (cart_id, menu_item_id, offer_id, quantity)
VALUES ('00000000-0000-7000-8000-00000000f901', '00000000-0000-7000-8000-00000000f601',
        '00000000-0000-7000-8000-00000000f701', 2);
UPDATE carts SET status = 'converted' WHERE id = '00000000-0000-7000-8000-00000000f901';

INSERT INTO orders (id, order_number, user_id, vendor_id, cart_id, vendor_location_id, user_location_id,
                    fulfillment_type, payment_method, subtotal, delivery_fee, total)
VALUES ('00000000-0000-7000-8000-00000000fa01', 'SMOKE-0001', '00000000-0000-7000-8000-00000000f002',
        '00000000-0000-7000-8000-00000000f201', '00000000-0000-7000-8000-00000000f901',
        '00000000-0000-7000-8000-00000000f301', '00000000-0000-7000-8000-00000000f801',
        'delivery', 'online_card', 36.00, 5.00, 41.00);
INSERT INTO order_items (order_id, menu_item_id, offer_id, item_name, unit_price, vat_rate, quantity, line_total)
VALUES ('00000000-0000-7000-8000-00000000fa01', '00000000-0000-7000-8000-00000000f601',
        '00000000-0000-7000-8000-00000000f701', 'Item A', 18.00, 8.00, 2, 36.00);
INSERT INTO order_status_history (order_id, from_status, to_status, changed_by) VALUES
    ('00000000-0000-7000-8000-00000000fa01', NULL,      'pending',  '00000000-0000-7000-8000-00000000f002'),
    ('00000000-0000-7000-8000-00000000fa01', 'pending', 'accepted', '00000000-0000-7000-8000-00000000f003');
UPDATE orders SET status = 'accepted', accepted_at = now() WHERE id = '00000000-0000-7000-8000-00000000fa01';
INSERT INTO pickup_codes (order_id, code_hash, expires_at)
VALUES ('00000000-0000-7000-8000-00000000fa01', 'hash', now() + interval '1 hour');
INSERT INTO deliveries (order_id, courier_id, status, address_line, city, postal_code, assigned_at)
VALUES ('00000000-0000-7000-8000-00000000fa01', '00000000-0000-7000-8000-00000000f402', 'assigned',
        'ul. Testowa 1', 'Kraków', '30-003', now());

INSERT INTO payments (id, order_id, method, amount, status, paid_at)
VALUES ('00000000-0000-7000-8000-00000000fc01', '00000000-0000-7000-8000-00000000fa01', 'online_card', 41.00,
        'paid', now());
INSERT INTO refunds (payment_id, amount, reason, requested_by)
VALUES ('00000000-0000-7000-8000-00000000fc01', 5.00, 'Late delivery', '00000000-0000-7000-8000-00000000f001');
INSERT INTO payouts (id, vendor_id, period_start, period_end, gross_amount, commission_amount, cash_collected, net_amount)
VALUES ('00000000-0000-7000-8000-00000000fb01', '00000000-0000-7000-8000-00000000f201', '2026-01-12', '2026-01-18',
        41.00, 3.60, 0, 37.40);
INSERT INTO commissions (order_id, vendor_id, payout_id, rate, base_amount, amount)
VALUES ('00000000-0000-7000-8000-00000000fa01', '00000000-0000-7000-8000-00000000f201',
        '00000000-0000-7000-8000-00000000fb01', 10.00, 36.00, 3.60);
INSERT INTO notifications (user_id, order_id, type, channel, title, body)
VALUES ('00000000-0000-7000-8000-00000000f002', '00000000-0000-7000-8000-00000000fa01', 'order_accepted', 'push',
        'Accepted', 'Your order was accepted.');
UPDATE notifications SET sent_at = now(), read_at = now() WHERE user_id = '00000000-0000-7000-8000-00000000f002';

DO $$
BEGIN
    ASSERT (SELECT count(*) FROM allergens) = 14, 'expected the 14 EU allergens';
    ASSERT (SELECT currency FROM orders WHERE id = '00000000-0000-7000-8000-00000000fa01') = 'PLN', 'default currency';
    ASSERT (SELECT payment_status FROM orders WHERE id = '00000000-0000-7000-8000-00000000fa01') = 'unpaid';
    RAISE NOTICE 'ok   happy path: customer profile, vendors, catalog, orders, payments, notifications';
END;
$$;

-- ---------------------------------------------------------- must be rejected
SELECT pg_temp.must_fail('second pending change of the same field',
    $$INSERT INTO profile_changes (user_id, field, new_value, confirmation, expires_at)
      VALUES ('00000000-0000-7000-8000-00000000f002', 'email', 'x@example.com', 'owner_approval', now() + interval '1 day')$$, '23505');
SELECT pg_temp.must_fail('e-mail link change without a token',
    $$INSERT INTO profile_changes (user_id, field, new_value, confirmation, expires_at)
      VALUES ('00000000-0000-7000-8000-00000000f002', 'full_name', 'X', 'email_link', now() + interval '1 day')$$, '23514');
SELECT pg_temp.must_fail('malformed e-mail in a profile change',
    $$INSERT INTO profile_changes (user_id, field, new_value, confirmation, expires_at)
      VALUES ('00000000-0000-7000-8000-00000000f002', 'email', 'nope', 'sms_otp', now() + interval '1 day')$$, '23514');
SELECT pg_temp.must_fail('refresh token without a client type',
    $$INSERT INTO refresh_tokens (user_id, token_hash, expires_at)
      VALUES ('00000000-0000-7000-8000-00000000f002', repeat('c', 64), now() + interval '1 day')$$, '23502');
SELECT pg_temp.must_fail('refresh token with an unknown client type',
    $$INSERT INTO refresh_tokens (user_id, client_type, token_hash, expires_at)
      VALUES ('00000000-0000-7000-8000-00000000f002', 'backoffice', repeat('e', 64), now() + interval '1 day')$$, '22P02');
SELECT pg_temp.must_fail('duplicate push token',
    $$INSERT INTO devices (user_id, platform, push_token)
      VALUES ('00000000-0000-7000-8000-00000000f002', 'ios', 'push-f101')$$, '23505');
SELECT pg_temp.must_fail('otp code expiring before it was created',
    $$INSERT INTO otp_codes (phone_number, code_hash, purpose, expires_at)
      VALUES ('+48600000003', 'h', 'login', now() - interval '1 minute')$$, '23514');
SELECT pg_temp.must_fail('app role editing the audit log',
    $$UPDATE audit_logs SET action = 'x'$$, '42501');
SELECT pg_temp.must_fail('app role deleting from the audit log',
    $$DELETE FROM audit_logs$$, '42501');
SELECT pg_temp.must_fail('duplicate phone among live users',
    $$INSERT INTO users (full_name, phone_number) VALUES ('Dup', '+48600000001')$$, '23505');
SELECT pg_temp.must_fail('e-mail differing only by letter case',
    $$INSERT INTO users (full_name, phone_number, email) VALUES ('Dup', '+48600000009', 'test.admin@example.com')$$, '23505');
SELECT pg_temp.must_fail('phone not in E.164 format',
    $$INSERT INTO users (full_name, phone_number) VALUES ('Bad', '600 000 009')$$, '23514');
SELECT pg_temp.must_fail('malformed e-mail',
    $$INSERT INTO users (full_name, phone_number, email) VALUES ('Bad', '+48600000009', 'not-an-email')$$, '23514');
SELECT pg_temp.must_fail('blank name',
    $$INSERT INTO users (full_name, phone_number) VALUES ('   ', '+48600000009')$$, '23514');
SELECT pg_temp.must_fail('unknown status',
    $$UPDATE users SET status = 'deleted' WHERE id = '00000000-0000-7000-8000-00000000f002'$$, '22P02');
SELECT pg_temp.must_fail('same role twice',
    $$INSERT INTO user_roles (user_id, role_id) VALUES ('00000000-0000-7000-8000-00000000f002', 4)$$, '23505');
SELECT pg_temp.must_fail('role that does not exist',
    $$INSERT INTO user_roles (user_id, role_id) VALUES ('00000000-0000-7000-8000-00000000f002', 99)$$, '23503');
SELECT pg_temp.must_fail('app role adding a role',
    $$INSERT INTO roles (id, code, name) VALUES (9, 'HACKER', 'x')$$, '42501');
SELECT pg_temp.must_fail('app role reading migration history',
    $$SELECT * FROM flyway_schema_history$$, '42501');
SELECT pg_temp.must_fail('app role changing the schema',
    $$CREATE TABLE app.hack (id int)$$, '42501');

-- tier 2
SELECT pg_temp.must_fail('second default address',
    $$INSERT INTO user_locations (user_id, label, address_line, city, postal_code, is_default)
      VALUES ('00000000-0000-7000-8000-00000000f002', 'Work', 'ul. X 1', 'Kraków', '30-004', true)$$, '23505');
SELECT pg_temp.must_fail('weekday outside 1..7',
    $$INSERT INTO user_availability (user_id, weekday, start_time, end_time)
      VALUES ('00000000-0000-7000-8000-00000000f002', 8, '12:00', '13:00')$$, '23514');
SELECT pg_temp.must_fail('availability window ending before it starts',
    $$INSERT INTO user_availability (user_id, weekday, start_time, end_time)
      VALUES ('00000000-0000-7000-8000-00000000f002', 2, '13:00', '12:00')$$, '23514');
SELECT pg_temp.must_fail('second live vendor for one account',
    $$INSERT INTO vendors (user_id, name, contact_phone, commission_rate)
      VALUES ('00000000-0000-7000-8000-00000000f003', 'Vendor A2', '+48600000003', 10)$$, '23505');
SELECT pg_temp.must_fail('vendor offering neither pickup nor delivery',
    $$INSERT INTO vendors (user_id, name, contact_phone, commission_rate, offers_pickup)
      VALUES ('00000000-0000-7000-8000-00000000f001', 'Nothing', '+48600000001', 10, false)$$, '23514');
SELECT pg_temp.must_fail('malformed NIP',
    $$INSERT INTO vendors (user_id, name, contact_phone, commission_rate, tax_id)
      VALUES ('00000000-0000-7000-8000-00000000f001', 'Bad NIP', '+48600000001', 10, '123')$$, '23514');
SELECT pg_temp.must_fail('schedule at another vendor''s location',
    $$INSERT INTO vendor_schedules (vendor_id, vendor_location_id, weekday, start_time, end_time)
      VALUES ('00000000-0000-7000-8000-00000000f201', '00000000-0000-7000-8000-00000000f302', 2, '11:00', '15:00')$$,
    '23503');
SELECT pg_temp.must_fail('negative menu price',
    $$INSERT INTO menu_items (vendor_id, name, price, vat_rate)
      VALUES ('00000000-0000-7000-8000-00000000f201', 'Free money', -1, 8)$$, '23514');
SELECT pg_temp.must_fail('lowercase currency code',
    $$INSERT INTO menu_items (vendor_id, name, price, currency, vat_rate)
      VALUES ('00000000-0000-7000-8000-00000000f201', 'X', 1, 'pln', 8)$$, '23514');
SELECT pg_temp.must_fail('same allergen twice on an item',
    $$INSERT INTO menu_item_allergens (menu_item_id, allergen_id)
      SELECT '00000000-0000-7000-8000-00000000f601', id FROM allergens WHERE code = 'gluten'$$, '23505');
SELECT pg_temp.must_fail('second vendor-wide stock row for the same day',
    $$INSERT INTO stock_levels (menu_item_id, stock_date, quantity_total)
      VALUES ('00000000-0000-7000-8000-00000000f601', '2026-01-12', 5)$$, '23505');
SELECT pg_temp.must_fail('stock oversold',
    $$UPDATE stock_levels SET quantity_sold = 11
       WHERE menu_item_id = '00000000-0000-7000-8000-00000000f601' AND vendor_location_id IS NOT NULL$$, '23514');
SELECT pg_temp.must_fail('offer on another vendor''s item',
    $$INSERT INTO offers (vendor_id, menu_item_id, title, offer_price, starts_at, ends_at)
      VALUES ('00000000-0000-7000-8000-00000000f201', '00000000-0000-7000-8000-00000000f602', 'X', 1,
              now(), now() + interval '1 hour')$$, '23503');
SELECT pg_temp.must_fail('offer sold beyond its limit',
    $$UPDATE offers SET quantity_sold = 6 WHERE id = '00000000-0000-7000-8000-00000000f701'$$, '23514');
SELECT pg_temp.must_fail('second open cart at the same vendor',
    $$INSERT INTO carts (user_id, vendor_id)
      VALUES ('00000000-0000-7000-8000-00000000f002', '00000000-0000-7000-8000-00000000f202')$$, '23505');
SELECT pg_temp.must_fail('cart line with an offer for a different item',
    $$INSERT INTO cart_items (cart_id, menu_item_id, offer_id, quantity)
      VALUES ('00000000-0000-7000-8000-00000000f902', '00000000-0000-7000-8000-00000000f602',
              '00000000-0000-7000-8000-00000000f701', 1)$$, '23503');
SELECT pg_temp.must_fail('order total not matching its parts',
    $$INSERT INTO orders (order_number, user_id, vendor_id, fulfillment_type, payment_method, subtotal, total)
      VALUES ('SMOKE-X1', '00000000-0000-7000-8000-00000000f002', '00000000-0000-7000-8000-00000000f201',
              'pickup', 'online_card', 10, 11)$$, '23514');
SELECT pg_temp.must_fail('delivery order without an address',
    $$INSERT INTO orders (order_number, user_id, vendor_id, fulfillment_type, payment_method, subtotal, total)
      VALUES ('SMOKE-X2', '00000000-0000-7000-8000-00000000f002', '00000000-0000-7000-8000-00000000f201',
              'delivery', 'online_card', 10, 10)$$, '23514');
SELECT pg_temp.must_fail('cash on pickup for a delivery order',
    $$INSERT INTO orders (order_number, user_id, vendor_id, user_location_id, fulfillment_type, payment_method,
                          subtotal, total)
      VALUES ('SMOKE-X3', '00000000-0000-7000-8000-00000000f002', '00000000-0000-7000-8000-00000000f201',
              '00000000-0000-7000-8000-00000000f801', 'delivery', 'cash_on_pickup', 10, 10)$$, '23514');
SELECT pg_temp.must_fail('order from another customer''s cart',
    $$INSERT INTO orders (order_number, user_id, vendor_id, cart_id, fulfillment_type, payment_method, subtotal, total)
      VALUES ('SMOKE-X4', '00000000-0000-7000-8000-00000000f001', '00000000-0000-7000-8000-00000000f202',
              '00000000-0000-7000-8000-00000000f902', 'pickup', 'online_card', 10, 10)$$, '23503');
SELECT pg_temp.must_fail('duplicate order number',
    $$INSERT INTO orders (order_number, user_id, vendor_id, fulfillment_type, payment_method, subtotal, total)
      VALUES ('SMOKE-0001', '00000000-0000-7000-8000-00000000f002', '00000000-0000-7000-8000-00000000f201',
              'pickup', 'online_card', 10, 10)$$, '23505');
SELECT pg_temp.must_fail('order line total not equal to price x quantity',
    $$INSERT INTO order_items (order_id, menu_item_id, item_name, unit_price, vat_rate, quantity, line_total)
      VALUES ('00000000-0000-7000-8000-00000000fa01', '00000000-0000-7000-8000-00000000f601', 'Item A', 20, 8, 2, 30)$$,
    '23514');
SELECT pg_temp.must_fail('completed order without completed_at',
    $$UPDATE orders SET status = 'completed' WHERE id = '00000000-0000-7000-8000-00000000fa01'$$, '23514');
SELECT pg_temp.must_fail('second pickup code for an order',
    $$INSERT INTO pickup_codes (order_id, code_hash, expires_at)
      VALUES ('00000000-0000-7000-8000-00000000fa01', 'h2', now() + interval '1 hour')$$, '23505');
SELECT pg_temp.must_fail('delivered without delivered_at',
    $$UPDATE deliveries SET status = 'delivered' WHERE order_id = '00000000-0000-7000-8000-00000000fa01'$$, '23514');
SELECT pg_temp.must_fail('zero refund',
    $$INSERT INTO refunds (payment_id, amount, reason)
      VALUES ('00000000-0000-7000-8000-00000000fc01', 0, 'x')$$, '23514');
SELECT pg_temp.must_fail('commission settled in another vendor''s payout',
    $$UPDATE commissions SET vendor_id = '00000000-0000-7000-8000-00000000f202'
       WHERE order_id = '00000000-0000-7000-8000-00000000fa01'$$, '23503');
SELECT pg_temp.must_fail('app role deleting an order',
    $$DELETE FROM orders WHERE id = '00000000-0000-7000-8000-00000000fa01'$$, '42501');
SELECT pg_temp.must_fail('app role deleting an order line',
    $$DELETE FROM order_items$$, '42501');
SELECT pg_temp.must_fail('app role editing order status history',
    $$UPDATE order_status_history SET note = 'x'$$, '42501');
SELECT pg_temp.must_fail('app role deleting a payment',
    $$DELETE FROM payments$$, '42501');
SELECT pg_temp.must_fail('app role deleting a payout',
    $$DELETE FROM payouts$$, '42501');

-- ------------------------------------------------------------- soft delete
UPDATE users SET deleted_at = now() WHERE id = '00000000-0000-7000-8000-00000000f001';
INSERT INTO users (full_name, phone_number, email)
VALUES ('New owner of the number', '+48600000001', 'test.admin@example.com');
DO $$ BEGIN RAISE NOTICE 'ok   soft-deleted phone and e-mail can be reused'; END; $$;

DO $$ BEGIN RAISE NOTICE 'ALL CHECKS PASSED'; END; $$;
ROLLBACK;
