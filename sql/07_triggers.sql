-- 07_triggers.sql
-- Audit/history triggers + 4 automatic actions
-- Student: Mpole Qketzia (29027)

-- Helper procedure for audit logging
CREATE OR REPLACE PROCEDURE proc_write_audit(
  p_table VARCHAR2, p_key VARCHAR2, p_action VARCHAR2,
  p_old VARCHAR2, p_new VARCHAR2, p_by VARCHAR2 DEFAULT USER
) IS
BEGIN
  INSERT INTO audit_log(audit_id, table_name, record_key, action_type, old_summary, new_summary, changed_by, session_id)
  VALUES (seq_audit.NEXTVAL, p_table, SUBSTR(p_key,1,120), p_action, SUBSTR(p_old,1,1000), SUBSTR(p_new,1,1000), p_by, SYS_CONTEXT('USERENV','SESSIONID'));
END;
/

-- HISTORY: audit important changes on HOUSEHOLDS
CREATE OR REPLACE TRIGGER trg_audit_households
AFTER INSERT OR UPDATE OR DELETE ON households
FOR EACH ROW
DECLARE
  v_action VARCHAR2(20);
  v_key VARCHAR2(120);
  v_old VARCHAR2(1000);
  v_new VARCHAR2(1000);
BEGIN
  IF INSERTING THEN
    v_action := 'INSERT'; v_key := :NEW.source_record_key;
    v_new := 'state='||:NEW.state_id||',area='||:NEW.area_id||',period='||:NEW.period_id||',quintile='||:NEW.wealth_quintile;
  ELSIF UPDATING THEN
    v_action := 'UPDATE'; v_key := :NEW.source_record_key;
    v_old := 'state='||:OLD.state_id||',area='||:OLD.area_id||',quintile='||:OLD.wealth_quintile||',age='||:OLD.head_age;
    v_new := 'state='||:NEW.state_id||',area='||:NEW.area_id||',quintile='||:NEW.wealth_quintile||',age='||:NEW.head_age;
  ELSE
    v_action := 'DELETE'; v_key := :OLD.source_record_key;
    v_old := 'state='||:OLD.state_id||',area='||:OLD.area_id||',period='||:OLD.period_id;
  END IF;
  proc_write_audit('HOUSEHOLDS', v_key, v_action, v_old, v_new, NVL(SYS_CONTEXT('APEX$SESSION','APP_USER'), USER));
END;
/

-- HISTORY: audit equity score computations/changes
CREATE OR REPLACE TRIGGER trg_audit_equity_scores
AFTER INSERT OR UPDATE OR DELETE ON equity_scores
FOR EACH ROW
DECLARE
  v_action VARCHAR2(20);
  v_key VARCHAR2(120);
  v_old VARCHAR2(1000);
  v_new VARCHAR2(1000);
BEGIN
  v_key := 'HH='||NVL(:NEW.household_id,:OLD.household_id)||';P='||NVL(:NEW.period_id,:OLD.period_id);
  IF INSERTING THEN
    v_action := 'INSERT';
    v_new := 'score='||:NEW.service_access_score||',status='||:NEW.score_status||',by='||:NEW.computed_by;
  ELSIF UPDATING THEN
    v_action := 'UPDATE';
    v_old := 'score='||:OLD.service_access_score||',status='||:OLD.score_status;
    v_new := 'score='||:NEW.service_access_score||',status='||:NEW.score_status||',by='||:NEW.computed_by;
  ELSE
    v_action := 'DELETE';
    v_old := 'score='||:OLD.service_access_score||',status='||:OLD.score_status;
  END IF;
  proc_write_audit('EQUITY_SCORES', v_key, v_action, v_old, v_new, NVL(:NEW.computed_by, USER));
END;
/

-- HISTORY: audit app user changes
CREATE OR REPLACE TRIGGER trg_audit_app_users
AFTER INSERT OR UPDATE OR DELETE ON app_users
FOR EACH ROW
DECLARE
  v_action VARCHAR2(20); v_key VARCHAR2(120); v_old VARCHAR2(1000); v_new VARCHAR2(1000);
BEGIN
  v_key := NVL(:NEW.username,:OLD.username);
  IF INSERTING THEN
    v_action := 'INSERT';
    v_new := 'role='||:NEW.role_code||',status='||:NEW.status;
  ELSIF UPDATING THEN
    v_action := 'UPDATE';
    v_old := 'role='||:OLD.role_code||',status='||:OLD.status;
    v_new := 'role='||:NEW.role_code||',status='||:NEW.status;
  ELSE
    v_action := 'DELETE';
    v_old := 'role='||:OLD.role_code||',status='||:OLD.status;
  END IF;
  proc_write_audit('APP_USERS', v_key, v_action, v_old, v_new);
END;
/

-- AUTOMATIC ACTION 1: flag newly insufficient data, and alert when a score crosses DOWN below 40%
CREATE OR REPLACE TRIGGER trg_score_auto_alert
AFTER INSERT OR UPDATE OF service_access_score, score_status ON equity_scores
FOR EACH ROW
DECLARE
  v_msg VARCHAR2(500);
BEGIN
  IF :NEW.score_status = 'INSUFFICIENT_DATA' THEN
    IF INSERTING OR (UPDATING AND NVL(:OLD.score_status,'X') <> 'INSUFFICIENT_DATA') THEN
      v_msg := 'Household '||:NEW.household_id||' has insufficient data for scoring in period '||:NEW.period_id||'. Review missing indicators.';
      INSERT INTO alerts(alert_id, alert_type, scope_level, scope_id, metric_name, metric_value, threshold_value, alert_message, created_by)
      VALUES (seq_alert.NEXTVAL, 'INSUFFICIENT_DATA', 'HOUSEHOLD', TO_CHAR(:NEW.household_id), 'SCORE_STATUS', NULL, NULL, v_msg, NVL(:NEW.computed_by,USER));
    END IF;
  ELSIF UPDATING AND :NEW.score_status = 'COMPUTED'
        AND :OLD.service_access_score IS NOT NULL
        AND :OLD.service_access_score >= 40
        AND :NEW.service_access_score < 40 THEN
    v_msg := 'Household '||:NEW.household_id||' crossed below 40% (was '||:OLD.service_access_score||'%, now '||:NEW.service_access_score||'%). Flag for priority review.';
    INSERT INTO alerts(alert_id, alert_type, scope_level, scope_id, metric_name, metric_value, threshold_value, alert_message, created_by)
    VALUES (seq_alert.NEXTVAL, 'LOW_HH_SCORE', 'HOUSEHOLD', TO_CHAR(:NEW.household_id), 'SERVICE_ACCESS_SCORE', :NEW.service_access_score, 40, v_msg, NVL(:NEW.computed_by,USER));
  END IF;
END;
/

-- AUTOMATIC ACTION 2: keep LOAD_LOG rejected_rows in sync when rejected rows are inserted
CREATE OR REPLACE TRIGGER trg_reject_sync_loadlog
AFTER INSERT ON rejected_rows
FOR EACH ROW
BEGIN
  UPDATE load_log
  SET rejected_rows = NVL(rejected_rows,0) + 1
  WHERE batch_id = :NEW.batch_id;
END;
/

-- AUTOMATIC ACTION 3: prevent deactivating the last active ADMIN and block invalid status
CREATE OR REPLACE TRIGGER trg_user_status_guard
BEFORE UPDATE OF status ON app_users
FOR EACH ROW
DECLARE
  v_active_admins NUMBER;
BEGIN
  IF :NEW.status NOT IN ('ACTIVE','INACTIVE') THEN
    RAISE_APPLICATION_ERROR(-20030, 'Invalid user status "'||:NEW.status||'". Allowed values: ACTIVE, INACTIVE.');
  END IF;
  IF :OLD.role_code = 'ADMIN' AND :OLD.status = 'ACTIVE' AND :NEW.status = 'INACTIVE' THEN
    SELECT COUNT(*) INTO v_active_admins FROM app_users WHERE role_code='ADMIN' AND status='ACTIVE' AND user_id <> :OLD.user_id;
    IF v_active_admins = 0 THEN
      RAISE_APPLICATION_ERROR(-20031, 'Cannot deactivate the last active ADMIN account ("'||:OLD.username||'"). Create/activate another ADMIN first.');
    END IF;
  END IF;
END;
/

-- AUTOMATIC ACTION 4: auto-normalize and validate household references before insert/update
CREATE OR REPLACE TRIGGER trg_household_ref_guard
BEFORE INSERT OR UPDATE ON households
FOR EACH ROW
DECLARE
  v_cnt NUMBER;
BEGIN
  -- Normalize key
  :NEW.source_record_key := UPPER(TRIM(:NEW.source_record_key));

  -- Rule 1: valid references
  SELECT COUNT(*) INTO v_cnt FROM ref_states WHERE state_id = :NEW.state_id;
  IF v_cnt = 0 THEN RAISE_APPLICATION_ERROR(-20021, 'Invalid state_id '||:NEW.state_id||'. Must exist in REF_STATES.'); END IF;
  SELECT COUNT(*) INTO v_cnt FROM ref_areas WHERE area_id = :NEW.area_id;
  IF v_cnt = 0 THEN RAISE_APPLICATION_ERROR(-20021, 'Invalid area_id '||:NEW.area_id||'. Must exist in REF_AREAS.'); END IF;
  SELECT COUNT(*) INTO v_cnt FROM ref_survey_periods WHERE period_id = :NEW.period_id;
  IF v_cnt = 0 THEN RAISE_APPLICATION_ERROR(-20021, 'Invalid period_id '||:NEW.period_id||'. Must exist in REF_SURVEY_PERIODS.'); END IF;

  -- Rule: derived/default values
  IF :NEW.created_at IS NULL THEN :NEW.created_at := SYSDATE; END IF;
END;
/
