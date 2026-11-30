-- V14: admin panel surface. ADMIN and OWNER move from the partners panel (partners.szammam.pl, now VENDOR only)
-- to their own admin panel (admin.szammam.pl, /api/admin/v1). Its refresh tokens get their own client type, so a
-- token issued by one panel is never accepted by the other.
--
-- Existing 'partners' sessions of ADMIN / OWNER accounts are left as they are: the backend no longer accepts
-- them for those accounts, and they expire on their own.

ALTER TYPE client_type ADD VALUE IF NOT EXISTS 'admin';

COMMENT ON COLUMN refresh_tokens.client_type IS
    'API surface that issued the token (partners, mobile, landing, admin); only that surface accepts it.';
