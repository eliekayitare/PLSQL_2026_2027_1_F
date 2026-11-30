-- =====================================================================
-- 03_seed_users.sql   (run as CLIMATE_DEV)   SAFE TO RE-RUN
-- Demo accounts. Names and phone numbers are made up for the demo.
-- The admin is inserted first, so on a fresh schema it gets user_id 1,
-- which matches the instructor's example: pkg_load.run_load(p_user_id => 1)
-- A user is only inserted if its username does not exist yet.
-- =====================================================================

INSERT INTO app_users (username, full_name, phone, role_id, language, status)
SELECT 'admin1', 'Demo Admin', '+250-000-0001', r.role_id, 'EN', 'ACTIVE'
FROM roles r WHERE r.role_name = 'ADMIN'
AND NOT EXISTS (SELECT 1 FROM app_users WHERE username = 'admin1');

INSERT INTO app_users (username, full_name, phone, role_id, language, status)
SELECT 'agronomist1', 'Demo Agronomist', '+250-000-0002', r.role_id, 'EN', 'ACTIVE'
FROM roles r WHERE r.role_name = 'AGRONOMIST'
AND NOT EXISTS (SELECT 1 FROM app_users WHERE username = 'agronomist1');

INSERT INTO app_users (username, full_name, phone, role_id, language, status)
SELECT 'manager_huye', 'Demo Manager Huye', '+250-000-0003', r.role_id, 'RW', 'ACTIVE'
FROM roles r WHERE r.role_name = 'COOP_MANAGER'
AND NOT EXISTS (SELECT 1 FROM app_users WHERE username = 'manager_huye');

INSERT INTO app_users (username, full_name, phone, role_id, language, status)
SELECT 'manager_gicumbi', 'Demo Manager Gicumbi', '+250-000-0004', r.role_id, 'RW', 'ACTIVE'
FROM roles r WHERE r.role_name = 'COOP_MANAGER'
AND NOT EXISTS (SELECT 1 FROM app_users WHERE username = 'manager_gicumbi');

INSERT INTO app_users (username, full_name, phone, role_id, language, status)
SELECT 'agent_south', 'Demo Field Agent South', '+250-000-0005', r.role_id, 'RW', 'ACTIVE'
FROM roles r WHERE r.role_name = 'FIELD_AGENT'
AND NOT EXISTS (SELECT 1 FROM app_users WHERE username = 'agent_south');

INSERT INTO app_users (username, full_name, phone, role_id, language, status)
SELECT 'agent_north', 'Demo Field Agent North', '+250-000-0006', r.role_id, 'RW', 'ACTIVE'
FROM roles r WHERE r.role_name = 'FIELD_AGENT'
AND NOT EXISTS (SELECT 1 FROM app_users WHERE username = 'agent_north');

-- An account that was switched off: used to prove inactive users are blocked.
INSERT INTO app_users (username, full_name, phone, role_id, language, status)
SELECT 'agronomist_old', 'Demo Inactive Agronomist', '+250-000-0007', r.role_id, 'EN', 'INACTIVE'
FROM roles r WHERE r.role_name = 'AGRONOMIST'
AND NOT EXISTS (SELECT 1 FROM app_users WHERE username = 'agronomist_old');

COMMIT;

-- CHECK: 7 users; admin1 should have user_id 1; agronomist_old is INACTIVE.
SELECT u.user_id, u.username, r.role_name, u.status
FROM app_users u JOIN roles r ON r.role_id = u.role_id
ORDER BY u.user_id;
