-- =====================================================================
-- TechWorth | Step 2C-3: run the load and check it
-- =====================================================================
SET SERVEROUTPUT ON
-- TEST 1 (access): an INACTIVE user must be stopped.
DECLARE
    v_id NUMBER;
BEGIN
    SELECT user_id INTO v_id FROM app_users WHERE username = 'dina_inactive';
    pkg_load.run_load(v_id);
END;
/
-- TEST 2 (access): the wrong role must be stopped.
DECLARE
    v_id NUMBER;
BEGIN
    SELECT user_id INTO v_id FROM app_users WHERE username = 'aline_seeker';
    pkg_load.run_load(v_id);
END;
/
-- THE REAL LOAD: only the ADMIN can do it.
DECLARE
    v_id NUMBER;
BEGIN
    SELECT user_id INTO v_id FROM app_users WHERE username = 'admin_user';
    pkg_load.run_load(v_id);
END;
/
-- CHECKS --------------------------------------------------------------
SELECT COUNT(*) AS respondents          FROM respondent;          -- 23134
SELECT COUNT(*) AS skills               FROM skill;               -- 159
SELECT COUNT(*) AS skill_links          FROM respondent_skill;    -- 420895
SELECT reason_code, COUNT(*) AS n FROM rejected_records GROUP BY reason_code ORDER BY n DESC;
SELECT * FROM rejected_records FETCH FIRST 5 ROWS ONLY;           -- raw values + reason
SELECT * FROM load_runs;
SELECT changed_by, action, new_value FROM audit_log;              -- history of the load
SELECT user_id, procedure_name, error_code, error_message FROM error_log;  -- the 2 refused tests
