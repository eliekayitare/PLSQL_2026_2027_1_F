-- 03_pkg_load.sql | Load S2 survey data from STG_S2 into LOCATION, HOUSEHOLD, PARCEL, DISPUTE
-- Student: Mbabazi Keza Fidelis, 20251SEN178, Group F
-- Uses: cursor, BULK COLLECT ... LIMIT, FORALL, custom exception, load report.
-- Every rejected row is saved in LOAD_REJECT with its reason. Nothing is lost.
--
-- DECISIONS (explain these in your video and README):
--  1. One survey household = one owner (the survey has no owner names).
--  2. Units: hectare (x10,000) and square meter (x1) are converted to square meters.
--     "sq steps" and "sq r" have no safe conversion, so those rows are rejected.
--  3. Area above 100 hectares is treated as an outlier and rejected.
--  4. Duplicate parcel (same household + parcel number): the first copy is loaded, later copies are rejected.
--  5. Missing "registered" answer is stored as N (not registered). Missing acquisition type is stored as NULL.
--  6. Disputes from the survey are loaded with source = 'SURVEY':
--     demarcation dispute (s2q31 = 1): CLOSED if an adjudication outcome exists (s2q34), else OPEN
--     registration dispute (s2q36 = 1): CLOSED if resolved (s2q39 = 1), else OPEN
--     The survey has no dates, so opened_date and resolution_date stay empty.

CREATE OR REPLACE PACKAGE pkg_load AS
  PROCEDURE load_s2;                                           -- run the load
  PROCEDURE report (p_load_run_id IN NUMBER DEFAULT NULL);     -- print the load report (latest run by default)
  PROCEDURE clear_loaded_data;                                 -- empty the target tables to load again
END pkg_load;
/

CREATE OR REPLACE PACKAGE BODY pkg_load AS

  c_max_area_sqm  CONSTANT NUMBER := 1000000;   -- 100 hectares
  c_batch         CONSTANT PLS_INTEGER := 1000; -- rows per BULK COLLECT

  e_already_loaded EXCEPTION;
  PRAGMA EXCEPTION_INIT (e_already_loaded, -20900);

  TYPE t_num IS TABLE OF NUMBER        INDEX BY PLS_INTEGER;
  TYPE t_chr IS TABLE OF VARCHAR2(1)   INDEX BY PLS_INTEGER;
  TYPE t_txt IS TABLE OF VARCHAR2(1000) INDEX BY PLS_INTEGER;
  TYPE t_seen IS TABLE OF PLS_INTEGER  INDEX BY VARCHAR2(200);

  g_unit_id   t_num;   -- survey unit code (1,2) -> UNIT.unit_id
  g_unit_sqm  t_num;   -- survey unit code (1,2) -> square meters in one unit

  ---------------------------------------------------------------
  -- Text to number. Returns NULL if empty or not a number.
  ---------------------------------------------------------------
  FUNCTION to_num (p IN VARCHAR2) RETURN NUMBER IS
  BEGIN
    RETURN TO_NUMBER (TRIM (p), '999999999999D99999', 'NLS_NUMERIC_CHARACTERS=''.,''');
  EXCEPTION
    WHEN VALUE_ERROR OR INVALID_NUMBER THEN
      RETURN NULL;
  END to_num;

  ---------------------------------------------------------------
  -- Read the unit conversion factors from the UNIT table
  ---------------------------------------------------------------
  PROCEDURE load_units IS
  BEGIN
    SELECT unit_id, to_sqm INTO g_unit_id(1), g_unit_sqm(1) FROM unit WHERE unit_name = 'Hectare';
    SELECT unit_id, to_sqm INTO g_unit_id(2), g_unit_sqm(2) FROM unit WHERE unit_name = 'Square meter';
  END load_units;

  ---------------------------------------------------------------
  -- Check one staging row. o_reason is NULL when the row is good.
  ---------------------------------------------------------------
  PROCEDURE check_row (r        IN  stg_s2%ROWTYPE,
                       o_reason OUT VARCHAR2,
                       o_area   OUT NUMBER,
                       o_sqm    OUT NUMBER) IS
    v_unit NUMBER;
    v_use  NUMBER;
  BEGIN
    o_reason := NULL;
    o_area   := NULL;
    o_sqm    := NULL;

    IF to_num (r.id0) IS NULL OR to_num (r.id2) IS NULL OR to_num (r.id3) IS NULL
       OR to_num (r.id4) IS NULL OR to_num (r.id5) IS NULL OR to_num (r.id6) IS NULL THEN
      o_reason := 'Missing location or household key';
      RETURN;
    END IF;

    IF to_num (r.snp) IS NULL THEN
      o_reason := 'Missing parcel number';
      RETURN;
    END IF;

    o_area := to_num (r.s2q3);
    IF r.s2q3 IS NULL THEN
      o_reason := 'Missing area';
      RETURN;
    ELSIF o_area IS NULL THEN
      o_reason := 'Area is not a number';
      RETURN;
    ELSIF o_area <= 0 THEN
      o_reason := 'Area is zero or negative';
      RETURN;
    END IF;

    v_unit := to_num (r.s2q4);
    IF v_unit IS NULL THEN
      o_reason := 'Missing unit';
      RETURN;
    ELSIF v_unit IN (3, 4) THEN
      o_reason := 'Unsupported unit (sq steps or sq r)';
      RETURN;
    ELSIF v_unit NOT IN (1, 2) THEN
      o_reason := 'Unknown unit code';
      RETURN;
    END IF;

    v_use := to_num (r.s2q5);
    IF v_use IS NULL THEN
      o_reason := 'Missing land use';
      RETURN;
    ELSIF v_use NOT IN (1, 2, 3, 4, 5, 6) THEN
      o_reason := 'Unknown land use';
      RETURN;
    END IF;

    o_sqm := ROUND (o_area * g_unit_sqm (v_unit), 2);
    IF o_sqm > c_max_area_sqm THEN
      o_reason := 'Area above 100 hectares (outlier)';
      RETURN;
    END IF;
  END check_row;

  ---------------------------------------------------------------
  -- MAIN LOAD
  ---------------------------------------------------------------
  PROCEDURE load_s2 IS
    CURSOR c_stg IS SELECT * FROM stg_s2 ORDER BY row_no;
    TYPE t_rows IS TABLE OF stg_s2%ROWTYPE;
    v_rows     t_rows;
    v_seen     t_seen;
    v_run_id   NUMBER;
    v_existing NUMBER;
    v_total    NUMBER := 0;
    v_loaded   NUMBER := 0;
    v_rejected NUMBER := 0;
  BEGIN
    SELECT COUNT (*) INTO v_existing FROM parcel;
    IF v_existing > 0 THEN
      RAISE_APPLICATION_ERROR (-20900,
        'Data already loaded (' || v_existing || ' parcels exist). Run pkg_load.clear_loaded_data first.');
    END IF;

    load_units;

    INSERT INTO load_run (source_file) VALUES ('S2_PUF.csv') RETURNING load_run_id INTO v_run_id;

    OPEN c_stg;
    LOOP
      FETCH c_stg BULK COLLECT INTO v_rows LIMIT c_batch;
      EXIT WHEN v_rows.COUNT = 0;

      DECLARE
        -- rows that passed every check
        v_prov t_num; v_dist t_num; v_sect t_num; v_cell t_num; v_vill t_num; v_serial t_num;
        v_parcel t_num; v_use t_num; v_acq t_num; v_unit t_num; v_area t_num; v_sqm t_num;
        v_reg t_chr;
        v_dem t_num; v_demtype t_num; v_demout t_num;
        v_regd t_num; v_regdtype t_num; v_resolved t_num;
        -- rows that failed a check
        r_row t_num; r_reason t_txt; r_raw t_txt;
        n_ok  PLS_INTEGER := 0;
        n_rej PLS_INTEGER := 0;
        v_reason VARCHAR2(200);
        v_a NUMBER; v_s NUMBER; v_x NUMBER;
        v_key VARCHAR2(200);
      BEGIN
        FOR i IN 1 .. v_rows.COUNT LOOP
          check_row (v_rows (i), v_reason, v_a, v_s);

          IF v_reason IS NULL THEN
            v_key := TO_CHAR (to_num (v_rows (i).id0)) || '|' || TO_CHAR (to_num (v_rows (i).id2)) || '|'
                  || TO_CHAR (to_num (v_rows (i).id3)) || '|' || TO_CHAR (to_num (v_rows (i).id4)) || '|'
                  || TO_CHAR (to_num (v_rows (i).id5)) || '|' || TO_CHAR (to_num (v_rows (i).id6)) || '|'
                  || TO_CHAR (to_num (v_rows (i).snp));
            IF v_seen.EXISTS (v_key) THEN
              v_reason := 'Duplicate parcel (same household and parcel number)';
            ELSE
              v_seen (v_key) := 1;
            END IF;
          END IF;

          IF v_reason IS NULL THEN
            n_ok := n_ok + 1;
            v_prov (n_ok)   := to_num (v_rows (i).id0);
            v_dist (n_ok)   := to_num (v_rows (i).id2);
            v_sect (n_ok)   := to_num (v_rows (i).id3);
            v_cell (n_ok)   := to_num (v_rows (i).id4);
            v_vill (n_ok)   := to_num (v_rows (i).id5);
            v_serial (n_ok) := to_num (v_rows (i).id6);
            v_parcel (n_ok) := to_num (v_rows (i).snp);
            v_use (n_ok)    := to_num (v_rows (i).s2q5);
            v_unit (n_ok)   := g_unit_id (to_num (v_rows (i).s2q4));
            v_area (n_ok)   := v_a;
            v_sqm (n_ok)    := v_s;

            v_x := to_num (v_rows (i).s2q9);
            IF v_x BETWEEN 1 AND 9 THEN v_acq (n_ok) := v_x; ELSE v_acq (n_ok) := NULL; END IF;

            IF to_num (v_rows (i).s2q15) = 1 THEN v_reg (n_ok) := 'Y'; ELSE v_reg (n_ok) := 'N'; END IF;

            v_dem (n_ok) := NVL (to_num (v_rows (i).s2q31), 0);
            v_x := to_num (v_rows (i).s2q32);
            IF v_x BETWEEN 1 AND 8 THEN v_demtype (n_ok) := v_x; ELSE v_demtype (n_ok) := NULL; END IF;
            v_demout (n_ok) := to_num (v_rows (i).s2q34);

            v_regd (n_ok) := NVL (to_num (v_rows (i).s2q36), 0);
            v_x := to_num (v_rows (i).s2q37);
            IF v_x BETWEEN 1 AND 8 THEN v_regdtype (n_ok) := v_x; ELSE v_regdtype (n_ok) := NULL; END IF;
            v_resolved (n_ok) := to_num (v_rows (i).s2q39);
          ELSE
            n_rej := n_rej + 1;
            r_row (n_rej)    := v_rows (i).row_no;
            r_reason (n_rej) := v_reason;
            r_raw (n_rej)    := SUBSTR ('id0=' || v_rows (i).id0 || ' id2=' || v_rows (i).id2 || ' id3=' || v_rows (i).id3
                                || ' id4=' || v_rows (i).id4 || ' id5=' || v_rows (i).id5 || ' id6=' || v_rows (i).id6
                                || ' parcel=' || v_rows (i).snp || ' area=' || v_rows (i).s2q3
                                || ' unit=' || v_rows (i).s2q4 || ' use=' || v_rows (i).s2q5, 1, 1000);
          END IF;
        END LOOP;

        -- 1. rejected rows, with the reason
        IF n_rej > 0 THEN
          FORALL i IN 1 .. n_rej
            INSERT INTO load_reject (load_run_id, source_row, reason, raw_data)
            VALUES (v_run_id, r_row (i), r_reason (i), r_raw (i));
        END IF;

        IF n_ok > 0 THEN
          -- 2. locations (add only the ones not yet there)
          FORALL i IN 1 .. n_ok
            MERGE INTO location l
            USING (SELECT v_prov (i) pc, v_dist (i) dc, v_sect (i) sc, v_cell (i) cc, v_vill (i) vc FROM dual) s
            ON (l.province_code = s.pc AND l.district_code = s.dc AND l.sector_code = s.sc
                AND l.cell_code = s.cc AND l.village_code = s.vc)
            WHEN NOT MATCHED THEN
              INSERT (province_code, district_code, sector_code, cell_code, village_code)
              VALUES (s.pc, s.dc, s.sc, s.cc, s.vc);

          -- 3. households
          FORALL i IN 1 .. n_ok
            MERGE INTO household h
            USING (SELECT l.location_id lid, v_serial (i) ser
                   FROM location l
                   WHERE l.province_code = v_prov (i) AND l.district_code = v_dist (i)
                     AND l.sector_code = v_sect (i) AND l.cell_code = v_cell (i)
                     AND l.village_code = v_vill (i)) s
            ON (h.location_id = s.lid AND h.household_serial = s.ser)
            WHEN NOT MATCHED THEN
              INSERT (location_id, household_serial) VALUES (s.lid, s.ser);

          -- 4. parcels
          FORALL i IN 1 .. n_ok
            INSERT INTO parcel (household_id, parcel_no, land_use_id, acquisition_type_id,
                                unit_id, area_value, area_sqm, is_registered)
            SELECT h.household_id, v_parcel (i), v_use (i), v_acq (i),
                   v_unit (i), v_area (i), v_sqm (i), v_reg (i)
            FROM household h JOIN location l ON l.location_id = h.location_id
            WHERE l.province_code = v_prov (i) AND l.district_code = v_dist (i)
              AND l.sector_code = v_sect (i) AND l.cell_code = v_cell (i)
              AND l.village_code = v_vill (i) AND h.household_serial = v_serial (i);

          -- 5a. demarcation disputes from the survey
          FORALL i IN 1 .. n_ok
            INSERT INTO dispute (parcel_id, dispute_type_id, opened_by, source, status, notes)
            SELECT p.parcel_id, v_demtype (i), NULL, 'SURVEY',
                   CASE WHEN v_demout (i) IS NOT NULL THEN 'CLOSED' ELSE 'OPEN' END,
                   'Dispute during demarcation (survey s2q31)'
            FROM parcel p
                 JOIN household h ON h.household_id = p.household_id
                 JOIN location l ON l.location_id = h.location_id
            WHERE l.province_code = v_prov (i) AND l.district_code = v_dist (i)
              AND l.sector_code = v_sect (i) AND l.cell_code = v_cell (i)
              AND l.village_code = v_vill (i) AND h.household_serial = v_serial (i)
              AND p.parcel_no = v_parcel (i) AND v_dem (i) = 1;

          -- 5b. registration disputes from the survey
          FORALL i IN 1 .. n_ok
            INSERT INTO dispute (parcel_id, dispute_type_id, opened_by, source, status, notes)
            SELECT p.parcel_id, v_regdtype (i), NULL, 'SURVEY',
                   CASE WHEN v_resolved (i) = 1 THEN 'CLOSED' ELSE 'OPEN' END,
                   'Dispute during registration (survey s2q36)'
            FROM parcel p
                 JOIN household h ON h.household_id = p.household_id
                 JOIN location l ON l.location_id = h.location_id
            WHERE l.province_code = v_prov (i) AND l.district_code = v_dist (i)
              AND l.sector_code = v_sect (i) AND l.cell_code = v_cell (i)
              AND l.village_code = v_vill (i) AND h.household_serial = v_serial (i)
              AND p.parcel_no = v_parcel (i) AND v_regd (i) = 1;
        END IF;

        v_total    := v_total + v_rows.COUNT;
        v_loaded   := v_loaded + n_ok;
        v_rejected := v_rejected + n_rej;
      END;
    END LOOP;
    CLOSE c_stg;

    UPDATE load_run
       SET rows_read = v_total, rows_loaded = v_loaded, rows_rejected = v_rejected
     WHERE load_run_id = v_run_id;

    COMMIT;
    DBMS_OUTPUT.PUT_LINE ('Load finished. Run id ' || v_run_id || ': read ' || v_total
                          || ', loaded ' || v_loaded || ', rejected ' || v_rejected);
  EXCEPTION
    WHEN OTHERS THEN
      IF c_stg%ISOPEN THEN CLOSE c_stg; END IF;
      ROLLBACK;
      RAISE;
  END load_s2;

  ---------------------------------------------------------------
  -- LOAD REPORT
  ---------------------------------------------------------------
  PROCEDURE report (p_load_run_id IN NUMBER DEFAULT NULL) IS
    v_id  NUMBER := p_load_run_id;
    v_run load_run%ROWTYPE;
    v_n   NUMBER;
  BEGIN
    IF v_id IS NULL THEN
      SELECT MAX (load_run_id) INTO v_id FROM load_run;
    END IF;
    SELECT * INTO v_run FROM load_run WHERE load_run_id = v_id;

    DBMS_OUTPUT.PUT_LINE ('==================== LOAD REPORT ====================');
    DBMS_OUTPUT.PUT_LINE ('Run id        : ' || v_run.load_run_id);
    DBMS_OUTPUT.PUT_LINE ('Source file   : ' || v_run.source_file);
    DBMS_OUTPUT.PUT_LINE ('Started       : ' || TO_CHAR (v_run.started_at, 'YYYY-MM-DD HH24:MI:SS'));
    DBMS_OUTPUT.PUT_LINE ('Rows read     : ' || v_run.rows_read);
    DBMS_OUTPUT.PUT_LINE ('Rows loaded   : ' || v_run.rows_loaded);
    DBMS_OUTPUT.PUT_LINE ('Rows rejected : ' || v_run.rows_rejected);
    DBMS_OUTPUT.PUT_LINE ('-----------------------------------------------------');
    DBMS_OUTPUT.PUT_LINE ('Rejected rows by reason:');
    FOR r IN (SELECT reason, COUNT (*) AS n
                FROM load_reject WHERE load_run_id = v_id
               GROUP BY reason ORDER BY n DESC) LOOP
      DBMS_OUTPUT.PUT_LINE ('  ' || RPAD (r.reason, 56) || LPAD (r.n, 6));
    END LOOP;
    DBMS_OUTPUT.PUT_LINE ('-----------------------------------------------------');
    SELECT COUNT (*) INTO v_n FROM location;
    DBMS_OUTPUT.PUT_LINE ('Locations     : ' || v_n);
    SELECT COUNT (*) INTO v_n FROM household;
    DBMS_OUTPUT.PUT_LINE ('Households    : ' || v_n);
    SELECT COUNT (*) INTO v_n FROM parcel;
    DBMS_OUTPUT.PUT_LINE ('Parcels       : ' || v_n);
    SELECT COUNT (*) INTO v_n FROM dispute WHERE source = 'SURVEY';
    DBMS_OUTPUT.PUT_LINE ('Survey disputes: ' || v_n);
    DBMS_OUTPUT.PUT_LINE ('=====================================================');
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR (-20901, 'No load run found. Run pkg_load.load_s2 first.');
  END report;

  ---------------------------------------------------------------
  -- EMPTY THE TARGET TABLES (to run the load again)
  ---------------------------------------------------------------
  PROCEDURE clear_loaded_data IS
  BEGIN
    -- tables that depend on parcels and households come first
    DELETE FROM parcel_risk;
    DELETE FROM alert;
    DELETE FROM transfer;
    DELETE FROM registration;
    BEGIN
      EXECUTE IMMEDIATE 'UPDATE app_user SET household_id = NULL';  -- column exists only after 04_access_rules.sql
    EXCEPTION
      WHEN OTHERS THEN
        IF SQLCODE != -904 THEN RAISE; END IF;
    END;
    DELETE FROM dispute;
    DELETE FROM parcel;
    DELETE FROM household;
    DELETE FROM location;
    DELETE FROM load_reject;
    DELETE FROM load_run;
    COMMIT;
    DBMS_OUTPUT.PUT_LINE ('Target tables emptied. Staging tables were not touched.');
  END clear_loaded_data;

END pkg_load;
/

SHOW ERRORS PACKAGE BODY pkg_load

-- ------------------------------------------------------------
-- RUN IT (select these lines and press F5):
-- SET SERVEROUTPUT ON SIZE UNLIMITED
-- EXEC pkg_load.load_s2;
-- EXEC pkg_load.report;
-- ------------------------------------------------------------