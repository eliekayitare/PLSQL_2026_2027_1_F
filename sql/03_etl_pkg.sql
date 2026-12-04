SET DEFINE OFF;
SET SERVEROUTPUT ON;

BEGIN
  EXECUTE IMMEDIATE 'CREATE SEQUENCE seq_flights START WITH 1 INCREMENT BY 1 NOCACHE';
EXCEPTION WHEN OTHERS THEN NULL;
END;
/

BEGIN
  EXECUTE IMMEDIATE 'CREATE SEQUENCE seq_rejected_flights START WITH 1 INCREMENT BY 1 NOCACHE';
EXCEPTION WHEN OTHERS THEN NULL;
END;
/

CREATE OR REPLACE PACKAGE etl_pkg AS
  PROCEDURE run_etl_load(p_admin_user_id IN NUMBER DEFAULT 1);
END etl_pkg;
/

CREATE OR REPLACE PACKAGE BODY etl_pkg AS

  FUNCTION is_valid_airport(p_code IN VARCHAR2) RETURN BOOLEAN IS
    v_cnt NUMBER;
  BEGIN
    SELECT COUNT(*) INTO v_cnt FROM AIRPORTS WHERE airport_code = UPPER(TRIM(p_code));
    RETURN v_cnt > 0;
  END is_valid_airport;

  FUNCTION is_valid_cancel_code(p_code IN VARCHAR2) RETURN BOOLEAN IS
    v_cnt NUMBER;
  BEGIN
    SELECT COUNT(*) INTO v_cnt FROM CANCEL_REASONS WHERE reason_code = UPPER(TRIM(p_code));
    RETURN v_cnt > 0;
  END is_valid_cancel_code;

  FUNCTION is_valid_cause_code(p_code IN VARCHAR2) RETURN BOOLEAN IS
    v_cnt NUMBER;
  BEGIN
    SELECT COUNT(*) INTO v_cnt FROM DELAY_CAUSES WHERE cause_code = UPPER(TRIM(p_code));
    RETURN v_cnt > 0;
  END is_valid_cause_code;

  PROCEDURE run_etl_load(p_admin_user_id IN NUMBER DEFAULT 1) IS
    v_role_name ROLES.role_name%TYPE;
    v_is_active APP_USERS.is_active%TYPE;

    CURSOR c_stg IS
      SELECT stg_id, raw_flight_date, raw_airline_code, raw_flight_number,
             raw_aircraft_reg, raw_aircraft_type, raw_origin, raw_dest,
             raw_sched_dep, raw_actual_dep, raw_dep_delay,
             raw_sched_arr, raw_actual_arr, raw_arr_delay,
             raw_status, raw_cancel_code, raw_delay_cause, raw_remark_text
      FROM STG_FLIGHTS
      WHERE NVL(load_status, 'PENDING') = 'PENDING'
      ORDER BY stg_id;

    TYPE t_stg_tab    IS TABLE OF c_stg%ROWTYPE;
    TYPE t_flight_tab IS TABLE OF FLIGHTS%ROWTYPE INDEX BY PLS_INTEGER;
    TYPE t_delay_tab  IS TABLE OF FLIGHT_DELAYS%ROWTYPE INDEX BY PLS_INTEGER;
    TYPE t_reject_tab IS TABLE OF REJECTED_FLIGHTS%ROWTYPE INDEX BY PLS_INTEGER;
    TYPE t_id_tab     IS TABLE OF NUMBER INDEX BY PLS_INTEGER;

    v_batch         t_stg_tab;
    v_valid_flights t_flight_tab;
    v_valid_delays  t_delay_tab;
    v_rejected_rows t_reject_tab;
    v_loaded_ids    t_id_tab;
    v_rejected_ids  t_id_tab;

    v_f_idx PLS_INTEGER := 0;
    v_d_idx PLS_INTEGER := 0;
    v_r_idx PLS_INTEGER := 0;

    v_flight_id     NUMBER;
    v_flight_date   DATE;
    v_dep_delay     NUMBER;
    v_arr_delay     NUMBER;
    v_status        VARCHAR2(15);
    v_origin        VARCHAR2(5);
    v_dest          VARCHAR2(5);
    v_cancel_code   VARCHAR2(10);
    v_cause_code    VARCHAR2(20);
    v_dup_cnt       NUMBER;
    v_reject_reason VARCHAR2(400);

    v_total_read     NUMBER := 0;
    v_total_loaded   NUMBER := 0;
    v_total_rejected NUMBER := 0;
  BEGIN
    SELECT r.role_name, u.is_active
    INTO v_role_name, v_is_active
    FROM APP_USERS u
    JOIN ROLES r ON u.role_id = r.role_id
    WHERE u.user_id = p_admin_user_id;

    IF v_is_active <> 'Y' OR v_role_name <> 'ADMIN' THEN
      RAISE_APPLICATION_ERROR(-20001, 'Access Denied: Only active ADMIN users can run ETL ingestion.');
    END IF;

    OPEN c_stg;
    LOOP
      FETCH c_stg BULK COLLECT INTO v_batch LIMIT 1000;
      EXIT WHEN v_batch.COUNT = 0;

      v_valid_flights.DELETE;
      v_valid_delays.DELETE;
      v_rejected_rows.DELETE;
      v_loaded_ids.DELETE;
      v_rejected_ids.DELETE;
      v_f_idx := 0;
      v_d_idx := 0;
      v_r_idx := 0;

      FOR i IN 1 .. v_batch.COUNT LOOP
        v_total_read := v_total_read + 1;
        v_reject_reason := NULL;

        v_origin      := UPPER(TRIM(v_batch(i).raw_origin));
        v_dest        := UPPER(TRIM(v_batch(i).raw_dest));
        v_status      := UPPER(TRIM(v_batch(i).raw_status));
        v_cancel_code := UPPER(TRIM(v_batch(i).raw_cancel_code));
        v_cause_code  := UPPER(TRIM(v_batch(i).raw_delay_cause));

        BEGIN
          v_flight_date := TO_DATE(TRIM(v_batch(i).raw_flight_date), 'YYYY-MM-DD');
        EXCEPTION WHEN OTHERS THEN
          v_reject_reason := 'Invalid flight_date: ' || v_batch(i).raw_flight_date;
        END;

        IF v_reject_reason IS NULL THEN
          BEGIN
            v_dep_delay := CASE WHEN TRIM(v_batch(i).raw_dep_delay) IS NULL THEN NULL ELSE TO_NUMBER(TRIM(v_batch(i).raw_dep_delay)) END;
            v_arr_delay := CASE WHEN TRIM(v_batch(i).raw_arr_delay) IS NULL THEN NULL ELSE TO_NUMBER(TRIM(v_batch(i).raw_arr_delay)) END;
          EXCEPTION WHEN OTHERS THEN
            v_reject_reason := 'Non-numeric delay minutes';
          END;
        END IF;

        -- Rule 1: Valid Distinct Airports
        IF v_reject_reason IS NULL THEN
          IF NOT is_valid_airport(v_origin) OR NOT is_valid_airport(v_dest) THEN
            v_reject_reason := 'Rule 1 Violation: Unknown airport (' || v_origin || '->' || v_dest || ')';
          ELSIF v_origin = v_dest THEN
            v_reject_reason := 'Rule 1 Violation: Origin and destination cannot match (' || v_origin || ')';
          END IF;
        END IF;

        -- Rule 2: Unique Daily Flight Schedule
        IF v_reject_reason IS NULL THEN
          SELECT COUNT(*) INTO v_dup_cnt
          FROM FLIGHTS
          WHERE flight_date = v_flight_date
            AND flight_number = UPPER(TRIM(v_batch(i).raw_flight_number))
            AND origin_airport = v_origin;

          IF v_dup_cnt > 0 THEN
            v_reject_reason := 'Rule 2 Violation: Duplicate daily flight (' || v_batch(i).raw_flight_number || ')';
          END IF;
        END IF;

        -- Rule 3: Cancellation Data Integrity
        IF v_reject_reason IS NULL AND v_status = 'CANCELLED' THEN
          IF v_cancel_code IS NULL OR NOT is_valid_cancel_code(v_cancel_code) THEN
            v_reject_reason := 'Rule 3 Violation: Cancelled flight missing valid cancel_reason_code';
          ELSIF TRIM(v_batch(i).raw_actual_dep) IS NOT NULL THEN
            v_reject_reason := 'Rule 3 Violation: Cancelled flight cannot have actual_dep_time';
          END IF;
        END IF;

        -- Rule 4: Realistic Delay Bounds (-60 to 1440)
        IF v_reject_reason IS NULL AND v_status <> 'CANCELLED' THEN
          IF (v_dep_delay IS NOT NULL AND (v_dep_delay < -60 OR v_dep_delay > 1440))
             OR (v_arr_delay IS NOT NULL AND (v_arr_delay < -60 OR v_arr_delay > 1440)) THEN
            v_reject_reason := 'Rule 4 Violation: Delay out of bounds (-60..1440)';
          END IF;
        END IF;

        IF v_reject_reason IS NULL THEN
          v_f_idx := v_f_idx + 1;
          v_flight_id := seq_flights.NEXTVAL;

          IF v_status <> 'CANCELLED' THEN
            v_status := CASE WHEN NVL(v_dep_delay, 0) > 15 THEN 'DELAYED' ELSE 'ON_TIME' END;
          END IF;

          v_valid_flights(v_f_idx).flight_id          := v_flight_id;
          v_valid_flights(v_f_idx).flight_date        := v_flight_date;
          v_valid_flights(v_f_idx).airline_code       := NVL(UPPER(TRIM(v_batch(i).raw_airline_code)), 'ZZ');
          v_valid_flights(v_f_idx).flight_number      := UPPER(TRIM(v_batch(i).raw_flight_number));
          v_valid_flights(v_f_idx).aircraft_reg       := UPPER(TRIM(v_batch(i).raw_aircraft_reg));
          v_valid_flights(v_f_idx).aircraft_type      := TRIM(v_batch(i).raw_aircraft_type);
          v_valid_flights(v_f_idx).origin_airport     := v_origin;
          v_valid_flights(v_f_idx).dest_airport       := v_dest;
          v_valid_flights(v_f_idx).sched_dep_time     := TRIM(v_batch(i).raw_sched_dep);
          v_valid_flights(v_f_idx).actual_dep_time    := TRIM(v_batch(i).raw_actual_dep);
          v_valid_flights(v_f_idx).dep_delay_min      := v_dep_delay;
          v_valid_flights(v_f_idx).sched_arr_time     := TRIM(v_batch(i).raw_sched_arr);
          v_valid_flights(v_f_idx).actual_arr_time    := TRIM(v_batch(i).raw_actual_arr);
          v_valid_flights(v_f_idx).arr_delay_min      := v_arr_delay;
          v_valid_flights(v_f_idx).status             := v_status;
          v_valid_flights(v_f_idx).cancel_reason_code := CASE WHEN v_status = 'CANCELLED' THEN v_cancel_code ELSE NULL END;
          v_valid_flights(v_f_idx).ops_remarks        := TRIM(v_batch(i).raw_remark_text);

          v_loaded_ids(v_f_idx) := v_batch(i).stg_id;

          IF v_status = 'DELAYED' AND NVL(v_dep_delay, 0) > 15 THEN
            v_d_idx := v_d_idx + 1;
            v_valid_delays(v_d_idx).flight_id     := v_flight_id;
            v_valid_delays(v_d_idx).cause_code    := CASE WHEN is_valid_cause_code(v_cause_code) THEN v_cause_code ELSE 'CARRIER' END;
            v_valid_delays(v_d_idx).delay_minutes := v_dep_delay;
          END IF;
        ELSE
          v_r_idx := v_r_idx + 1;
          v_rejected_rows(v_r_idx).reject_id       := seq_rejected_flights.NEXTVAL;
          v_rejected_rows(v_r_idx).stg_id          := v_batch(i).stg_id;
          v_rejected_rows(v_r_idx).raw_row_summary := SUBSTR(
            v_batch(i).raw_flight_date || '|' || v_batch(i).raw_flight_number || '|' ||
            v_batch(i).raw_origin || '->' || v_batch(i).raw_dest, 1, 400
          );
          v_rejected_rows(v_r_idx).reject_reason   := v_reject_reason;
          v_rejected_rows(v_r_idx).rejected_at     := SYSTIMESTAMP;

          v_rejected_ids(v_r_idx) := v_batch(i).stg_id;
        END IF;
      END LOOP;

      IF v_valid_flights.COUNT > 0 THEN
        FORALL j IN 1 .. v_valid_flights.COUNT
          INSERT INTO FLIGHTS VALUES v_valid_flights(j);
        FORALL j IN 1 .. v_loaded_ids.COUNT
          UPDATE STG_FLIGHTS SET load_status = 'LOADED' WHERE stg_id = v_loaded_ids(j);
        v_total_loaded := v_total_loaded + v_valid_flights.COUNT;
      END IF;

      IF v_valid_delays.COUNT > 0 THEN
        FORALL j IN 1 .. v_valid_delays.COUNT
          INSERT INTO FLIGHT_DELAYS VALUES v_valid_delays(j);
      END IF;

      IF v_rejected_rows.COUNT > 0 THEN
        FORALL j IN 1 .. v_rejected_rows.COUNT
          INSERT INTO REJECTED_FLIGHTS VALUES v_rejected_rows(j);
        FORALL j IN 1 .. v_rejected_ids.COUNT
          UPDATE STG_FLIGHTS SET load_status = 'REJECTED' WHERE stg_id = v_rejected_ids(j);
        v_total_rejected := v_total_rejected + v_rejected_rows.COUNT;
      END IF;

      COMMIT;
    END LOOP;
    CLOSE c_stg;

    DBMS_OUTPUT.PUT_LINE('============================================');
    DBMS_OUTPUT.PUT_LINE('       ETL INGESTION SUMMARY REPORT         ');
    DBMS_OUTPUT.PUT_LINE('============================================');
    DBMS_OUTPUT.PUT_LINE('Total Staging Rows Read : ' || v_total_read);
    DBMS_OUTPUT.PUT_LINE('Valid Flights Loaded    : ' || v_total_loaded);
    DBMS_OUTPUT.PUT_LINE('Invalid Rows Rejected   : ' || v_total_rejected);
    DBMS_OUTPUT.PUT_LINE('============================================');
  END run_etl_load;

END etl_pkg;
/


SET SERVEROUTPUT ON;
EXEC etl_pkg.run_etl_load(1);

SELECT status, COUNT(*) FROM FLIGHTS GROUP BY status;
SELECT COUNT(*) AS rejected_count FROM REJECTED_FLIGHTS;
SELECT COUNT(*) AS delay_details FROM FLIGHT_DELAYS;