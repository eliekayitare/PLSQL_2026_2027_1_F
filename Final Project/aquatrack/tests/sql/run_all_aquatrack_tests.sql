SET SERVEROUTPUT ON
/*
 * File:    run_all_aquatrack_tests.sql
 * Purpose: Convenience runner executing all 12 AQUATRACK-owned SQL tests (BR1-BR11 + reconciliation/triggers)
 *          in a single SQL Developer F5 script run.
 * Run As:  AQUATRACK in SQL Developer (F5) after pkg_load.run_load
 */

@@test_br01_coordinates.sql
@@test_br02_install_year.sql
@@test_br03_one_open_request.sql
@@test_br04_role_permissions.sql
@@test_br05_citizen_district.sql
@@test_br06_closing_note.sql
@@test_br07_inactive_user.sql
@@test_br08_technician_district.sql
@@test_br09_imported_status_admin.sql
@@test_br10_audit_immutable.sql
@@test_br11_wpdx_import_locked.sql
@@test_reconciliation_and_triggers.sql
