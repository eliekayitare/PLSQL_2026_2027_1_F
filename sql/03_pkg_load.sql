-- =====================================================================
-- Food Safe Watch - 03_pkg_load.sql
-- Run as FOODSAFE (XEPDB1).
--
-- CLEAN LOAD: raw rows (external table) -> clean rows -> final tables.
--
--   Phase 1  VALIDATE  - read raw rows in batches with BULK COLLECT ... LIMIT,
--                        check each row, sort it into "clean" or "rejected",
--                        write both lists with FORALL.
--   Phase 2  DISTRIBUTE - move the clean rows into the 8 final tables
--                        (boroughs, cuisines, types, violation codes,
--                        restaurants, inspections, inspection_violations).
--   Phase 3  REPORT    - save counts in LOAD_RUNS and print the load report.
--
-- Objects in this script:
--   1. STG_CLEAN_ROWS     staging table for rows that passed every check
--   2. FN_COMPUTE_GRADE   the ONE function that turns a score into A/B/C (rule 4)
--   3. FN_CLEAN_TEXT      cleans free text (quotes, symbols, extra spaces)
--   4. FN_VIOLATION_CATEGORY  reads the free-text description and returns a
--                         category (unstructured text -> structured value)
--   5. PKG_LOAD           package: RUN_LOAD and PRINT_REPORT
--   6. The call that runs the load, and checks
-- =====================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED

-- =====================================================================
-- 1. STG_CLEAN_ROWS - rows that passed validation, already converted
--    to the right types (NUMBER, DATE). Emptied at the start of every load.
-- =====================================================================
BEGIN
  EXECUTE IMMEDIATE 'DROP TABLE stg_clean_rows';
EXCEPTION
  WHEN OTHERS THEN
    IF SQLCODE != -942 THEN RAISE; END IF;
END;
/

CREATE TABLE stg_clean_rows (
  run_id           NUMBER,
  camis            NUMBER(10),
  dba              VARCHAR2(100),
  boro             VARCHAR2(20),
  building         VARCHAR2(15),
  street           VARCHAR2(60),
  zipcode          VARCHAR2(5),
  phone            VARCHAR2(15),
  cuisine          VARCHAR2(40),
  inspection_date  DATE,
  inspection_type  VARCHAR2(70),
  action_text      VARCHAR2(150),
  violation_code   VARCHAR2(10),
  violation_desc   VARCHAR2(400),
  critical_flag    VARCHAR2(15),
  score            NUMBER(3),
  latitude         NUMBER(10,7),
  longitude        NUMBER(10,7)
);

-- =====================================================================
-- 2. FN_COMPUTE_GRADE - rule 4: the grade is worked out from the score,
--    never typed by hand. The limits come from SCORE_LIMITS, so an admin
--    can change them without changing code.
-- =====================================================================
CREATE OR REPLACE FUNCTION fn_compute_grade (p_score IN NUMBER)
  RETURN CHAR
IS
  v_a_max  score_limits.limit_value%TYPE;
  v_b_max  score_limits.limit_value%TYPE;
BEGIN
  IF p_score IS NULL THEN
    RETURN NULL;
  END IF;

  SELECT limit_value INTO v_a_max FROM score_limits WHERE limit_name = 'GRADE_A_MAX';
  SELECT limit_value INTO v_b_max FROM score_limits WHERE limit_name = 'GRADE_B_MAX';

  IF p_score <= v_a_max THEN
    RETURN 'A';
  ELSIF p_score <= v_b_max THEN
    RETURN 'B';
  ELSE
    RETURN 'C';
  END IF;
END fn_compute_grade;
/

-- =====================================================================
-- 3. FN_CLEAN_TEXT - cleaning the UNSTRUCTURED (free-text) columns.
--    Problems found in the text (Bronx + Staten Island):
--      * curly (typographic) quotes and apostrophes -> straight quotes " '
--      * the ordinal sign used for degrees ("41oF") -> the word "degrees"
--      * double / triple spaces ("EAST   54 STREET") -> one space
--      * spaces at the start or end                -> removed
--    UNISTR('\201C') is the curly quote written as a code, so this file
--    stays plain ASCII and opens correctly on any computer.
-- =====================================================================
CREATE OR REPLACE FUNCTION fn_clean_text (p_text IN VARCHAR2)
  RETURN VARCHAR2
IS
  v_text  VARCHAR2(4000);
BEGIN
  IF p_text IS NULL THEN
    RETURN NULL;
  END IF;

  v_text := p_text;
  v_text := REPLACE(v_text, UNISTR('\201C'), '"');          -- left curly quote
  v_text := REPLACE(v_text, UNISTR('\201D'), '"');          -- right curly quote
  v_text := REPLACE(v_text, UNISTR('\2019'), '''');         -- curly apostrophe
  v_text := REPLACE(v_text, UNISTR('\00BA'), ' degrees ');  -- ordinal sign used as degree
  v_text := REGEXP_REPLACE(v_text, ' {2,}', ' ');            -- many spaces -> one
  RETURN TRIM(v_text);
END fn_clean_text;
/

-- =====================================================================
-- 4. FN_VIOLATION_CATEGORY - turns the free-text violation description
--    into one of 6 categories, by looking for key words.
--    The rules are checked in order; the first match wins.
--    Example: "Evidence of mice or live mice present..." -> Pests and animals
-- =====================================================================
CREATE OR REPLACE FUNCTION fn_violation_category (p_description IN VARCHAR2)
  RETURN VARCHAR2
IS
  v_text  VARCHAR2(4000) := LOWER(fn_clean_text(p_description));
BEGIN
  IF v_text IS NULL THEN
    RETURN 'Other';
  ELSIF REGEXP_LIKE(v_text, 'mice|rats|roach|flies|vermin|insect|pest|animal') THEN
    RETURN 'Pests and animals';
  ELSIF REGEXP_LIKE(v_text, 'bulb') THEN
    RETURN 'Facility and equipment';
  ELSIF REGEXP_LIKE(v_text, 'poster|sign |signs|sign$|posted|permit |permit$|certificate|'
                         || 'letter grade|calorie|trans fat|nutrition|misbrand|document|'
                         || 'haccp plan not approved|records and logs|order of|notice of|'
                         || 'officer|smoke-free|smoke free|no smoking|smokers|smoking products|'
                         || 'ashtray|tobacco|electronic cigarette|sfaa|frozen dessert') THEN
    RETURN 'Permits, signs and paperwork';
  ELSIF REGEXP_LIKE(v_text, 'hand wash|handwash|hands|bare hand|food worker|glove|hair|'
                         || 'fingernail|personal cleanliness') THEN
    RETURN 'Worker hygiene';
  ELSIF REGEXP_LIKE(v_text, 'adulterat|contaminat|unapproved|unknown source|approved source|'
                         || 'raw|cross|spoil|protected|reused|canned|dented|eggs|pasteur|'
                         || 'toxic chemical') THEN
    RETURN 'Food handling and source';
  ELSIF REGEXP_LIKE(v_text, 'degrees|temperature|cooled|reheat|thaw|hot holding|hot food|'
                         || 'cold food|frozen') THEN
    RETURN 'Food temperature';
  ELSIF REGEXP_LIKE(v_text, 'sewage|toilet|plumbing|surface|equipment|ventilat|light|floor|'
                         || 'wall|ceiling|garbage|refuse|thermometer|sink|water|utensil|wiping|'
                         || 'cloth|living|sleeping|nuisance|gas|vapor|polystyrene') THEN
    RETURN 'Facility and equipment';
  ELSE
    RETURN 'Other';
  END IF;
END fn_violation_category;
/

-- =====================================================================
-- 5. PKG_LOAD - specification (what other code can call)
-- =====================================================================
CREATE OR REPLACE PACKAGE pkg_load AS

  -- Custom exceptions with their own error numbers
  e_not_allowed  EXCEPTION;
  PRAGMA EXCEPTION_INIT(e_not_allowed, -20001);
  e_bad_input    EXCEPTION;
  PRAGMA EXCEPTION_INIT(e_bad_input, -20002);

  -- Rows processed per batch (BULK COLLECT ... LIMIT)
  c_batch_size  CONSTANT PLS_INTEGER := 5000;

  -- Load the boroughs given in p_boroughs (comma separated, exact names).
  -- Only an ACTIVE ADMIN may run it.
  PROCEDURE run_load (
    p_username  IN VARCHAR2,
    p_boroughs  IN VARCHAR2 DEFAULT 'Bronx,Staten Island'
  );

  -- Print the load report of one run (default: the latest run)
  PROCEDURE print_report (p_run_id IN NUMBER DEFAULT NULL);

END pkg_load;
/

-- =====================================================================
-- 5. PKG_LOAD - body (how it works)
-- =====================================================================
CREATE OR REPLACE PACKAGE BODY pkg_load AS

  -- ---------------------------------------------------------------
  -- Cursor over the raw rows of the chosen boroughs.
  -- ROW_NUMBER numbers repeated rows: the 1st copy of a
  -- (restaurant, date, type, violation) gets rn = 1, extra copies get 2, 3...
  -- so every rn > 1 is a duplicate.
  -- ---------------------------------------------------------------
  CURSOR c_raw (p_list VARCHAR2) IS
    SELECT s.*,
           ROW_NUMBER() OVER (PARTITION BY s.camis, s.inspection_date,
                                           s.inspection_type, s.violation_code
                              ORDER BY s.camis) AS rn
    FROM   stg_inspections_ext s
    WHERE  INSTR(',' || p_list || ',', ',' || s.boro || ',') > 0;

  -- Collection types used with BULK COLLECT / FORALL
  TYPE t_raw_tab   IS TABLE OF c_raw%ROWTYPE;
  TYPE t_clean_tab IS TABLE OF stg_clean_rows%ROWTYPE;

  TYPE t_reject_rec IS RECORD (
    camis            VARCHAR2(20),
    dba              VARCHAR2(100),
    boro             VARCHAR2(20),
    inspection_date  VARCHAR2(20),
    inspection_type  VARCHAR2(70),
    violation_code   VARCHAR2(10),
    score            VARCHAR2(10),
    reason           VARCHAR2(200)
  );
  TYPE t_reject_tab IS TABLE OF t_reject_rec;

  -- ---------------------------------------------------------------
  -- Private helpers (not in the spec, so only this package can use them)
  -- ---------------------------------------------------------------

  -- Text -> number. Returns NULL instead of failing on bad text.
  FUNCTION to_number_safe (p_text IN VARCHAR2) RETURN NUMBER IS
  BEGIN
    RETURN TO_NUMBER(TRIM(p_text));
  EXCEPTION
    WHEN VALUE_ERROR THEN
      RETURN NULL;
  END to_number_safe;

  -- Text MM/DD/YYYY -> date. Returns NULL instead of failing on bad text.
  FUNCTION to_date_safe (p_text IN VARCHAR2) RETURN DATE IS
  BEGIN
    RETURN TO_DATE(TRIM(p_text), 'MM/DD/YYYY');
  EXCEPTION
    WHEN OTHERS THEN
      RETURN NULL;
  END to_date_safe;

  -- Only an active ADMIN may load data.
  -- (Step 4 will move this check into the shared security package.)
  PROCEDURE check_admin (p_username IN VARCHAR2) IS
    v_role    roles.role_name%TYPE;
    v_active  app_users.is_active%TYPE;
  BEGIN
    SELECT r.role_name, u.is_active
    INTO   v_role, v_active
    FROM   app_users u
    JOIN   roles r ON r.role_id = u.role_id
    WHERE  u.username = LOWER(TRIM(p_username));

    IF v_active = 'N' THEN
      RAISE_APPLICATION_ERROR(-20001,
        'Account "' || p_username || '" is inactive and cannot perform any action (rule 1).');
    ELSIF v_role <> 'ADMIN' THEN
      RAISE_APPLICATION_ERROR(-20001,
        'Only an ADMIN can load data (rule 2). User "' || p_username || '" has role ' || v_role || '.');
    END IF;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20001, 'Unknown user "' || p_username || '".');
  END check_admin;

  -- ---------------------------------------------------------------
  -- RUN_LOAD
  -- ---------------------------------------------------------------
  PROCEDURE run_load (
    p_username  IN VARCHAR2,
    p_boroughs  IN VARCHAR2 DEFAULT 'Bronx,Staten Island'
  ) IS
    v_run_id      load_runs.run_id%TYPE;
    v_raw         t_raw_tab;
    v_clean       t_clean_tab  := t_clean_tab();
    v_rejects     t_reject_tab := t_reject_tab();
    v_reason      VARCHAR2(200);
    v_date        DATE;
    v_score       NUMBER;
    v_camis       NUMBER;
    v_read        NUMBER := 0;
    v_dups        NUMBER := 0;
    v_rejected    NUMBER := 0;
    v_text_fixed  NUMBER := 0;
    v_street      VARCHAR2(200);
    v_restaurants NUMBER := 0;
    v_inspections NUMBER := 0;
    v_violations  NUMBER := 0;
  BEGIN
    -- ---- Checks before starting ----
    check_admin(p_username);

    IF p_boroughs IS NULL THEN
      RAISE_APPLICATION_ERROR(-20002, 'Give at least one borough to load.');
    END IF;

    -- The file uses "." as decimal point (40.85). Make sure this session does too.
    EXECUTE IMMEDIATE q'[ALTER SESSION SET NLS_NUMERIC_CHARACTERS = '.,']';

    -- ---- Open the load report row (committed, so it survives a failure) ----
    INSERT INTO load_runs (boroughs, run_by)
    VALUES (p_boroughs, LOWER(p_username))
    RETURNING run_id INTO v_run_id;
    COMMIT;

    DELETE FROM stg_clean_rows;

    -- =============================================================
    -- PHASE 1: VALIDATE, batch by batch
    -- =============================================================
    OPEN c_raw(p_boroughs);
    LOOP
      FETCH c_raw BULK COLLECT INTO v_raw LIMIT c_batch_size;
      EXIT WHEN v_raw.COUNT = 0;

      v_clean.DELETE;
      v_rejects.DELETE;

      FOR i IN 1 .. v_raw.COUNT LOOP
        v_read   := v_read + 1;
        v_reason := NULL;
        v_camis  := to_number_safe(v_raw(i).camis);
        v_date   := to_date_safe(v_raw(i).inspection_date);
        v_score  := to_number_safe(v_raw(i).score);

        -- Checks in order; the first failed check is the reason kept.
        IF v_raw(i).rn > 1 THEN
          v_reason := 'Duplicate row (same restaurant, date, type and violation)';
          v_dups   := v_dups + 1;
        ELSIF v_camis IS NULL THEN
          v_reason := 'Restaurant ID (CAMIS) is missing or not a number';
        ELSIF v_raw(i).inspection_date = '01/01/1900' THEN
          v_reason := 'Placeholder date 01/01/1900 - not yet inspected (rule 3)';
        ELSIF v_date IS NULL THEN
          v_reason := 'Inspection date missing or not in MM/DD/YYYY format';
        ELSIF v_date > SYSDATE THEN
          v_reason := 'Inspection date is in the future (rule 3)';
        ELSIF v_raw(i).dba IS NULL THEN
          v_reason := 'Restaurant name is missing';
        ELSIF v_raw(i).inspection_type IS NULL THEN
          v_reason := 'Inspection type is missing';
        ELSIF v_raw(i).score IS NULL THEN
          v_reason := 'Score is missing';
        ELSIF v_score IS NULL THEN
          v_reason := 'Score is not a number';
        ELSIF v_score < 0 THEN
          v_reason := 'Score is negative (rule 3)';
        ELSIF v_raw(i).violation_code IS NOT NULL
              AND NVL(v_raw(i).critical_flag, '?')
                  NOT IN ('Critical', 'Not Critical', 'Not Applicable') THEN
          v_reason := 'Unknown critical flag';
        END IF;

        IF v_reason IS NOT NULL THEN
          -- Bad row: keep it with the reason
          v_rejects.EXTEND;
          v_rejects(v_rejects.LAST).camis           := SUBSTR(v_raw(i).camis, 1, 20);
          v_rejects(v_rejects.LAST).dba             := SUBSTR(v_raw(i).dba, 1, 100);
          v_rejects(v_rejects.LAST).boro            := SUBSTR(v_raw(i).boro, 1, 20);
          v_rejects(v_rejects.LAST).inspection_date := SUBSTR(v_raw(i).inspection_date, 1, 20);
          v_rejects(v_rejects.LAST).inspection_type := SUBSTR(v_raw(i).inspection_type, 1, 70);
          v_rejects(v_rejects.LAST).violation_code  := SUBSTR(v_raw(i).violation_code, 1, 10);
          v_rejects(v_rejects.LAST).score           := SUBSTR(v_raw(i).score, 1, 10);
          v_rejects(v_rejects.LAST).reason          := v_reason;
        ELSE
          -- Good row: convert and clean the values
          v_clean.EXTEND;
          v_clean(v_clean.LAST).run_id          := v_run_id;
          v_clean(v_clean.LAST).camis           := v_camis;
          -- Names in UPPER CASE like the rest of the file (591 rows were mixed case)
          v_clean(v_clean.LAST).dba             := SUBSTR(UPPER(fn_clean_text(v_raw(i).dba)), 1, 100);
          v_clean(v_clean.LAST).boro            := TRIM(v_raw(i).boro);
          v_clean(v_clean.LAST).building        := SUBSTR(TRIM(v_raw(i).building), 1, 15);
          -- Street: clean text, upper case, and write the street type in full
          -- (AVE -> AVENUE, ST -> STREET ...) only at the END of the name,
          -- so "ST NICHOLAS AVENUE" (Saint) is not changed.
          v_street := UPPER(fn_clean_text(v_raw(i).street));
          v_street := REGEXP_REPLACE(v_street, ' AVE$',  ' AVENUE');
          v_street := REGEXP_REPLACE(v_street, ' ST$',   ' STREET');
          v_street := REGEXP_REPLACE(v_street, ' BLVD$', ' BOULEVARD');
          v_street := REGEXP_REPLACE(v_street, ' RD$',   ' ROAD');
          v_clean(v_clean.LAST).street          := SUBSTR(v_street, 1, 60);
          -- Zip code must be exactly 5 digits, otherwise unknown
          v_clean(v_clean.LAST).zipcode         := CASE WHEN REGEXP_LIKE(v_raw(i).zipcode, '^[0-9]{5}$')
                                                        THEN v_raw(i).zipcode END;
          v_clean(v_clean.LAST).phone           := SUBSTR(TRIM(v_raw(i).phone), 1, 15);
          -- "Not Listed/Not Applicable" is not a cuisine: store it as unknown (NULL)
          v_clean(v_clean.LAST).cuisine         := CASE WHEN TRIM(v_raw(i).cuisine) = 'Not Listed/Not Applicable'
                                                        THEN NULL
                                                        ELSE SUBSTR(TRIM(v_raw(i).cuisine), 1, 40) END;
          v_clean(v_clean.LAST).inspection_date := v_date;
          v_clean(v_clean.LAST).inspection_type := SUBSTR(TRIM(v_raw(i).inspection_type), 1, 70);
          v_clean(v_clean.LAST).action_text     := SUBSTR(fn_clean_text(v_raw(i).action_text), 1, 150);
          v_clean(v_clean.LAST).violation_code  := TRIM(v_raw(i).violation_code);
          v_clean(v_clean.LAST).violation_desc  := SUBSTR(fn_clean_text(v_raw(i).violation_desc), 1, 400);
          v_clean(v_clean.LAST).critical_flag   := v_raw(i).critical_flag;
          v_clean(v_clean.LAST).score           := v_score;
          -- Latitude/longitude 0 means "unknown location", store as NULL
          v_clean(v_clean.LAST).latitude        := NULLIF(to_number_safe(v_raw(i).latitude), 0);
          v_clean(v_clean.LAST).longitude       := NULLIF(to_number_safe(v_raw(i).longitude), 0);

          -- Count rows whose free text had to be fixed (for the load report)
          IF NVL(v_clean(v_clean.LAST).violation_desc, '~') <> NVL(v_raw(i).violation_desc, '~')
             OR v_clean(v_clean.LAST).dba <> v_raw(i).dba
             OR NVL(v_clean(v_clean.LAST).street, '~') <> NVL(v_raw(i).street, '~') THEN
            v_text_fixed := v_text_fixed + 1;
          END IF;
        END IF;
      END LOOP;

      -- Write this batch: one round trip per list instead of one per row
      FORALL i IN 1 .. v_clean.COUNT
        INSERT INTO stg_clean_rows VALUES v_clean(i);

      FORALL i IN 1 .. v_rejects.COUNT
        INSERT INTO rejected_rows (run_id, camis, dba, boro, inspection_date,
                                   inspection_type, violation_code, score, reject_reason)
        VALUES (v_run_id, v_rejects(i).camis, v_rejects(i).dba, v_rejects(i).boro,
                v_rejects(i).inspection_date, v_rejects(i).inspection_type,
                v_rejects(i).violation_code, v_rejects(i).score, v_rejects(i).reason);

      v_rejected := v_rejected + v_rejects.COUNT;
    END LOOP;
    CLOSE c_raw;

    -- =============================================================
    -- PHASE 2: DISTRIBUTE the clean rows into the final tables.
    -- Parents first (lookups, restaurants), then children.
    -- NOT EXISTS makes every step safe to run again.
    -- =============================================================
    INSERT INTO boroughs (borough_name)
    SELECT DISTINCT c.boro
    FROM   stg_clean_rows c
    WHERE  NOT EXISTS (SELECT 1 FROM boroughs b WHERE b.borough_name = c.boro);

    INSERT INTO cuisines (cuisine_name)
    SELECT DISTINCT c.cuisine
    FROM   stg_clean_rows c
    WHERE  c.cuisine IS NOT NULL
    AND    NOT EXISTS (SELECT 1 FROM cuisines x WHERE x.cuisine_name = c.cuisine);

    INSERT INTO inspection_types (type_name, is_reinspection)
    SELECT DISTINCT c.inspection_type,
           CASE WHEN c.inspection_type LIKE '%Re-inspection%' THEN 'Y' ELSE 'N' END
    FROM   stg_clean_rows c
    WHERE  NOT EXISTS (SELECT 1 FROM inspection_types t WHERE t.type_name = c.inspection_type);

    INSERT INTO violation_codes (violation_code, description, critical_flag, category)
    SELECT c.violation_code,
           NVL(MAX(c.violation_desc), '(no description)'),
           MAX(c.critical_flag),
           fn_violation_category(MAX(c.violation_desc))
    FROM   stg_clean_rows c
    WHERE  c.violation_code IS NOT NULL
    AND    NOT EXISTS (SELECT 1 FROM violation_codes v WHERE v.violation_code = c.violation_code)
    GROUP  BY c.violation_code;

    INSERT INTO restaurants (restaurant_id, dba_name, borough_id, cuisine_id,
                             building, street, zipcode, phone, latitude, longitude)
    SELECT c.camis, MAX(c.dba), MAX(b.borough_id), MAX(x.cuisine_id),
           MAX(c.building), MAX(c.street), MAX(c.zipcode), MAX(c.phone),
           MAX(c.latitude), MAX(c.longitude)
    FROM   stg_clean_rows c
    JOIN   boroughs b      ON b.borough_name = c.boro
    LEFT   JOIN cuisines x ON x.cuisine_name = c.cuisine
    WHERE  NOT EXISTS (SELECT 1 FROM restaurants r WHERE r.restaurant_id = c.camis)
    GROUP  BY c.camis;
    v_restaurants := SQL%ROWCOUNT;

    -- One inspection = one (restaurant, date, type). The raw file repeats it
    -- once per violation, so GROUP BY folds those rows into one.
    INSERT INTO inspections (restaurant_id, type_id, inspection_date, score, grade,
                             critical_count, action_text, source)
    SELECT c.camis, t.type_id, c.inspection_date,
           MAX(c.score),
           fn_compute_grade(MAX(c.score)),
           COUNT(DISTINCT CASE WHEN c.critical_flag = 'Critical' THEN c.violation_code END),
           MAX(c.action_text),
           'LOAD'
    FROM   stg_clean_rows c
    JOIN   inspection_types t ON t.type_name = c.inspection_type
    WHERE  NOT EXISTS (SELECT 1 FROM inspections i
                       WHERE  i.restaurant_id   = c.camis
                       AND    i.inspection_date = c.inspection_date
                       AND    i.type_id         = t.type_id)
    GROUP  BY c.camis, t.type_id, c.inspection_date;
    v_inspections := SQL%ROWCOUNT;

    INSERT INTO inspection_violations (inspection_id, violation_code)
    SELECT DISTINCT i.inspection_id, c.violation_code
    FROM   stg_clean_rows c
    JOIN   inspection_types t ON t.type_name = c.inspection_type
    JOIN   inspections i      ON i.restaurant_id   = c.camis
                             AND i.inspection_date = c.inspection_date
                             AND i.type_id         = t.type_id
    WHERE  c.violation_code IS NOT NULL
    AND    NOT EXISTS (SELECT 1 FROM inspection_violations v
                       WHERE  v.inspection_id  = i.inspection_id
                       AND    v.violation_code = c.violation_code);
    v_violations := SQL%ROWCOUNT;

    -- =============================================================
    -- PHASE 3: REPORT
    -- =============================================================
    UPDATE load_runs
    SET    finished_at        = SYSDATE,
           rows_read          = v_read,
           rows_duplicate     = v_dups,
           rows_rejected      = v_rejected,
           rows_text_cleaned  = v_text_fixed,
           restaurants_loaded = v_restaurants,
           inspections_loaded = v_inspections,
           violations_loaded  = v_violations,
           status             = 'DONE'
    WHERE  run_id = v_run_id;

    COMMIT;
    print_report(v_run_id);

  EXCEPTION
    WHEN e_not_allowed OR e_bad_input THEN
      RAISE;                         -- clear message already, nothing to undo
    WHEN OTHERS THEN
      IF c_raw%ISOPEN THEN CLOSE c_raw; END IF;
      ROLLBACK;
      IF v_run_id IS NOT NULL THEN
        UPDATE load_runs SET status = 'FAILED', finished_at = SYSDATE
        WHERE  run_id = v_run_id;
        COMMIT;
      END IF;
      RAISE;
  END run_load;

  -- ---------------------------------------------------------------
  -- PRINT_REPORT - what was loaded and what was rejected, and why
  -- ---------------------------------------------------------------
  PROCEDURE print_report (p_run_id IN NUMBER DEFAULT NULL) IS
    v_run       load_runs%ROWTYPE;
    v_outliers  NUMBER;

    CURSOR c_reasons (p_id NUMBER) IS
      SELECT reject_reason, COUNT(*) AS cnt
      FROM   rejected_rows
      WHERE  run_id = p_id
      GROUP  BY reject_reason
      ORDER  BY cnt DESC;
  BEGIN
    SELECT * INTO v_run
    FROM   load_runs
    WHERE  run_id = NVL(p_run_id, (SELECT MAX(run_id) FROM load_runs));

    DBMS_OUTPUT.PUT_LINE('==============================================================');
    DBMS_OUTPUT.PUT_LINE(' FOOD SAFE WATCH - LOAD REPORT  (run ' || v_run.run_id || ')');
    DBMS_OUTPUT.PUT_LINE('==============================================================');
    DBMS_OUTPUT.PUT_LINE(RPAD(' Boroughs',            24) || ': ' || v_run.boroughs);
    DBMS_OUTPUT.PUT_LINE(RPAD(' Run by',              24) || ': ' || v_run.run_by);
    DBMS_OUTPUT.PUT_LINE(RPAD(' Started',             24) || ': ' || TO_CHAR(v_run.started_at,  'YYYY-MM-DD HH24:MI:SS'));
    DBMS_OUTPUT.PUT_LINE(RPAD(' Finished',            24) || ': ' || TO_CHAR(v_run.finished_at, 'YYYY-MM-DD HH24:MI:SS'));
    DBMS_OUTPUT.PUT_LINE(RPAD(' Status',              24) || ': ' || v_run.status);
    DBMS_OUTPUT.PUT_LINE('--------------------------------------------------------------');
    DBMS_OUTPUT.PUT_LINE(RPAD(' Raw rows read',       24) || ': ' || LPAD(v_run.rows_read, 8));
    DBMS_OUTPUT.PUT_LINE(RPAD(' Rows rejected',       24) || ': ' || LPAD(v_run.rows_rejected, 8)
                         || '  (of which duplicates: ' || v_run.rows_duplicate || ')');
    DBMS_OUTPUT.PUT_LINE(RPAD(' Rows accepted',       24) || ': ' || LPAD(v_run.rows_read - v_run.rows_rejected, 8));
    DBMS_OUTPUT.PUT_LINE(RPAD(' Accepted, text fixed', 24) || ': ' || LPAD(v_run.rows_text_cleaned, 8)
                         || '  (quotes, symbols, spaces, case, street types)');
    DBMS_OUTPUT.PUT_LINE('--------------------------------------------------------------');
    DBMS_OUTPUT.PUT_LINE(RPAD(' Restaurants loaded',  24) || ': ' || LPAD(v_run.restaurants_loaded, 8));
    DBMS_OUTPUT.PUT_LINE(RPAD(' Inspections loaded',  24) || ': ' || LPAD(v_run.inspections_loaded, 8));
    DBMS_OUTPUT.PUT_LINE(RPAD(' Violations loaded',   24) || ': ' || LPAD(v_run.violations_loaded, 8));

    -- Outliers: scores above 100 are rare but REAL (very bad inspections),
    -- so they are kept and reported, not rejected.
    SELECT COUNT(*) INTO v_outliers FROM inspections WHERE score > 100;
    DBMS_OUTPUT.PUT_LINE(RPAD(' Outlier scores > 100',  24) || ': ' || LPAD(v_outliers, 8)
                         || '  (kept: real severe inspections)');
    DBMS_OUTPUT.PUT_LINE('--------------------------------------------------------------');
    DBMS_OUTPUT.PUT_LINE(' Rejected rows by reason:');

    FOR r IN c_reasons(v_run.run_id) LOOP
      DBMS_OUTPUT.PUT_LINE('   ' || LPAD(r.cnt, 6) || '  ' || r.reject_reason);
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('==============================================================');
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      DBMS_OUTPUT.PUT_LINE('No load run found.');
  END print_report;

END pkg_load;
/

-- Show compile errors, if any (empty = good)
SELECT name, type, line, text FROM user_errors ORDER BY name, line;

-- =====================================================================
-- 6. RUN THE LOAD (as admin1)
-- =====================================================================
BEGIN
  pkg_load.run_load(p_username => 'admin1');
END;
/

-- =====================================================================
-- CHECKS - run one at a time (Ctrl+Enter)
-- =====================================================================

-- Rows now in each table
SELECT 'BOROUGHS' AS table_name, COUNT(*) AS row_count FROM boroughs
UNION ALL SELECT 'CUISINES',              COUNT(*) FROM cuisines
UNION ALL SELECT 'INSPECTION_TYPES',      COUNT(*) FROM inspection_types
UNION ALL SELECT 'VIOLATION_CODES',       COUNT(*) FROM violation_codes
UNION ALL SELECT 'RESTAURANTS',           COUNT(*) FROM restaurants
UNION ALL SELECT 'INSPECTIONS',           COUNT(*) FROM inspections
UNION ALL SELECT 'INSPECTION_VIOLATIONS', COUNT(*) FROM inspection_violations
UNION ALL SELECT 'REJECTED_ROWS',         COUNT(*) FROM rejected_rows;

-- Grades worked out by fn_compute_grade
SELECT grade, COUNT(*) AS inspections
FROM   inspections
GROUP  BY grade
ORDER  BY grade;

-- Unstructured -> structured: violations per category (from the free text)
SELECT v.category,
       COUNT(DISTINCT v.violation_code) AS codes,
       COUNT(*)                         AS times_cited
FROM   inspection_violations iv
JOIN   violation_codes v ON v.violation_code = iv.violation_code
GROUP  BY v.category
ORDER  BY times_cited DESC;

-- Before / after text cleaning, for one description and one street
SELECT s.violation_desc AS raw_text,
       c.description    AS cleaned_text,
       c.category
FROM   stg_inspections_ext s
JOIN   violation_codes c ON c.violation_code = s.violation_code
WHERE  s.violation_code = '02G'
FETCH FIRST 1 ROWS ONLY;

-- A few rejected rows, with their reasons
SELECT reject_reason, camis, dba, inspection_date, score
FROM   rejected_rows
ORDER  BY reject_id
FETCH FIRST 10 ROWS ONLY;

-- Security test: a PUBLIC user must NOT be able to load (expect ORA-20001)
BEGIN
  pkg_load.run_load(p_username => 'public1');
END;
/
