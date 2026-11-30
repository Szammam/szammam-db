-- Creates roles, database, schema and default privileges. Runs ONCE per environment, as a superuser,
-- before Flyway. Used by the Docker init script (local dev) and by CI. On shared servers a DBA runs it.
--
--   psql -v ON_ERROR_STOP=1 -v owner_password='...' -v app_password='...' -d postgres -f db/bootstrap/bootstrap.sql
--
-- Roles:
--   szammam_owner     owns all objects; Flyway connects as this role
--   szammam_app       the backend connects as this role: data only, no DDL
--   szammam_readonly  group role for reporting / support (grant it to personal logins)

CREATE ROLE szammam_owner    LOGIN PASSWORD :'owner_password';
CREATE ROLE szammam_app      LOGIN PASSWORD :'app_password';
CREATE ROLE szammam_readonly NOLOGIN;

CREATE DATABASE szammam OWNER szammam_owner ENCODING 'UTF8' TEMPLATE template0;

\connect szammam

REVOKE ALL ON DATABASE szammam FROM PUBLIC;
GRANT CONNECT ON DATABASE szammam TO szammam_app, szammam_readonly;
GRANT TEMPORARY ON DATABASE szammam TO szammam_app;
ALTER DATABASE szammam SET timezone = 'UTC';

CREATE SCHEMA app AUTHORIZATION szammam_owner;
GRANT USAGE ON SCHEMA app TO szammam_app, szammam_readonly;

ALTER ROLE szammam_owner IN DATABASE szammam SET search_path = app, public;
ALTER ROLE szammam_app   IN DATABASE szammam SET search_path = app, public;

-- Everything Flyway (as szammam_owner) creates in "app" is usable by the backend without GRANTs in migrations.
ALTER DEFAULT PRIVILEGES FOR ROLE szammam_owner IN SCHEMA app
    GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO szammam_app;
ALTER DEFAULT PRIVILEGES FOR ROLE szammam_owner IN SCHEMA app
    GRANT USAGE, SELECT ON SEQUENCES TO szammam_app;
ALTER DEFAULT PRIVILEGES FOR ROLE szammam_owner IN SCHEMA app
    GRANT EXECUTE ON FUNCTIONS TO szammam_app;
ALTER DEFAULT PRIVILEGES FOR ROLE szammam_owner IN SCHEMA app
    GRANT SELECT ON TABLES TO szammam_readonly;
