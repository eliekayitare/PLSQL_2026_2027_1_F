-- Project: Vehicle Safety Recall and Complaint Tracker (NHTSA)
-- Lets a data steward or admin add one complaint. The triggers then fill the severity,
-- update the totals and raise or escalate the alert.

DECLARE
  v_cnt NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_cnt FROM user_sequences WHERE sequence_name = 'COMPLAINT_SEQ';
  IF v_cnt = 0 THEN
    EXECUTE IMMEDIATE 'CREATE SEQUENCE complaint_seq START WITH 900000001 MAXVALUE 999999999 NOCACHE';
  END IF;
END;
/

CREATE OR REPLACE PACKAGE nhtsa_complaint_pkg AS
  PROCEDURE add_complaint(
    p_user_id       IN  NUMBER,
    p_model_id      IN  NUMBER,
    p_model_year    IN  NUMBER,
    p_received_date IN  DATE,
    p_crash         IN  VARCHAR2,
    p_fire          IN  VARCHAR2,
    p_injured       IN  NUMBER,
    p_deaths        IN  NUMBER,
    p_state         IN  VARCHAR2,
    p_description   IN  VARCHAR2,
    p_cmplid        OUT NUMBER
  );
END nhtsa_complaint_pkg;
/

CREATE OR REPLACE PACKAGE BODY nhtsa_complaint_pkg AS

  PROCEDURE add_complaint(
    p_user_id       IN  NUMBER,
    p_model_id      IN  NUMBER,
    p_model_year    IN  NUMBER,
    p_received_date IN  DATE,
    p_crash         IN  VARCHAR2,
    p_fire          IN  VARCHAR2,
    p_injured       IN  NUMBER,
    p_deaths        IN  NUMBER,
    p_state         IN  VARCHAR2,
    p_description   IN  VARCHAR2,
    p_cmplid        OUT NUMBER
  ) IS
    v_exists NUMBER;
    v_crash  VARCHAR2(1) := UPPER(NVL(p_crash, 'N'));
    v_fire   VARCHAR2(1) := UPPER(NVL(p_fire, 'N'));
  BEGIN
    nhtsa_rules_pkg.check_user_access(p_user_id, 'DATA_STEWARD,ADMIN');

    SELECT COUNT(*) INTO v_exists FROM models WHERE model_id = p_model_id;
    IF v_exists = 0 THEN
      RAISE_APPLICATION_ERROR(-20030, 'Rule R2 Violation: the model does not exist.');
    END IF;

    IF v_crash NOT IN ('Y', 'N') OR v_fire NOT IN ('Y', 'N') THEN
      RAISE_APPLICATION_ERROR(-20032, 'Rule R2 Violation: crash and fire must be Y or N.');
    END IF;

    IF NVL(p_injured, 0) < 0 OR NVL(p_deaths, 0) < 0 THEN
      RAISE_APPLICATION_ERROR(-20031, 'Rule R3 Violation: injury and death counts cannot be negative.');
    END IF;

    IF NVL(p_injured, 0) > nhtsa_etl_pkg.c_max_injured OR NVL(p_deaths, 0) > nhtsa_etl_pkg.c_max_deaths THEN
      RAISE_APPLICATION_ERROR(-20031,
        'Rule R3 Violation: implausible count (more than ' || nhtsa_etl_pkg.c_max_injured ||
        ' injured or ' || nhtsa_etl_pkg.c_max_deaths || ' deaths in one complaint).');
    END IF;

    p_cmplid := complaint_seq.NEXTVAL;

    INSERT INTO complaints (
      cmplid, odino, model_id, model_year, crash_flag, fire_flag, injured, deaths,
      received_date, state_code, source_type, description
    ) VALUES (
      p_cmplid, p_cmplid, p_model_id, p_model_year, v_crash, v_fire,
      NVL(p_injured, 0), NVL(p_deaths, 0), p_received_date,
      SUBSTR(UPPER(TRIM(p_state)), 1, 2), 'APP', SUBSTR(p_description, 1, 4000)
    );

    COMMIT;
  END add_complaint;

END nhtsa_complaint_pkg;
/

-- Models that are one complaint below the default Watch threshold and have no open alert
CREATE OR REPLACE VIEW v_near_threshold AS
WITH default_thr AS (
  SELECT watch_count, period_days FROM thresholds WHERE model_id IS NULL FETCH FIRST 1 ROW ONLY
),
latest AS (
  SELECT model_id, MAX(received_date) AS latest_date FROM complaints GROUP BY model_id
)
SELECT md.model_id, mk.make_name, md.model_name, l.latest_date,
       COUNT(*) AS complaints_in_period, t.watch_count
FROM   default_thr t
CROSS  JOIN latest l
JOIN   complaints c ON c.model_id = l.model_id AND c.received_date >= l.latest_date - t.period_days
JOIN   models md    ON md.model_id = l.model_id
JOIN   makes  mk    ON mk.make_id  = md.make_id
WHERE  NOT EXISTS (SELECT 1 FROM alerts a
                   WHERE a.model_id = md.model_id AND a.status IN ('NEW', 'ACKNOWLEDGED'))
GROUP  BY md.model_id, mk.make_name, md.model_name, l.latest_date, t.watch_count
HAVING COUNT(*) = t.watch_count - 1;

SELECT object_name, object_type, status FROM user_objects
WHERE  object_name IN ('NHTSA_COMPLAINT_PKG', 'V_NEAR_THRESHOLD', 'COMPLAINT_SEQ') ORDER BY object_name, object_type;
SELECT name, type, line, text FROM user_errors ORDER BY name, sequence;
