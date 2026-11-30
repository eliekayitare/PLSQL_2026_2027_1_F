/* =====================================================================
   Rwanda Youth Employment & Labour Market Insights System
   Student : Rwigamba Irakoze Corban (20251SEN254)
   File    : 02_reference_data.sql
   Run as  : LFS_OWNER
   Purpose : Fill the reference tables, roles, permissions, business-rule
             parameters and the demo users.
   Sources : codes come from the NISR LFS codebooks (metadata.csv) and
             questionnaires shipped with the data. In Step 2 the codebooks
             are loaded and parsed, and a check confirms these names match.
   ===================================================================== */

SET DEFINE OFF

/* ---------------- provinces ---------------- */
INSERT INTO province VALUES (1, 'Kigali City');
INSERT INTO province VALUES (2, 'Southern Province');
INSERT INTO province VALUES (3, 'Western Province');
INSERT INTO province VALUES (4, 'Northern Province');
INSERT INTO province VALUES (5, 'Eastern Province');

/* ---------------- districts (code = province digit + district digit) ---------------- */
INSERT INTO district VALUES (11, 'Nyarugenge', 1);
INSERT INTO district VALUES (12, 'Gasabo',     1);
INSERT INTO district VALUES (13, 'Kicukiro',   1);
INSERT INTO district VALUES (21, 'Nyanza',     2);
INSERT INTO district VALUES (22, 'Gisagara',   2);
INSERT INTO district VALUES (23, 'Nyaruguru',  2);
INSERT INTO district VALUES (24, 'Huye',       2);
INSERT INTO district VALUES (25, 'Nyamagabe',  2);
INSERT INTO district VALUES (26, 'Ruhango',    2);
INSERT INTO district VALUES (27, 'Muhanga',    2);
INSERT INTO district VALUES (28, 'Kamonyi',    2);
INSERT INTO district VALUES (31, 'Karongi',    3);
INSERT INTO district VALUES (32, 'Rutsiro',    3);
INSERT INTO district VALUES (33, 'Rubavu',     3);
INSERT INTO district VALUES (34, 'Nyabihu',    3);
INSERT INTO district VALUES (35, 'Ngororero',  3);
INSERT INTO district VALUES (36, 'Rusizi',     3);
INSERT INTO district VALUES (37, 'Nyamasheke', 3);
INSERT INTO district VALUES (41, 'Rulindo',    4);
INSERT INTO district VALUES (42, 'Gakenke',    4);
INSERT INTO district VALUES (43, 'Musanze',    4);
INSERT INTO district VALUES (44, 'Burera',     4);
INSERT INTO district VALUES (45, 'Gicumbi',    4);
INSERT INTO district VALUES (51, 'Rwamagana',  5);
INSERT INTO district VALUES (52, 'Nyagatare',  5);
INSERT INTO district VALUES (53, 'Gatsibo',    5);
INSERT INTO district VALUES (54, 'Kayonza',    5);
INSERT INTO district VALUES (55, 'Kirehe',     5);
INSERT INTO district VALUES (56, 'Ngoma',      5);
INSERT INTO district VALUES (57, 'Bugesera',   5);

/* ---------------- education completed (NISR "attained") ----------------
   Meaning confirmed by cross-tabulating "attained" with the questionnaire
   question B02A (level attending/attended) and B02B (years completed). */
INSERT INTO education_level VALUES (1, 'None / incomplete primary', 1);
INSERT INTO education_level VALUES (2, 'Primary',                   2);
INSERT INTO education_level VALUES (3, 'Lower secondary',           3);
INSERT INTO education_level VALUES (4, 'Upper secondary',           4);
INSERT INTO education_level VALUES (5, 'University',                5);

/* ---------------- labour force status (NISR "status1") ---------------- */
INSERT INTO labour_status VALUES (1, 'Employed',               'Y');
INSERT INTO labour_status VALUES (2, 'Unemployed',             'Y');
INSERT INTO labour_status VALUES (3, 'Out of labour force',    'N');

/* ---------------- economic sectors (ISIC Rev.4 sections, NISR "indd03" codes 1-21) ---------------- */
INSERT INTO sector VALUES ( 1, 'A', 'Agriculture, forestry and fishing');
INSERT INTO sector VALUES ( 2, 'B', 'Mining and quarrying');
INSERT INTO sector VALUES ( 3, 'C', 'Manufacturing');
INSERT INTO sector VALUES ( 4, 'D', 'Electricity, gas and steam supply');
INSERT INTO sector VALUES ( 5, 'E', 'Water supply and waste management');
INSERT INTO sector VALUES ( 6, 'F', 'Construction');
INSERT INTO sector VALUES ( 7, 'G', 'Wholesale and retail trade');
INSERT INTO sector VALUES ( 8, 'H', 'Transportation and storage');
INSERT INTO sector VALUES ( 9, 'I', 'Accommodation and food services');
INSERT INTO sector VALUES (10, 'J', 'Information and communication');
INSERT INTO sector VALUES (11, 'K', 'Financial and insurance activities');
INSERT INTO sector VALUES (12, 'L', 'Real estate activities');
INSERT INTO sector VALUES (13, 'M', 'Professional, scientific and technical');
INSERT INTO sector VALUES (14, 'N', 'Administrative and support services');
INSERT INTO sector VALUES (15, 'O', 'Public administration and defence');
INSERT INTO sector VALUES (16, 'P', 'Education');
INSERT INTO sector VALUES (17, 'Q', 'Human health and social work');
INSERT INTO sector VALUES (18, 'R', 'Arts, entertainment and recreation');
INSERT INTO sector VALUES (19, 'S', 'Other service activities');
INSERT INTO sector VALUES (20, 'T', 'Households as employers (domestic work)');
INSERT INTO sector VALUES (21, 'U', 'Extraterritorial organizations');

/* ---------------- surveys ----------------
   weight_column = the ANNUAL weight in that file. 2017-2018 were bi-annual
   (weight = round weight, weight2 = annual); 2019 has only one weight
   which is already annual; from 2020 weight2 is the annual weight. */
INSERT INTO survey VALUES (2017, 'BI-ANNUAL', 2, 'weight2', 'labour_force_2017.csv', 'https://microdata.statistics.gov.rw/index.php/catalog', 'Education completed not in file: derived from b02a/b02b');
INSERT INTO survey VALUES (2018, 'BI-ANNUAL', 2, 'weight2', 'labour_force_2018.csv', 'https://microdata.statistics.gov.rw/index.php/catalog', 'Education completed not in file: derived from b02a/b02b');
INSERT INTO survey VALUES (2019, 'QUARTERLY', 4, 'weight',  'labour_force_2019.csv', 'https://microdata.statistics.gov.rw/index.php/catalog', 'No urban/rural column in file');
INSERT INTO survey VALUES (2020, 'QUARTERLY', 4, 'weight2', 'labour_force_2020.csv', 'https://microdata.statistics.gov.rw/index.php/catalog', 'Contains exact duplicate rows and missing pid');
INSERT INTO survey VALUES (2021, 'QUARTERLY', 4, 'weight2', 'labour_force_2021.csv', 'https://microdata.statistics.gov.rw/index.php/catalog', NULL);
INSERT INTO survey VALUES (2022, 'QUARTERLY', 4, 'weight2', 'labour_force_2022.csv', 'https://microdata.statistics.gov.rw/index.php/catalog', NULL);
INSERT INTO survey VALUES (2023, 'QUARTERLY', 4, 'weight2', 'labour_force_2023.csv', 'https://microdata.statistics.gov.rw/index.php/catalog', NULL);
INSERT INTO survey VALUES (2024, 'QUARTERLY', 4, 'weight2', 'labour_force_2024.csv', 'https://microdata.statistics.gov.rw/index.php/catalog/114/datafile/F8', 'Main year of the approved proposal; upper-case column names');
INSERT INTO survey VALUES (2025, 'QUARTERLY', 4, 'weight2', 'labour_force_2025.csv', 'https://microdata.statistics.gov.rw/index.php/catalog', 'Contains exact duplicate rows; no pid column');

/* ---------------- business-rule parameters ---------------- */
INSERT INTO system_parameter (param_code, num_value, min_allowed, max_allowed, description)
VALUES ('WORKING_AGE_MIN', 16, 14, 16,
        'Minimum age of the working-age population. 16 is used for every year so 2017-2019 (16+) and 2020+ (14+) are comparable.');
INSERT INTO system_parameter (param_code, num_value, min_allowed, max_allowed, description)
VALUES ('YOUTH_MIN_AGE', 16, 14, 20,
        'Youth lower age limit (Rwanda National Youth Policy and NISR "young" definition: 16-30).');
INSERT INTO system_parameter (param_code, num_value, min_allowed, max_allowed, description)
VALUES ('YOUTH_MAX_AGE', 30, 24, 35,
        'Youth upper age limit (Rwanda National Youth Policy and NISR "young" definition: 16-30).');
INSERT INTO system_parameter (param_code, num_value, min_allowed, max_allowed, description)
VALUES ('YOUTH_UR_ALERT_PCT', 20, 0, 100,
        'Create a warning when a youth unemployment rate (actual or predicted) is above this percentage.');
INSERT INTO system_parameter (param_code, num_value, min_allowed, max_allowed, description)
VALUES ('CASH_OUTLIER_RWF', 3000000, 100000, 100000000,
        'Monthly cash income above this value (RWF) is flagged as an outlier and excluded from income averages.');
INSERT INTO system_parameter (param_code, num_value, min_allowed, max_allowed, description)
VALUES ('MAX_REJECT_PCT', 5, 0, 100,
        'Create a warning when a load rejects more than this percentage of rows as INVALID.');
INSERT INTO system_parameter (param_code, num_value, min_allowed, max_allowed, description)
VALUES ('MAX_FAILED_LOGINS', 5, 1, 20,
        'An account is deactivated automatically after this many failed logins in a row.');

/* ---------------- roles ---------------- */
INSERT INTO app_role VALUES ('ADMIN',   'System Administrator',
  'Manages user accounts, roles, data imports, business-rule parameters and system history.');
INSERT INTO app_role VALUES ('ANALYST', 'Labour-Market Analyst',
  'Analyses employment indicators, runs forecasts and writes reports.');
INSERT INTO app_role VALUES ('OFFICER', 'Employment Officer',
  'Views approved reports, forecasts and alerts to plan employment programmes.');

/* ---------------- actions ---------------- */
INSERT INTO app_action VALUES ('USER_MANAGE',          'Create, update, activate or deactivate user accounts');
INSERT INTO app_action VALUES ('PARAM_UPDATE',         'Change a business-rule parameter');
INSERT INTO app_action VALUES ('DATA_LOAD',            'Load and clean a survey file');
INSERT INTO app_action VALUES ('LOAD_REPORT_VIEW',     'View the loaded / rejected report');
INSERT INTO app_action VALUES ('REJECT_VIEW',          'View rejected records and reasons');
INSERT INTO app_action VALUES ('AUDIT_VIEW',           'View the history (audit log)');
INSERT INTO app_action VALUES ('INDICATOR_VIEW',       'View employment indicators and charts');
INSERT INTO app_action VALUES ('REPORT_CREATE',        'Write and submit a report');
INSERT INTO app_action VALUES ('REPORT_REVIEW',        'Approve or reject a submitted report');
INSERT INTO app_action VALUES ('REPORT_VIEW_ALL',      'View reports in any status');
INSERT INTO app_action VALUES ('REPORT_VIEW_APPROVED', 'View approved reports only');
INSERT INTO app_action VALUES ('FORECAST_RUN',         'Run the prediction');
INSERT INTO app_action VALUES ('FORECAST_VIEW',        'View predictions');
INSERT INTO app_action VALUES ('ALERT_VIEW',           'View alerts');
INSERT INTO app_action VALUES ('ALERT_ACK',            'Acknowledge an alert');
INSERT INTO app_action VALUES ('AI_ASK',               'Ask the system a question in plain words');

/* ---------------- permissions (role -> action) ---------------- */
INSERT INTO role_permission (role_code, action_code)
SELECT 'ADMIN', action_code FROM app_action
WHERE  action_code IN ('USER_MANAGE','PARAM_UPDATE','DATA_LOAD','LOAD_REPORT_VIEW','REJECT_VIEW',
                       'AUDIT_VIEW','INDICATOR_VIEW','REPORT_REVIEW','REPORT_VIEW_ALL',
                       'REPORT_VIEW_APPROVED','FORECAST_VIEW','ALERT_VIEW','ALERT_ACK');
INSERT INTO role_permission (role_code, action_code)
SELECT 'ANALYST', action_code FROM app_action
WHERE  action_code IN ('LOAD_REPORT_VIEW','REJECT_VIEW','INDICATOR_VIEW','REPORT_CREATE',
                       'REPORT_VIEW_ALL','REPORT_VIEW_APPROVED','FORECAST_RUN','FORECAST_VIEW',
                       'ALERT_VIEW','ALERT_ACK','AI_ASK');
INSERT INTO role_permission (role_code, action_code)
SELECT 'OFFICER', action_code FROM app_action
WHERE  action_code IN ('REPORT_VIEW_APPROVED','FORECAST_VIEW','ALERT_VIEW','AI_ASK');

/* ---------------- demo users ----------------
   password_hash = SHA-256 of 'username:password' (never store plain text).
   Passwords for the demo:  admin / Admin@123,  analyst1 / Analyst@123,
   officer1 / Officer@123,  analyst2 / Analyst@123 (INACTIVE on purpose). */
INSERT INTO app_user (username, full_name, email, password_hash, role_code, is_active)
VALUES ('admin',    'System Administrator', 'admin@lfs.rw',
        STANDARD_HASH('admin:Admin@123', 'SHA256'),       'ADMIN',   'Y');
INSERT INTO app_user (username, full_name, email, password_hash, role_code, is_active)
VALUES ('analyst1', 'Aline Mukamana',       'analyst1@lfs.rw',
        STANDARD_HASH('analyst1:Analyst@123', 'SHA256'),  'ANALYST', 'Y');
INSERT INTO app_user (username, full_name, email, password_hash, role_code, is_active)
VALUES ('officer1', 'Jean Habimana',        'officer1@lfs.rw',
        STANDARD_HASH('officer1:Officer@123', 'SHA256'),  'OFFICER', 'Y');
INSERT INTO app_user (username, full_name, email, password_hash, role_code, is_active)
VALUES ('analyst2', 'Eric Niyonsenga',      'analyst2@lfs.rw',
        STANDARD_HASH('analyst2:Analyst@123', 'SHA256'),  'ANALYST', 'N');

COMMIT;

/* ---------------- verification ---------------- */
SELECT 'PROVINCE' AS table_name, COUNT(*) AS row_count FROM province        UNION ALL
SELECT 'DISTRICT',               COUNT(*)              FROM district        UNION ALL
SELECT 'EDUCATION_LEVEL',        COUNT(*)              FROM education_level UNION ALL
SELECT 'LABOUR_STATUS',          COUNT(*)              FROM labour_status   UNION ALL
SELECT 'SECTOR',                 COUNT(*)              FROM sector          UNION ALL
SELECT 'SURVEY',                 COUNT(*)              FROM survey          UNION ALL
SELECT 'SYSTEM_PARAMETER',       COUNT(*)              FROM system_parameter UNION ALL
SELECT 'APP_ROLE',               COUNT(*)              FROM app_role        UNION ALL
SELECT 'APP_ACTION',             COUNT(*)              FROM app_action      UNION ALL
SELECT 'ROLE_PERMISSION',        COUNT(*)              FROM role_permission UNION ALL
SELECT 'APP_USER',               COUNT(*)              FROM app_user;

SELECT u.username, r.role_name, u.is_active
FROM   app_user u JOIN app_role r ON r.role_code = u.role_code
ORDER  BY u.user_id;
