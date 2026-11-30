-- V15: store ISO 4217 currency codes as varchar(3) instead of the currency_code domain.
-- Hibernate's ddl-auto=validate reports every domain column as DISTINCT and refuses to start the app,
-- and it expects a plain String column (VARCHAR), so the domain is replaced by varchar(3) plus the same
-- format check on each table.
-- Existing rows already hold 3-letter codes, so the USING cast is lossless.

ALTER TABLE menu_items ALTER COLUMN currency DROP DEFAULT;
ALTER TABLE menu_items ALTER COLUMN currency TYPE varchar(3) USING currency::varchar(3);
ALTER TABLE menu_items ALTER COLUMN currency SET DEFAULT 'PLN';
ALTER TABLE menu_items ADD CONSTRAINT menu_items_currency_format_chk CHECK (currency ~ '^[A-Z]{3}$');

ALTER TABLE orders ALTER COLUMN currency DROP DEFAULT;
ALTER TABLE orders ALTER COLUMN currency TYPE varchar(3) USING currency::varchar(3);
ALTER TABLE orders ALTER COLUMN currency SET DEFAULT 'PLN';
ALTER TABLE orders ADD CONSTRAINT orders_currency_format_chk CHECK (currency ~ '^[A-Z]{3}$');

ALTER TABLE payments ALTER COLUMN currency DROP DEFAULT;
ALTER TABLE payments ALTER COLUMN currency TYPE varchar(3) USING currency::varchar(3);
ALTER TABLE payments ALTER COLUMN currency SET DEFAULT 'PLN';
ALTER TABLE payments ADD CONSTRAINT payments_currency_format_chk CHECK (currency ~ '^[A-Z]{3}$');

DROP DOMAIN currency_code;
