-- =====================================================================
-- 06_seed_reference.sql   (run as CLIMATE_DEV, AFTER the load)   SAFE TO RE-RUN
-- Reference data the rules need: thresholds, who looks after which district,
-- and the message templates.
--
-- IMPORTANT, say this honestly in your report and demo:
--   * The threshold values below are ILLUSTRATIVE starting values chosen for this
--     project. A real agronomist must review and set them. That is exactly why the
--     system lets an AGRONOMIST change them (every change is logged).
--   * The Kinyarwanda message wording is a DRAFT. Have a Kinyarwanda speaker check it.
--   * Names and phone numbers of the demo users are made up.
-- Needs: 03_seed_users.sql and a completed load (districts and cooperatives exist).
-- =====================================================================

-- ---------- 1. Thresholds: 2 crops x 3 variables x 3 severities = 18 rows ----------
--   TEMP_MAX ABOVE = heat stress     RAIN_MM ABOVE = heavy rain (disease, erosion)
--   TEMP_MIN BELOW = cold nights
INSERT INTO crop_thresholds (crop_id, variable, severity, direction, limit_value, updated_by)
SELECT c.crop_id, t.variable, t.severity, t.direction, t.limit_value,
       (SELECT user_id FROM app_users WHERE username = 'agronomist1')
FROM   crops c
JOIN  (SELECT 'COFFEE' crop, 'TEMP_MAX' variable, 'WATCH'    severity, 'ABOVE' direction, 28 limit_value FROM dual UNION ALL
       SELECT 'COFFEE', 'TEMP_MAX', 'WARNING',  'ABOVE', 30 FROM dual UNION ALL
       SELECT 'COFFEE', 'TEMP_MAX', 'CRITICAL', 'ABOVE', 32 FROM dual UNION ALL
       SELECT 'COFFEE', 'RAIN_MM',  'WATCH',    'ABOVE', 30 FROM dual UNION ALL
       SELECT 'COFFEE', 'RAIN_MM',  'WARNING',  'ABOVE', 40 FROM dual UNION ALL
       SELECT 'COFFEE', 'RAIN_MM',  'CRITICAL', 'ABOVE', 60 FROM dual UNION ALL
       SELECT 'COFFEE', 'TEMP_MIN', 'WATCH',    'BELOW', 8  FROM dual UNION ALL
       SELECT 'COFFEE', 'TEMP_MIN', 'WARNING',  'BELOW', 6  FROM dual UNION ALL
       SELECT 'COFFEE', 'TEMP_MIN', 'CRITICAL', 'BELOW', 4  FROM dual UNION ALL
       SELECT 'TEA',    'TEMP_MAX', 'WATCH',    'ABOVE', 27 FROM dual UNION ALL
       SELECT 'TEA',    'TEMP_MAX', 'WARNING',  'ABOVE', 30 FROM dual UNION ALL
       SELECT 'TEA',    'TEMP_MAX', 'CRITICAL', 'ABOVE', 33 FROM dual UNION ALL
       SELECT 'TEA',    'RAIN_MM',  'WATCH',    'ABOVE', 30 FROM dual UNION ALL
       SELECT 'TEA',    'RAIN_MM',  'WARNING',  'ABOVE', 45 FROM dual UNION ALL
       SELECT 'TEA',    'RAIN_MM',  'CRITICAL', 'ABOVE', 70 FROM dual UNION ALL
       SELECT 'TEA',    'TEMP_MIN', 'WATCH',    'BELOW', 8  FROM dual UNION ALL
       SELECT 'TEA',    'TEMP_MIN', 'WARNING',  'BELOW', 6  FROM dual UNION ALL
       SELECT 'TEA',    'TEMP_MIN', 'CRITICAL', 'BELOW', 4  FROM dual) t
       ON t.crop = c.crop_name
WHERE  NOT EXISTS (SELECT 1 FROM crop_thresholds x
                   WHERE x.crop_id = c.crop_id AND x.variable = t.variable AND x.severity = t.severity);

-- ---------- 2. One more demo user: a field agent for the western districts ----------
INSERT INTO app_users (username, full_name, phone, role_id, language, status)
SELECT 'agent_west', 'Demo Field Agent West', '+250-000-0008', r.role_id, 'RW', 'ACTIVE'
FROM   roles r WHERE r.role_name = 'FIELD_AGENT'
AND    NOT EXISTS (SELECT 1 FROM app_users WHERE username = 'agent_west');

-- ---------- 3. Which districts each person looks after ----------
-- The agronomist covers every district (demo simplification).
INSERT INTO user_districts (user_id, district_id)
SELECT u.user_id, d.district_id
FROM   app_users u CROSS JOIN districts d
WHERE  u.username = 'agronomist1'
AND    NOT EXISTS (SELECT 1 FROM user_districts x WHERE x.user_id = u.user_id AND x.district_id = d.district_id);

-- Field agents, by region.
INSERT INTO user_districts (user_id, district_id)
SELECT u.user_id, d.district_id
FROM   app_users u
JOIN   (SELECT 'agent_south' uname, 'Huye' dname FROM dual UNION ALL
        SELECT 'agent_south', 'Nyaruguru' FROM dual UNION ALL
        SELECT 'agent_south', 'Gisagara'  FROM dual UNION ALL
        SELECT 'agent_south', 'Kamonyi'   FROM dual UNION ALL
        SELECT 'agent_south', 'Muhanga'   FROM dual UNION ALL
        SELECT 'agent_south', 'Nyamagabe' FROM dual UNION ALL
        SELECT 'agent_north', 'Gicumbi'   FROM dual UNION ALL
        SELECT 'agent_north', 'Rulindo'   FROM dual UNION ALL
        SELECT 'agent_north', 'Gakenke'   FROM dual UNION ALL
        SELECT 'agent_north', 'Musanze'   FROM dual UNION ALL
        SELECT 'agent_north', 'Burera'    FROM dual UNION ALL
        SELECT 'agent_west',  'Karongi'   FROM dual UNION ALL
        SELECT 'agent_west',  'Rutsiro'   FROM dual UNION ALL
        SELECT 'agent_west',  'Nyamasheke' FROM dual UNION ALL
        SELECT 'agent_west',  'Rusizi'    FROM dual UNION ALL
        SELECT 'agent_west',  'Ngororero' FROM dual UNION ALL
        SELECT 'agent_west',  'Nyabihu'   FROM dual UNION ALL
        SELECT 'agent_west',  'Rubavu'    FROM dual) a ON a.uname = u.username
JOIN   districts d ON d.district_name = a.dname
WHERE  NOT EXISTS (SELECT 1 FROM user_districts x WHERE x.user_id = u.user_id AND x.district_id = d.district_id);

-- Cooperative managers: each belongs to exactly one cooperative (rule 2).
INSERT INTO cooperative_users (user_id, cooperative_id)
SELECT u.user_id, c.cooperative_id
FROM   app_users u
JOIN   (SELECT 'manager_huye' uname, 'Huye Coffee Growers (sample)' cname FROM dual UNION ALL
        SELECT 'manager_gicumbi', 'Gicumbi Tea Growers (sample)' FROM dual) a ON a.uname = u.username
JOIN   cooperatives c ON c.cooperative_name = a.cname
WHERE  NOT EXISTS (SELECT 1 FROM cooperative_users x WHERE x.user_id = u.user_id AND x.cooperative_id = c.cooperative_id);

-- ---------- 4. Message templates (3 severities x 3 languages = 9 rows) ----------
-- {SITE} and {DETAIL} are replaced by the alert code later. Kept short, as for a text message.
INSERT INTO message_templates (severity, language, message_text)
SELECT t.severity, t.language, t.message_text
FROM  (SELECT 'WATCH' severity, 'EN' language, 'WATCH {SITE}: {DETAIL}. Keep monitoring your plots.' message_text FROM dual UNION ALL
       SELECT 'WARNING',  'EN', 'WARNING {SITE}: {DETAIL}. Take protective action today and report back to your field agent.' FROM dual UNION ALL
       SELECT 'CRITICAL', 'EN', 'CRITICAL {SITE}: {DETAIL}. Act now and call your field agent immediately.' FROM dual UNION ALL
       SELECT 'WATCH',    'FR', 'SURVEILLANCE {SITE} : {DETAIL}. Continuez à surveiller vos parcelles.' FROM dual UNION ALL
       SELECT 'WARNING',  'FR', 'ALERTE {SITE} : {DETAIL}. Prenez des mesures de protection aujourd''hui et informez votre agent de terrain.' FROM dual UNION ALL
       SELECT 'CRITICAL', 'FR', 'CRITIQUE {SITE} : {DETAIL}. Agissez maintenant et appelez immédiatement votre agent de terrain.' FROM dual UNION ALL
       SELECT 'WATCH',    'RW', 'ITONDERWA {SITE}: {DETAIL}. Mukomeze gukurikirana imirima yanyu.' FROM dual UNION ALL
       SELECT 'WARNING',  'RW', 'IHANGANA {SITE}: {DETAIL}. Mufate ingamba zo kurinda imyaka uyu munsi, mumenyeshe umukozi ushinzwe ubuhinzi.' FROM dual UNION ALL
       SELECT 'CRITICAL', 'RW', 'BYIHUTIRWA {SITE}: {DETAIL}. Mufate ingamba ako kanya, muhamagare umukozi ushinzwe ubuhinzi.' FROM dual) t
WHERE  NOT EXISTS (SELECT 1 FROM message_templates m WHERE m.severity = t.severity AND m.language = t.language);

COMMIT;

-- CHECK 1: expected 18 thresholds (9 per crop), 9 templates.
SELECT (SELECT COUNT(*) FROM crop_thresholds)  AS thresholds,
       (SELECT COUNT(*) FROM message_templates) AS templates
FROM dual;

-- CHECK 2: the French templates should show their accents correctly (à, é). If you see ? marks,
-- tell me: it is an encoding issue in your editor, not a data problem.
SELECT severity, message_text FROM message_templates WHERE language = 'FR' ORDER BY severity;

-- CHECK 3: THE ACCESS DEMO (requirement 6). How many cooperatives can each user see?
-- Expected: admin1 20, agronomist1 20, manager_huye 1, manager_gicumbi 1,
--           agent_south 6, agent_north 5, agent_west 9, agronomist_old 0.
SELECT u.username, r.role_name, u.status,
       COUNT(CASE WHEN pkg_security.can_see_cooperative_yn(u.user_id, c.cooperative_id) = 'Y' THEN 1 END)
         AS cooperatives_visible
FROM   app_users u
JOIN   roles r ON r.role_id = u.role_id
CROSS  JOIN cooperatives c
GROUP  BY u.user_id, u.username, r.role_name, u.status
ORDER  BY u.user_id;
