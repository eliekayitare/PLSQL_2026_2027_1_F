-- =====================================================
-- FILE   : 01b_seed_users.sql
-- Project: CarbonWatch RW (INSY 8311 Final Project)
-- Author : Nurssah Ufitinema | ID: 29584
-- Purpose: Seed initial Citizen, Analyst, Admin, and Inactive test users
--          in APP_USERS so RBAC and Streamlit login work immediately.
-- Run as : LECTURER_USER (after 01_create_tables.sql)
-- =====================================================

MERGE INTO app_users u
USING (
    SELECT 'LECTURER_USER' AS db_username, 'Elie Kayitare (Admin)' AS full_name, 3 AS role_id, 'ACTIVE' AS account_status FROM dual
    UNION ALL
    SELECT 'NURSSAH_ADMIN', 'Nurssah Ufitinema (Admin)', 3, 'ACTIVE' FROM dual
    UNION ALL
    SELECT 'ANALYST_RWA', 'Jean Bosco (Analyst)', 2, 'ACTIVE' FROM dual
    UNION ALL
    SELECT 'CITIZEN_ALINE', 'Aline Uwase (Citizen)', 1, 'ACTIVE' FROM dual
    UNION ALL
    SELECT 'INACTIVE_TEST', 'Disabled Test Account', 2, 'INACTIVE' FROM dual
) s
ON (u.db_username = s.db_username)
WHEN NOT MATCHED THEN
    INSERT (db_username, full_name, role_id, account_status)
    VALUES (s.db_username, s.full_name, s.role_id, s.account_status);

COMMIT;

SELECT u.user_id, u.db_username, u.full_name, r.role_name, u.account_status
FROM app_users u
JOIN roles r ON r.role_id = u.role_id
ORDER BY u.user_id;
