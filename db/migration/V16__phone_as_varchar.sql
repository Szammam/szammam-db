-- V16: store E.164 phone numbers as varchar(20) instead of the phone_e164 domain.
-- Same reason as V15: Hibernate's ddl-auto=validate reports domain columns as DISTINCT and refuses to start the app,
-- and it expects a plain String column (VARCHAR). The E.164 format check is kept on each table.
-- Existing rows already hold E.164 numbers, so the USING cast is lossless.

ALTER TABLE users ALTER COLUMN phone_number TYPE varchar(20) USING phone_number::varchar(20);
ALTER TABLE users ADD CONSTRAINT users_phone_number_format_chk CHECK (phone_number ~ '^\+[1-9][0-9]{6,14}$');

ALTER TABLE otp_codes ALTER COLUMN phone_number TYPE varchar(20) USING phone_number::varchar(20);
ALTER TABLE otp_codes ADD CONSTRAINT otp_codes_phone_number_format_chk CHECK (phone_number ~ '^\+[1-9][0-9]{6,14}$');

ALTER TABLE vendors ALTER COLUMN contact_phone TYPE varchar(20) USING contact_phone::varchar(20);
ALTER TABLE vendors ADD CONSTRAINT vendors_contact_phone_format_chk CHECK (contact_phone ~ '^\+[1-9][0-9]{6,14}$');

DROP DOMAIN phone_e164;
