-- New rejection codes found by profiling, plus demo application users.

UPDATE rejection_rules SET rule_description = 'Latitude or longitude is missing or not a number'
 WHERE rule_code = 'COORD_MISSING';
UPDATE rejection_rules SET rule_description = 'No species-level name, or name not found in the species table'
 WHERE rule_code = 'UNKNOWN_SPECIES';

INSERT INTO rejection_rules VALUES ('DATE_INCOMPLETE', 'Date is only a year, a year-month or a date range, not a single day');
INSERT INTO rejection_rules VALUES ('DATE_TOO_OLD',    'Date is before the earliest accepted year');
INSERT INTO rejection_rules VALUES ('LOAD_ERROR',      'Database error while inserting the record');

-- Demo accounts (rename if you like). Usernames must be UPPERCASE (ck_users_username).
INSERT INTO app_users (username, full_name, role_id, is_active) VALUES ('ADMIN1',      'Demo Data Admin',      1, 'Y');
INSERT INTO app_users (username, full_name, role_id, is_active) VALUES ('RANGER1',     'Demo Ranger',          2, 'Y');
INSERT INTO app_users (username, full_name, role_id, is_active) VALUES ('RESEARCHER1', 'Demo Researcher',      3, 'Y');
INSERT INTO app_users (username, full_name, role_id, is_active) VALUES ('OLDADMIN',    'Demo Inactive Admin',  1, 'N');
COMMIT;