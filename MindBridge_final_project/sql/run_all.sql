-- Run as MINDBRIDGE with F5, after 00_setup_users.sql was run as SYSTEM.
-- Builds the whole system, loads the data and prepares the demo.
SET SERVEROUTPUT ON SIZE UNLIMITED
@@01_tables.sql
@@02_staging.sql
@@03_pkg_core.sql
@@04_pkg_predict.sql
@@05_pkg_loader.sql
@@06_triggers.sql
@@07_pkg_booking.sql
@@08_views.sql
@@09_pkg_app.sql
@@10_seed_base.sql
SELECT object_name, object_type, status FROM user_objects WHERE status <> 'VALID';
@@11_load_and_setup.sql
