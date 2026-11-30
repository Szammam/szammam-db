-- V6: OWNER role. The platform owner signs in to the partners panel, has every ADMIN right, is the only one
-- who grants or revokes ADMIN, and approves an ADMIN's change of their own e-mail. The first OWNER is created
-- by the backend on startup from its configuration; OWNER is never granted through the API.

INSERT INTO roles (id, code, name) VALUES (5, 'OWNER', 'Owner');
