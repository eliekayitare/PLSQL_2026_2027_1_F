-- =====================================================================
-- 11_documentation.sql   (run as CLIMATE_DEV)   SAFE TO RE-RUN
-- Puts the WHY of every table inside the database (COMMENT ON TABLE) and creates two views
-- for the instructor's questions:
--   v_table_overview     every table, why it exists, and how many PK / FK / UNIQUE / CHECK it has
--   v_constraints_report every constraint with its columns, the table it points to, and the CHECK rule
-- Needs: all tables created (01 to 07, 09 optional).
-- =====================================================================

COMMENT ON TABLE ROLES IS 'The four user roles (admin, agronomist, cooperative manager, field agent). Every permission check starts here.';
COMMENT ON TABLE APP_USERS IS 'Everyone who can use the system, with role, language and ACTIVE or INACTIVE status (rule 1).';
COMMENT ON TABLE DISTRICTS IS 'Districts where sites are located. Scope for agronomists and field agents.';
COMMENT ON TABLE COOPERATIVES IS 'Cooperatives that own sites. Scope for cooperative managers (rule 2).';
COMMENT ON TABLE COOPERATIVE_USERS IS 'Links each cooperative manager to their one cooperative so they only see their own data (rule 2).';
COMMENT ON TABLE USER_DISTRICTS IS 'The districts each agronomist or field agent looks after. Decides who sees and who is called.';
COMMENT ON TABLE CROPS IS 'Coffee and tea. Thresholds differ per crop.';
COMMENT ON TABLE SITES IS 'The 20 monitored places with coordinates, crop and cooperative. Weather is stored per site.';
COMMENT ON TABLE CROP_THRESHOLDS IS 'The limits per crop, weather variable and severity, set by agronomists (rules 4 and 7).';
COMMENT ON TABLE WEATHER_DAILY IS 'Cleaned daily weather for every site, about 43,780 rows. The main fact table for analysis.';
COMMENT ON TABLE PREDICTIONS IS 'Forecast values per site with the method used, to compare methods and raise predicted alerts.';
COMMENT ON TABLE ALERTS IS 'One alert per crossed threshold, with severity, status and the value that caused it (rules 4 and 5).';
COMMENT ON TABLE ALERT_ACTIONS IS 'What people did about an alert. At least one is needed before an alert can be resolved (rule 5).';
COMMENT ON TABLE ADVISORIES IS 'Written advice linked to an alert. Must be approved by an agronomist before publishing (rule 6).';
COMMENT ON TABLE MESSAGE_TEMPLATES IS 'Short messages per severity in Kinyarwanda, English and French for the phone tasks.';
COMMENT ON TABLE CONTACT_TASKS IS 'Phone-call tasks for field agents and managers, with escalation when not done in time (rule 8).';
COMMENT ON TABLE AUDIT_LOG IS 'History: who changed what and when, for every important change and decision.';
COMMENT ON TABLE STG_WEATHER_JSON IS 'Staging: the raw JSON files exactly as downloaded, before any cleaning.';
COMMENT ON TABLE STG_WEATHER_RAW IS 'Staging: the JSON unpacked into plain text rows, still uncleaned.';
COMMENT ON TABLE EXT_SITES_RAW IS 'External table: a live window onto the sites_raw.csv file, still uncleaned.';
COMMENT ON TABLE LOAD_REPORT IS 'One line per loading step: rows read, loaded and rejected.';
COMMENT ON TABLE REJECTED_ROWS IS 'Every row refused during loading, with the reason. Nothing is silently dropped.';
COMMENT ON TABLE DATA_FIXES IS 'Every row repaired during loading, with what was fixed. The counterpart of REJECTED_ROWS.';

CREATE OR REPLACE VIEW v_table_overview AS
SELECT t.table_name,
       c.comments AS why_this_table_exists,
       (SELECT COUNT(*) FROM user_constraints x WHERE x.table_name = t.table_name AND x.constraint_type = 'P') AS pk,
       (SELECT COUNT(*) FROM user_constraints x WHERE x.table_name = t.table_name AND x.constraint_type = 'R') AS fk,
       (SELECT COUNT(*) FROM user_constraints x WHERE x.table_name = t.table_name AND x.constraint_type = 'U') AS uq,
       (SELECT COUNT(*) FROM user_constraints x
        WHERE  x.table_name = t.table_name AND x.constraint_type = 'C'
        AND    x.constraint_name NOT LIKE 'SYS\_C%' ESCAPE '\') AS chk
FROM   user_tables t
LEFT   JOIN user_tab_comments c ON c.table_name = t.table_name
WHERE  t.table_name NOT LIKE 'BIN$%';

CREATE OR REPLACE VIEW v_constraints_report AS
SELECT c.table_name,
       DECODE(c.constraint_type, 'P', 'PK', 'R', 'FK', 'U', 'UNIQUE', 'C', 'CHECK') AS constraint_type,
       c.constraint_name,
       (SELECT LISTAGG(cc.column_name, ', ') WITHIN GROUP (ORDER BY cc.position)
        FROM   user_cons_columns cc
        WHERE  cc.constraint_name = c.constraint_name AND cc.table_name = c.table_name) AS columns_involved,
       r.table_name AS references_table,
       c.search_condition_vc AS check_rule
FROM   user_constraints c
LEFT   JOIN user_constraints r ON r.constraint_name = c.r_constraint_name
WHERE  c.constraint_type IN ('P', 'R', 'U', 'C')
AND    NOT (c.constraint_type = 'C' AND c.constraint_name LIKE 'SYS\_C%' ESCAPE '\')
AND    c.table_name NOT LIKE 'BIN$%';

-- CHECK 1: compile errors. EMPTY = good.
SELECT name, type, line, text FROM user_errors ORDER BY name, type, sequence;

-- CHECK 2: THE INSTRUCTOR'S QUERY. Every table with its reason and its key counts.
SELECT table_name, pk, fk, uq, chk, why_this_table_exists FROM v_table_overview ORDER BY table_name;

-- CHECK 3: the full list of PK, FK and CHECK constraints (UNIQUE too), ordered by table.
SELECT table_name, constraint_type, constraint_name, columns_involved, references_table, check_rule
FROM   v_constraints_report
ORDER  BY table_name, DECODE(constraint_type, 'PK', 1, 'FK', 2, 'UNIQUE', 3, 4), constraint_name;

-- 1. Confirm ZERO invalid packages, triggers, or views
SELECT object_type, object_name, status
FROM   user_objects
WHERE  status <> 'VALID'
ORDER  BY object_type, object_name;

-- 2. Confirm exact object counts (expect 23 tables, 9 views, 6 packages, 8 triggers)
SELECT object_type, COUNT(*) AS total
FROM   user_objects
WHERE  object_type IN ('TABLE', 'VIEW', 'PACKAGE', 'PACKAGE BODY', 'TRIGGER')
GROUP  BY object_type
ORDER  BY object_type;

-- 3. Verify documentation & constraint dictionary views (from 11_documentation.sql)
SELECT COUNT(*) AS documented_tables FROM v_table_overview WHERE table_comment IS NOT NULL;
SELECT constraint_type, COUNT(*) AS total FROM v_constraints_report GROUP BY constraint_type;

-- 4. Run the demo script for scripts 09 & 10
@sql/demo/03_advisories_thresholds_audit.sql

-- 5. Smoke-test all 6 analytical views (from 12_analytics.sql)
SELECT * FROM v_site_year_summary WHERE ROWNUM <= 5;
SELECT * FROM v_heat_days_by_site_year WHERE ROWNUM <= 5;
SELECT * FROM v_heavy_rain_days_by_site_year WHERE ROWNUM <= 5;
SELECT * FROM v_monthly_rain_by_crop WHERE ROWNUM <= 5;
SELECT * FROM v_open_critical_alerts WHERE ROWNUM <= 5;
SELECT * FROM v_alert_response WHERE ROWNUM <= 5;