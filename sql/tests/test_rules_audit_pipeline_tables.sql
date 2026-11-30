-- =====================================================================
-- Tactical Intelligence System
-- Tests for sql/phase2/04_create_rules_audit_pipeline_tables.sql
--
-- Each bad row breaks exactly ONE rule, and a test only passes if that
-- exact constraint (or unique index) blocks it. Test rows are labelled
-- TEST and everything (including the live rule change) is ROLLED BACK.
--
-- Run AS TACTICAL_ADMIN, from the project folder:
--     SQL> @sql/tests/test_rules_audit_pipeline_tables.sql
-- =====================================================================

WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
SET DEFINE OFF
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200 TRIMSPOOL ON

SPOOL docs/evidence/phase2/test_rules_audit_pipeline_tables.txt

DECLARE
  c_hash   CONSTANT VARCHAR2(100) := 'pbkdf2_sha256$600000$TESTSALTTESTSALT$TESTHASHTESTHASHTESTHASHTESTHASH';
  c_sha    CONSTANT VARCHAR2(64)  := RPAD('a', 64, 'b');   -- 64 lower-case hex characters, test value only
  v_comp   NUMBER;  v_ssn   NUMBER;
  v_t1     NUMBER;  v_t2    NUMBER;
  v_match  NUMBER;  v_player NUMBER;
  v_coach  NUMBER;
  v_run    NUMBER;
  v_model  NUMBER;
  v_pass   PLS_INTEGER := 0;
  v_fail   PLS_INTEGER := 0;

  PROCEDURE expect_reject(p_test VARCHAR2, p_expected VARCHAR2, p_sql VARCHAR2) IS
  BEGIN
    EXECUTE IMMEDIATE p_sql;
    v_fail := v_fail + 1;
    DBMS_OUTPUT.PUT_LINE('FAIL  ' || RPAD(p_test, 46) || 'bad row was ACCEPTED');
  EXCEPTION
    WHEN OTHERS THEN
      IF INSTR(SQLERRM, '.' || p_expected || ')') > 0 THEN
        v_pass := v_pass + 1;
        DBMS_OUTPUT.PUT_LINE('PASS  ' || RPAD(p_test, 46) || 'blocked by ' || p_expected);
      ELSE
        v_fail := v_fail + 1;
        DBMS_OUTPUT.PUT_LINE('FAIL  ' || RPAD(p_test, 46) || 'expected ' || p_expected
                             || ' but got: ' || SUBSTR(SQLERRM, 1, 90));
      END IF;
  END;

  PROCEDURE expect_accept(p_test VARCHAR2, p_sql VARCHAR2) IS
  BEGIN
    EXECUTE IMMEDIATE p_sql;
    v_pass := v_pass + 1;
    DBMS_OUTPUT.PUT_LINE('PASS  ' || RPAD(p_test, 46) || 'accepted');
  EXCEPTION
    WHEN OTHERS THEN
      v_fail := v_fail + 1;
      DBMS_OUTPUT.PUT_LINE('FAIL  ' || RPAD(p_test, 46) || 'valid row REJECTED: ' || SUBSTR(SQLERRM, 1, 90));
  END;

  PROCEDURE expect_count(p_test VARCHAR2, p_sql VARCHAR2, p_expected NUMBER) IS
    v_n NUMBER;
  BEGIN
    EXECUTE IMMEDIATE p_sql INTO v_n;
    IF v_n = p_expected THEN
      v_pass := v_pass + 1;
      DBMS_OUTPUT.PUT_LINE('PASS  ' || RPAD(p_test, 46) || 'count = ' || v_n);
    ELSE
      v_fail := v_fail + 1;
      DBMS_OUTPUT.PUT_LINE('FAIL  ' || RPAD(p_test, 46) || 'expected ' || p_expected || ', got ' || v_n);
    END IF;
  END;

  FUNCTION alert_sql(p_type VARCHAR2, p_team VARCHAR2, p_player VARCHAR2, p_severity VARCHAR2 DEFAULT 'WARNING',
                     p_status VARCHAR2 DEFAULT 'OPEN') RETURN VARCHAR2 IS
  BEGIN
    RETURN 'INSERT INTO alerts (alert_type, severity, team_id, player_id, message, status) VALUES ('''
        || p_type || ''', ''' || p_severity || ''', ' || p_team || ', ' || p_player
        || ', ''TEST alert - rolled back'', ''' || p_status || ''')';
  END;

  FUNCTION audit_sql(p_op VARCHAR2, p_old VARCHAR2, p_new VARCHAR2) RETURN VARCHAR2 IS
  BEGIN
    RETURN 'INSERT INTO audit_log (table_name, operation, record_key, old_values, new_values, app_username) VALUES ('
        || '''TEST_TABLE'', ''' || p_op || ''', ''1'', ' || p_old || ', ' || p_new || ', ''test_audit'')';
  END;

  FUNCTION run_sql(p_status VARCHAR2, p_read NUMBER, p_loaded NUMBER, p_rejected NUMBER,
                   p_finished VARCHAR2, p_error VARCHAR2 DEFAULT 'NULL') RETURN VARCHAR2 IS
  BEGIN
    -- started_at is set one minute earlier so that finished_at >= started_at is never in doubt
    RETURN 'INSERT INTO etl_runs (source, started_at, status, rows_read, rows_loaded, rows_rejected, finished_at, triggered_by, error_message)'
        || ' VALUES (''FOOTBALL_DATA'', SYSTIMESTAMP - INTERVAL ''1'' MINUTE, ''' || p_status || ''', '
        || p_read || ', ' || p_loaded || ', ' || p_rejected
        || ', ' || p_finished || ', ''TEST'', ' || p_error || ')';
  END;

  FUNCTION model_sql(p_name VARCHAR2, p_target VARCHAR2, p_active VARCHAR2, p_test_from VARCHAR2,
                     p_accuracy VARCHAR2, p_log_loss VARCHAR2, p_mae VARCHAR2) RETURN VARCHAR2 IS
  BEGIN
    RETURN 'INSERT INTO model_versions (model_name, target, algorithm, train_from, train_to, test_from, test_to,'
        || ' training_rows, test_rows, accuracy, log_loss, mae, is_active) VALUES ('''
        || p_name || ''', ''' || p_target || ''', ''TEST algorithm'', DATE ''2090-01-01'', DATE ''2095-12-31'', DATE '''
        || p_test_from || ''', DATE ''2099-12-31'', 1000, 100, ' || p_accuracy || ', ' || p_log_loss || ', '
        || p_mae || ', ''' || p_active || ''')';
  END;

  FUNCTION prediction_sql(p_home VARCHAR2, p_draw VARCHAR2, p_away VARCHAR2,
                          p_goals VARCHAR2 DEFAULT 'NULL') RETURN VARCHAR2 IS
  BEGIN
    RETURN 'INSERT INTO match_predictions (match_id, model_id, prob_home_win, prob_draw, prob_away_win, exp_home_goals)'
        || ' VALUES (' || v_match || ', ' || v_model || ', ' || p_home || ', ' || p_draw || ', ' || p_away
        || ', ' || p_goals || ')';
  END;
BEGIN
  DBMS_OUTPUT.PUT_LINE('=== Rules / audit / pipeline / prediction tests (' || TO_CHAR(SYSTIMESTAMP, 'YYYY-MM-DD HH24:MI:SS')
                       || ', user ' || USER || ') ===');

  -- ---- Test fixtures (labelled TEST, removed by the ROLLBACK) ------
  INSERT INTO competitions (fd_code, competition_name, country, tier)
  VALUES ('ZZTEST', 'TEST ONLY - rolled back', 'TEST', 1) RETURNING competition_id INTO v_comp;
  INSERT INTO seasons (season_label, start_year, end_year) VALUES ('2099/00', 2099, 2100) RETURNING season_id INTO v_ssn;
  INSERT INTO teams (team_name, country) VALUES ('TEST TEAM A', 'TEST') RETURNING team_id INTO v_t1;
  INSERT INTO teams (team_name, country) VALUES ('TEST TEAM B', 'TEST') RETURNING team_id INTO v_t2;
  INSERT INTO matches (competition_id, season_id, match_date, home_team_id, away_team_id, match_status)
  VALUES (v_comp, v_ssn, DATE '2099-06-01', v_t1, v_t2, 'SCHEDULED') RETURNING match_id INTO v_match;
  INSERT INTO players (tm_player_id, full_name) VALUES (-1, 'TEST PLAYER - rolled back') RETURNING player_id INTO v_player;
  INSERT INTO app_users (username, full_name, role_code, password_hash, team_id)
  VALUES ('test_coach', 'TEST USER - rolled back', 'COACH', c_hash, v_t1) RETURNING user_id INTO v_coach;

  -- ---- Business rules (seed + live modification) -------------------
  expect_count('9 business rules seeded', 'SELECT COUNT(*) FROM business_rules', 9);
  expect_count('YELLOW_CARD_LIMIT seeded as 5',
    'SELECT rule_value FROM business_rules WHERE rule_code = ''YELLOW_CARD_LIMIT''', 5);
  expect_accept('live change: yellow limit 5 -> 3',
    'UPDATE business_rules SET rule_value = 3, updated_by = ' || v_coach || ', updated_at = SYSTIMESTAMP'
    || ' WHERE rule_code = ''YELLOW_CARD_LIMIT''');
  expect_reject('yellow limit 0 (below allowed range)',   'CK_BUSINESS_RULES_RANGE',
    'UPDATE business_rules SET rule_value = 0 WHERE rule_code = ''YELLOW_CARD_LIMIT''');
  expect_reject('yellow limit 4.5 (not a whole number)',  'CK_BUSINESS_RULES_INTEGER',
    'UPDATE business_rules SET rule_value = 4.5 WHERE rule_code = ''YELLOW_CARD_LIMIT''');
  expect_reject('workload limit 5000 minutes',            'CK_BUSINESS_RULES_RANGE',
    'UPDATE business_rules SET rule_value = 5000 WHERE rule_code = ''WORKLOAD_MAX_MINUTES''');
  expect_reject('lower-case rule code',                   'CK_BUSINESS_RULES_CODE',
    'INSERT INTO business_rules (rule_code, rule_value, min_value, max_value, unit, description)'
    || ' VALUES (''test_rule'', 1, 1, 2, ''x'', ''TEST'')');

  -- ---- Alerts ------------------------------------------------------
  expect_accept('losing-streak alert for a team',         alert_sql('LOSING_STREAK', TO_CHAR(v_t1), 'NULL'));
  expect_reject('same open alert twice',                  'UX_ALERTS_ONE_OPEN',
                alert_sql('LOSING_STREAK', TO_CHAR(v_t1), 'NULL'));
  expect_reject('workload alert without a player',        'CK_ALERTS_SUBJECT',  alert_sql('WORKLOAD', TO_CHAR(v_t1), 'NULL'));
  expect_reject('severity HIGH',                          'CK_ALERTS_SEVERITY',
                alert_sql('WORKLOAD', 'NULL', TO_CHAR(v_player), 'HIGH'));
  expect_reject('acknowledged without who/when',          'CK_ALERTS_ACKNOWLEDGED',
                alert_sql('WORKLOAD', 'NULL', TO_CHAR(v_player), p_status => 'ACKNOWLEDGED'));
  expect_accept('coach acknowledges the alert',
    'UPDATE alerts SET status = ''ACKNOWLEDGED'', acknowledged_by = ' || v_coach
    || ', acknowledged_at = SYSTIMESTAMP WHERE team_id = ' || v_t1 || ' AND status = ''OPEN''');
  expect_accept('new open alert after acknowledgement',   alert_sql('LOSING_STREAK', TO_CHAR(v_t1), 'NULL'));

  -- ---- Audit log ---------------------------------------------------
  expect_accept('INSERT audit row (new values as JSON)',
                audit_sql('INSERT', 'NULL', '''{"rule_value": 5}'''));
  expect_accept('UPDATE audit row (old and new JSON)',
                audit_sql('UPDATE', '''{"rule_value": 5}''', '''{"rule_value": 3}'''));
  expect_reject('values that are not JSON',               'CK_AUDIT_LOG_NEW_JSON',
                audit_sql('INSERT', 'NULL', '''{rule_value: 5'''));
  expect_reject('DELETE audit row with new values',       'CK_AUDIT_LOG_VALUES',
                audit_sql('DELETE', '''{"a": 1}''', '''{"a": 2}'''));
  expect_count('audit rows record the Oracle user automatically',
    'SELECT COUNT(*) FROM audit_log WHERE app_username = ''test_audit'' AND db_user = ''TACTICAL_ADMIN''', 2);

  -- ---- ETL runs, files, rejected records ---------------------------
  expect_accept('ETL run in progress',                    run_sql('RUNNING', 0, 0, 0, 'NULL'));
  SELECT run_id INTO v_run FROM etl_runs WHERE triggered_by = 'TEST' AND status = 'RUNNING';
  expect_accept('successful run: 10 read = 8 + 2',        run_sql('SUCCESS', 10, 8, 2, 'SYSTIMESTAMP'));
  expect_reject('successful run losing a row: 10 <> 7+2', 'CK_ETL_RUNS_BALANCE', run_sql('SUCCESS', 10, 7, 2, 'SYSTIMESTAMP'));
  expect_reject('failed run without error message',       'CK_ETL_RUNS_FAILURE_REASON', run_sql('FAILED', 5, 0, 0, 'SYSTIMESTAMP'));
  expect_reject('running run with a finish time',         'CK_ETL_RUNS_FINISHED', run_sql('RUNNING', 0, 0, 0, 'SYSTIMESTAMP'));
  expect_accept('file with valid SHA-256',
    'INSERT INTO etl_run_files (run_id, file_name, sha256, file_bytes, rows_read) VALUES ('
    || v_run || ', ''TEST.csv'', ''' || c_sha || ''', 100, 10)');
  expect_reject('file with malformed SHA-256',            'CK_ETL_RUN_FILES_SHA256',
    'INSERT INTO etl_run_files (run_id, file_name, sha256, file_bytes, rows_read) VALUES ('
    || v_run || ', ''TEST2.csv'', ''' || UPPER(c_sha) || ''', 100, 10)');
  expect_accept('rejected record with reason',
    'INSERT INTO rejected_records (run_id, source_file, source_line, target_table, raw_record, reason_code, reason_text)'
    || ' VALUES (' || v_run || ', ''TEST.csv'', 7, ''MATCHES'', ''T1,#REF!,,'', ''JUNK_ROW'', ''TEST reject'')');
  expect_reject('rejected record, lower-case reason code', 'CK_REJECTED_RECORDS_REASON',
    'INSERT INTO rejected_records (run_id, source_file, source_line, target_table, raw_record, reason_code, reason_text)'
    || ' VALUES (' || v_run || ', ''TEST.csv'', 8, ''MATCHES'', ''x'', ''junk_row'', ''TEST reject'')');
  expect_reject('rejected record for unknown run',        'FK_REJECTED_RECORDS_RUN',
    'INSERT INTO rejected_records (run_id, source_file, source_line, target_table, raw_record, reason_code, reason_text)'
    || ' VALUES (-1, ''TEST.csv'', 9, ''MATCHES'', ''x'', ''JUNK_ROW'', ''TEST reject'')');

  -- ---- Models and predictions --------------------------------------
  expect_accept('active result model, tested after training',
                model_sql('TEST result model', 'MATCH_RESULT', 'Y', '2096-01-01', '0.52', '0.99', 'NULL'));
  SELECT model_id INTO v_model FROM model_versions WHERE model_name = 'TEST result model';
  expect_reject('test period overlaps training (leakage)', 'CK_MODEL_VERSIONS_NO_LEAKAGE',
                model_sql('TEST leaky model', 'MATCH_RESULT', 'N', '2095-06-01', '0.60', '0.90', 'NULL'));
  expect_reject('result model without log-loss',          'CK_MODEL_VERSIONS_METRICS',
                model_sql('TEST no logloss', 'MATCH_RESULT', 'N', '2096-01-01', '0.52', 'NULL', 'NULL'));
  expect_reject('second ACTIVE result model',             'UX_MODEL_VERSIONS_ONE_ACTIVE',
                model_sql('TEST result model 2', 'MATCH_RESULT', 'Y', '2096-01-01', '0.53', '0.98', 'NULL'));
  expect_accept('active goals model (different target)',
                model_sql('TEST goals model', 'TOTAL_GOALS', 'Y', '2096-01-01', 'NULL', 'NULL', '1.05'));
  expect_accept('prediction 0.45 + 0.28 + 0.27 = 1',      prediction_sql('0.45', '0.28', '0.27'));
  expect_reject('same match and model predicted twice',   'UK_PREDICTIONS_MATCH_MODEL', prediction_sql('0.40', '0.30', '0.30'));
  DELETE FROM match_predictions WHERE match_id = v_match;
  expect_reject('probabilities adding up to 1.2',         'CK_PREDICTIONS_PROBABILITIES', prediction_sql('0.5', '0.4', '0.3'));
  expect_reject('only the home-win probability',          'CK_PREDICTIONS_PROBABILITIES', prediction_sql('0.5', 'NULL', 'NULL', '1.2'));
  expect_reject('prediction that predicts nothing',       'CK_PREDICTIONS_NOT_EMPTY',     prediction_sql('NULL', 'NULL', 'NULL'));

  ROLLBACK;
  DBMS_OUTPUT.PUT_LINE('=== Result: ' || v_pass || ' passed, ' || v_fail || ' failed. All test rows rolled back. ===');
  IF v_fail > 0 THEN
    RAISE_APPLICATION_ERROR(-20903, v_fail || ' test(s) failed - see output above.');
  END IF;
END;
/

-- Proof that nothing was left behind and the live change was rolled back
SELECT (SELECT rule_value FROM business_rules WHERE rule_code = 'YELLOW_CARD_LIMIT') AS yellow_limit,
       (SELECT COUNT(*) FROM alerts)            AS alerts,
       (SELECT COUNT(*) FROM audit_log)         AS audit_rows,
       (SELECT COUNT(*) FROM etl_runs)          AS etl_runs,
       (SELECT COUNT(*) FROM rejected_records)  AS rejects,
       (SELECT COUNT(*) FROM model_versions)    AS models,
       (SELECT COUNT(*) FROM match_predictions) AS predictions,
       (SELECT COUNT(*) FROM teams WHERE country = 'TEST') AS test_teams
FROM   dual;

SPOOL OFF
