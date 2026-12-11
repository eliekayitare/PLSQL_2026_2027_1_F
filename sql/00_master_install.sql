-- 00_master_install.sql
-- Master install script for SQL*Plus / SQL Developer
-- Student: Mpole Qketzia (29027)
-- Run as a user with CREATE TABLE/SEQUENCE/PROCEDURE/TRIGGER/VIEW/DIRECTORY privileges.

SET SERVEROUTPUT ON SIZE UNLIMITED;
SET DEFINE OFF;
SPOOL install_log.txt

PROMPT === 01_schema ===
@@01_schema.sql

PROMPT === 02_reference_data ===
@@02_reference_data.sql

PROMPT === 03_staging_external ===
@@03_staging_external.sql

PROMPT === 04_cleaning_load_pkg ===
@@04_cleaning_load_pkg.sql

PROMPT === 05_security_rules_pkg ===
@@05_security_rules_pkg.sql

PROMPT === 06_scoring_pkg ===
@@06_scoring_pkg.sql

PROMPT === 07_triggers ===
@@07_triggers.sql

PROMPT === 08_views_answers ===
@@08_views_answers.sql

PROMPT === 09_prediction_pkg ===
@@09_prediction_pkg.sql

PROMPT === 10_ai_ask_system ===
@@10_ai_ask_system.sql

PROMPT === 11_interface_pkg ===
@@11_interface_pkg.sql

PROMPT === 12_prediction_views ===
@@12_prediction_views.sql

SPOOL OFF
PROMPT Install complete. Review install_log.txt for errors.
