-- =====================================================================
-- 09_pkg_predict.sql  Land Parcel Tracker - prediction
--
-- Question: how many disputed parcels should we expect in a sector?
-- The 2010 survey is one snapshot with no dates, so this is an
-- expected-disputes estimate per sector, not a forecast over time.
--
-- Method 1 SECTOR_RATE   : share of disputed parcels in the same sector
-- Method 2 DISTRICT_RATE : share of disputed parcels in the whole district
--
-- Test: every 5th household (household_id MOD 5 = 0) is held out as
-- test data. Rates are learned on the other households only. For each
-- sector: expected = test parcels x rate, actual = disputed test parcels.
-- Error = mean absolute error (MAE) over the sectors. Lower is better.
-- Split by household, not by parcel, so parcels of one owner are never
-- split between training and test.
--
-- Only SURVEY disputes are used, so the test data added by file 07
-- does not affect the result.
--
-- How the system uses it: risk scores are saved in PARCEL_RISK and the
-- trigger trg_transfer_risk_warning prints a warning to the officer
-- when a parcel in a high-risk sector is transferred.
--
-- Run as land_db.
-- =====================================================================

SET SERVEROUTPUT ON

-- Drop the results table if it exists, so the script can run again
BEGIN
  EXECUTE IMMEDIATE 'DROP TABLE prediction_eval PURGE';
EXCEPTION
  WHEN OTHERS THEN
    IF SQLCODE != -942 THEN RAISE; END IF;
END;
/

CREATE TABLE prediction_eval (
  eval_id        NUMBER GENERATED ALWAYS AS IDENTITY,
  method         VARCHAR2(20)  NOT NULL,
  train_parcels  NUMBER        NOT NULL,
  test_parcels   NUMBER        NOT NULL,
  test_sectors   NUMBER        NOT NULL,
  mae_disputes   NUMBER(10,3)  NOT NULL,
  run_at         DATE DEFAULT SYSDATE NOT NULL,
  CONSTRAINT pk_prediction_eval  PRIMARY KEY (eval_id),
  CONSTRAINT ck_pred_eval_method CHECK (method IN ('SECTOR_RATE', 'DISTRICT_RATE'))
);

CREATE OR REPLACE PACKAGE pkg_predict AS
  -- every 5th household is test data (change to 4 for 25 %, 10 for 10 %)
  c_test_every  CONSTANT PLS_INTEGER := 5;
  -- a parcel whose expected dispute rate is at least this many percent gets a warning
  c_warn_pct    CONSTANT NUMBER := 3;

  PROCEDURE evaluate;                       -- compares the two methods, fills PREDICTION_EVAL
  PROCEDURE score_parcels;                  -- fills PARCEL_RISK for every parcel, both methods
  PROCEDURE run_all;                        -- evaluate + score_parcels + commit
  FUNCTION  best_method RETURN VARCHAR2;    -- method with the lower error
  FUNCTION  risk_pct (p_parcel_id IN NUMBER) RETURN NUMBER;   -- score of the best method
  PROCEDURE show_risk (p_parcel_id IN NUMBER);                -- message for the officer
END pkg_predict;
/

CREATE OR REPLACE PACKAGE BODY pkg_predict AS

  PROCEDURE evaluate IS
  BEGIN
    DELETE FROM prediction_eval;

    INSERT INTO prediction_eval (method, train_parcels, test_parcels, test_sectors, mae_disputes)
    WITH base AS (
      SELECT p.parcel_id,
             l.province_code || '-' || l.district_code                       AS district_key,
             l.province_code || '-' || l.district_code || '-' || l.sector_code AS sector_key,
             CASE WHEN MOD(p.household_id, c_test_every) = 0 THEN 'TEST' ELSE 'TRAIN' END AS part,
             CASE WHEN EXISTS (SELECT 1 FROM dispute d
                                WHERE d.parcel_id = p.parcel_id
                                  AND d.source = 'SURVEY') THEN 1 ELSE 0 END AS disputed
      FROM parcel p
      JOIN household h ON h.household_id = p.household_id
      JOIN location  l ON l.location_id  = h.location_id
    ),
    sector_rate AS (
      SELECT sector_key, AVG(disputed) AS rate FROM base WHERE part = 'TRAIN' GROUP BY sector_key
    ),
    district_rate AS (
      SELECT district_key, AVG(disputed) AS rate FROM base WHERE part = 'TRAIN' GROUP BY district_key
    ),
    test_sector AS (
      SELECT sector_key, MAX(district_key) AS district_key,
             COUNT(*) AS n, SUM(disputed) AS actual
      FROM base WHERE part = 'TEST' GROUP BY sector_key
    ),
    scored AS (
      SELECT t.n,
             t.actual,
             (SELECT COUNT(*) FROM base WHERE part = 'TRAIN') AS train_n,
             t.n * NVL(s.rate, NVL(d.rate, 0)) AS exp_sector,   -- no training parcels in the sector: use the district
             t.n * NVL(d.rate, 0)              AS exp_district
      FROM test_sector t
      LEFT JOIN sector_rate   s ON s.sector_key   = t.sector_key
      LEFT JOIN district_rate d ON d.district_key = t.district_key
    )
    SELECT 'SECTOR_RATE',
           MAX(train_n),
           SUM(n), COUNT(*), ROUND(AVG(ABS(exp_sector - actual)), 3)
    FROM scored
    UNION ALL
    SELECT 'DISTRICT_RATE',
           MAX(train_n),
           SUM(n), COUNT(*), ROUND(AVG(ABS(exp_district - actual)), 3)
    FROM scored;

    DBMS_OUTPUT.PUT_LINE('Prediction test: every ' || c_test_every || 'th household held out.');
    FOR r IN (SELECT method, train_parcels, test_parcels, test_sectors, mae_disputes
                FROM prediction_eval ORDER BY mae_disputes, method) LOOP
      DBMS_OUTPUT.PUT_LINE(RPAD(r.method, 14) || ' train ' || r.train_parcels ||
                           ', test ' || r.test_parcels || ' parcels in ' || r.test_sectors ||
                           ' sectors, MAE ' || TO_CHAR(r.mae_disputes, 'FM990.000') ||
                           ' disputed parcels per sector');
    END LOOP;
    DBMS_OUTPUT.PUT_LINE('Better method (lower error): ' || best_method);
  END evaluate;


  PROCEDURE score_parcels IS
    v_rows PLS_INTEGER;
  BEGIN
    DELETE FROM parcel_risk WHERE method IN ('SECTOR_RATE', 'DISTRICT_RATE');

    -- Rates learned on all households (the test above only measured the error).
    -- RISK_SCORE is stored as a fraction from 0 to 1 (constraint ck_risk_score);
    -- risk_pct turns it into a percent for the messages.
    INSERT INTO parcel_risk (parcel_id, method, risk_score, scored_at)
    WITH base AS (
      SELECT p.parcel_id,
             l.province_code || '-' || l.district_code                       AS district_key,
             l.province_code || '-' || l.district_code || '-' || l.sector_code AS sector_key,
             CASE WHEN EXISTS (SELECT 1 FROM dispute d
                                WHERE d.parcel_id = p.parcel_id
                                  AND d.source = 'SURVEY') THEN 1 ELSE 0 END AS disputed
      FROM parcel p
      JOIN household h ON h.household_id = p.household_id
      JOIN location  l ON l.location_id  = h.location_id
    ),
    sr AS (SELECT sector_key,   ROUND(AVG(disputed), 4) AS pct FROM base GROUP BY sector_key),
    dr AS (SELECT district_key, ROUND(AVG(disputed), 4) AS pct FROM base GROUP BY district_key)
    SELECT b.parcel_id, 'SECTOR_RATE', sr.pct, SYSDATE
      FROM base b JOIN sr ON sr.sector_key = b.sector_key
    UNION ALL
    SELECT b.parcel_id, 'DISTRICT_RATE', dr.pct, SYSDATE
      FROM base b JOIN dr ON dr.district_key = b.district_key;

    v_rows := SQL%ROWCOUNT;
    DBMS_OUTPUT.PUT_LINE('Saved ' || v_rows || ' risk scores in PARCEL_RISK (2 methods per parcel).');
  END score_parcels;


  PROCEDURE run_all IS
  BEGIN
    evaluate;
    score_parcels;
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('OK: prediction saved. Officers now see the ' || best_method || ' score.');
  EXCEPTION
    WHEN OTHERS THEN
      ROLLBACK;
      RAISE;
  END run_all;


  FUNCTION best_method RETURN VARCHAR2 IS
    v_method prediction_eval.method%TYPE;
  BEGIN
    SELECT method INTO v_method
      FROM (SELECT method FROM prediction_eval ORDER BY mae_disputes, method)
     WHERE ROWNUM = 1;
    RETURN v_method;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RETURN 'SECTOR_RATE';
  END best_method;


  FUNCTION risk_pct (p_parcel_id IN NUMBER) RETURN NUMBER IS
    v_pct NUMBER;   -- a percent (0-100), wider than the 0-1 column
  BEGIN
    SELECT ROUND(100 * risk_score, 2) INTO v_pct
      FROM parcel_risk
     WHERE parcel_id = p_parcel_id
       AND method    = best_method;
    RETURN v_pct;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RETURN NULL;
  END risk_pct;


  PROCEDURE show_risk (p_parcel_id IN NUMBER) IS
    v_pct    NUMBER;
    v_sector VARCHAR2(40);
  BEGIN
    v_pct := risk_pct(p_parcel_id);
    IF v_pct IS NULL THEN
      DBMS_OUTPUT.PUT_LINE('RISK: parcel ' || p_parcel_id || ' has no risk score yet (run pkg_predict.run_all).');
      RETURN;
    END IF;

    SELECT l.province_code || '-' || l.district_code || '-' || l.sector_code
      INTO v_sector
      FROM parcel p
      JOIN household h ON h.household_id = p.household_id
      JOIN location  l ON l.location_id  = h.location_id
     WHERE p.parcel_id = p_parcel_id;

    IF v_pct >= c_warn_pct THEN
      DBMS_OUTPUT.PUT_LINE('WARNING: parcel ' || p_parcel_id || ' is in sector ' || v_sector ||
                           ', where ' || TO_CHAR(v_pct, 'FM990.00') || '% of parcels had a dispute (' ||
                           best_method || '). Check for disputes before you approve.');
    ELSE
      DBMS_OUTPUT.PUT_LINE('RISK: parcel ' || p_parcel_id || ' is in sector ' || v_sector ||
                           ', expected dispute rate ' || TO_CHAR(v_pct, 'FM990.00') || '% (low).');
    END IF;
  EXCEPTION
    WHEN OTHERS THEN
      -- a missing score must never stop the officer's action
      DBMS_OUTPUT.PUT_LINE('RISK: could not read the risk score for parcel ' || p_parcel_id || '.');
  END show_risk;

END pkg_predict;
/

-- The system uses the prediction: every transfer prints the risk first
CREATE OR REPLACE TRIGGER trg_transfer_risk_warning
BEFORE INSERT ON transfer
FOR EACH ROW
BEGIN
  pkg_predict.show_risk(:NEW.parcel_id);
END;
/

-- ---------------------------------------------------------------------
-- Run the prediction
-- ---------------------------------------------------------------------
EXEC pkg_predict.run_all;

SELECT method, train_parcels, test_parcels, test_sectors, mae_disputes
FROM prediction_eval
ORDER BY mae_disputes;

SELECT * FROM v_ai_sector_risk ORDER BY sector_rate_pct DESC FETCH FIRST 5 ROWS ONLY;

-- A parcel with no open dispute in the riskiest sectors (for the demo)
SELECT ps.parcel_id, ps.household_id, ps.sector_key, pkg_predict.risk_pct(ps.parcel_id) AS risk_pct
FROM v_ai_parcel_summary ps
WHERE ps.disputes_open = 0
  AND ps.status = 'ACTIVE'
ORDER BY risk_pct DESC NULLS LAST, ps.parcel_id
FETCH FIRST 3 ROWS ONLY;

-- Demo (run by hand, it changes data):
--   EXEC pkg_predict.show_risk(<parcel_id from the query above>);
--   EXEC pkg_land.transfer_parcel('officer1', <parcel_id>, <another household_id>);
-- Expected: a WARNING line from the trigger, then the OK line from pkg_land.

SELECT object_name, object_type, status
FROM user_objects
WHERE object_name IN ('PKG_PREDICT', 'TRG_TRANSFER_RISK_WARNING', 'PREDICTION_EVAL')
ORDER BY object_name, object_type;
-- expected: all VALID

SELECT name, type, line, text FROM user_errors ORDER BY name, type, sequence;
-- expected: no rows selected
