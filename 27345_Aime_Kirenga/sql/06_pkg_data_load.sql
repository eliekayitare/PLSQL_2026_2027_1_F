CREATE OR REPLACE PACKAGE pkg_data_load AS

  PROCEDURE load_readings (p_user_id   IN NUMBER,
                           p_file_name IN VARCHAR2 DEFAULT 'air_quality.csv');

END pkg_data_load;
/

CREATE OR REPLACE PACKAGE BODY pkg_data_load AS

  -- 1. The cursor: reads staging rows and converts text to real types
  CURSOR c_stage IS
    SELECT s.location_id, s.reading_time, s.pm10, s.pm2_5, s.co, s.no2,
           s.so2, s.o3, s.dust, s.uv_index, s.us_aqi,
           g.grid_area_id,
           TO_DATE(s.reading_time DEFAULT NULL ON CONVERSION ERROR,
                   'YYYY-MM-DD"T"HH24:MI')                       AS t_time,
           TO_NUMBER(s.pm10     DEFAULT NULL ON CONVERSION ERROR) AS n_pm10,
           TO_NUMBER(s.pm2_5    DEFAULT NULL ON CONVERSION ERROR) AS n_pm2_5,
           TO_NUMBER(s.co       DEFAULT NULL ON CONVERSION ERROR) AS n_co,
           TO_NUMBER(s.no2      DEFAULT NULL ON CONVERSION ERROR) AS n_no2,
           TO_NUMBER(s.so2      DEFAULT NULL ON CONVERSION ERROR) AS n_so2,
           TO_NUMBER(s.o3       DEFAULT NULL ON CONVERSION ERROR) AS n_o3,
           TO_NUMBER(s.dust     DEFAULT NULL ON CONVERSION ERROR) AS n_dust,
           TO_NUMBER(s.uv_index DEFAULT NULL ON CONVERSION ERROR) AS n_uv,
           ROUND(TO_NUMBER(s.us_aqi DEFAULT NULL ON CONVERSION ERROR)) AS n_aqi,
           (SELECT c.category_id FROM aqi_categories c
            WHERE ROUND(TO_NUMBER(s.us_aqi DEFAULT NULL ON CONVERSION ERROR))
                  BETWEEN c.min_aqi AND c.max_aqi)                AS category_id,
           CAST(NULL AS VARCHAR2(300))                            AS reject_reason
    FROM   stg_air_readings s
    LEFT JOIN grid_areas g
           ON g.grid_code = 'LOC' || LPAD(s.location_id, 2, '0');

  -- 2. Validation: returns the reason a row is bad, or NULL if it is good
  FUNCTION check_row (r IN c_stage%ROWTYPE) RETURN VARCHAR2 IS
  BEGIN
    IF r.grid_area_id IS NULL THEN
      RETURN 'Unknown location: ' || r.location_id;
    END IF;
    IF r.t_time IS NULL THEN
      RETURN 'Invalid timestamp: ' || r.reading_time;
    END IF;
    IF r.t_time > SYSDATE THEN
      RETURN 'Reading time is in the future';
    END IF;
    IF r.n_pm10 IS NULL AND r.n_pm2_5 IS NULL AND r.n_co IS NULL
       AND r.n_no2 IS NULL AND r.n_so2 IS NULL AND r.n_o3 IS NULL
       AND r.n_dust IS NULL AND r.n_uv IS NULL THEN
      RETURN 'No measurements (all values NaN)';
    END IF;
    IF r.n_pm10  < 0 THEN RETURN 'Negative PM10 value';  END IF;
    IF r.n_pm2_5 < 0 THEN RETURN 'Negative PM2.5 value'; END IF;
    IF r.n_co    < 0 THEN RETURN 'Negative CO value';    END IF;
    IF r.n_no2   < 0 THEN RETURN 'Negative NO2 value';   END IF;
    IF r.n_so2   < 0 THEN RETURN 'Negative SO2 value';   END IF;
    IF r.n_o3    < 0 THEN RETURN 'Negative O3 value';    END IF;
    IF r.n_dust  < 0 THEN RETURN 'Negative dust value';  END IF;
    IF r.n_uv    < 0 THEN RETURN 'Negative UV index';    END IF;
    IF r.n_pm2_5 > r.n_pm10 THEN
      RETURN 'PM2.5 greater than PM10';
    END IF;
    IF r.n_aqi NOT BETWEEN 0 AND 500 THEN
      RETURN 'AQI outside 0-500';
    END IF;
    RETURN NULL;
  END check_row;

  -- 3. The load report
  PROCEDURE print_report (p_batch_id IN NUMBER) IS
    r load_batches%ROWTYPE;
  BEGIN
    SELECT * INTO r FROM load_batches WHERE batch_id = p_batch_id;
    DBMS_OUTPUT.PUT_LINE('========== LOAD REPORT (batch ' || p_batch_id || ') ==========');
    DBMS_OUTPUT.PUT_LINE('File          : ' || r.file_name);
    DBMS_OUTPUT.PUT_LINE('Status        : ' || r.status);
    DBMS_OUTPUT.PUT_LINE('Rows read     : ' || r.rows_read);
    DBMS_OUTPUT.PUT_LINE('Rows loaded   : ' || r.rows_loaded);
    DBMS_OUTPUT.PUT_LINE('Rows rejected : ' || r.rows_rejected);
    DBMS_OUTPUT.PUT_LINE('Duration (s)  : ' || ROUND((r.finished_at - r.started_at) * 86400));
    DBMS_OUTPUT.PUT_LINE('---------- Rejected rows by reason ----------');
    FOR x IN (SELECT reject_reason, COUNT(*) AS n
              FROM   rejected_readings
              WHERE  batch_id = p_batch_id
              GROUP  BY reject_reason
              ORDER  BY n DESC) LOOP
      DBMS_OUTPUT.PUT_LINE(RPAD(x.reject_reason, 40) || LPAD(x.n, 8));
    END LOOP;
  END print_report;

  -- 4. The main procedure
  PROCEDURE load_readings (p_user_id   IN NUMBER,
                           p_file_name IN VARCHAR2 DEFAULT 'air_quality.csv') IS
    TYPE t_rows IS TABLE OF c_stage%ROWTYPE;
    TYPE t_idx  IS TABLE OF PLS_INTEGER INDEX BY PLS_INTEGER;

    l_rows      t_rows;
    l_good      t_idx;
    l_bad       t_idx;
    l_batch_id  load_batches.batch_id%TYPE;
    l_existing  NUMBER;
    l_errors    NUMBER;
    l_read      NUMBER := 0;
    l_loaded    NUMBER := 0;
    l_rejected  NUMBER := 0;

    e_bulk_errors EXCEPTION;
    PRAGMA EXCEPTION_INIT(e_bulk_errors, -24381);
  BEGIN
    pkg_security.check_access(p_user_id, 'ANALYST,ADMIN');

    SELECT COUNT(*) INTO l_existing FROM air_readings;
    IF l_existing > 0 THEN
      RAISE_APPLICATION_ERROR(-20010,
        'Readings are already loaded (' || l_existing || ' rows). Delete them before loading again.');
    END IF;

    EXECUTE IMMEDIATE q'[ALTER SESSION SET NLS_NUMERIC_CHARACTERS = '.,']';

    INSERT INTO load_batches (file_name, loaded_by) VALUES (p_file_name, p_user_id)
    RETURNING batch_id INTO l_batch_id;
    COMMIT;

    OPEN c_stage;
    LOOP
      FETCH c_stage BULK COLLECT INTO l_rows LIMIT 10000;
      EXIT WHEN l_rows.COUNT = 0;

      l_good.DELETE;
      l_bad.DELETE;
      l_errors := 0;

      FOR i IN 1 .. l_rows.COUNT LOOP
        l_rows(i).reject_reason := check_row(l_rows(i));
        IF l_rows(i).reject_reason IS NULL THEN
          l_good(l_good.COUNT + 1) := i;
        ELSE
          l_bad(l_bad.COUNT + 1) := i;
        END IF;
      END LOOP;

      BEGIN
        FORALL j IN VALUES OF l_good SAVE EXCEPTIONS
          INSERT INTO air_readings
            (grid_area_id, reading_time, pm10, pm2_5, co, no2, so2,
             o3, dust, uv_index, us_aqi, category_id)
          VALUES
            (l_rows(j).grid_area_id, l_rows(j).t_time, l_rows(j).n_pm10,
             l_rows(j).n_pm2_5, l_rows(j).n_co, l_rows(j).n_no2,
             l_rows(j).n_so2, l_rows(j).n_o3, l_rows(j).n_dust,
             l_rows(j).n_uv, l_rows(j).n_aqi, l_rows(j).category_id);
      EXCEPTION
        WHEN e_bulk_errors THEN
          l_errors := SQL%BULK_EXCEPTIONS.COUNT;
          FOR k IN 1 .. l_errors LOOP
            l_rows(l_good(SQL%BULK_EXCEPTIONS(k).ERROR_INDEX)).reject_reason :=
              SUBSTR('Insert failed: ' || SQLERRM(-SQL%BULK_EXCEPTIONS(k).ERROR_CODE), 1, 300);
            l_bad(l_bad.COUNT + 1) := l_good(SQL%BULK_EXCEPTIONS(k).ERROR_INDEX);
          END LOOP;
      END;

      FORALL j IN VALUES OF l_bad
        INSERT INTO rejected_readings
          (batch_id, raw_location_id, raw_time, raw_pm10, raw_pm2_5, raw_co,
           raw_no2, raw_so2, raw_o3, raw_dust, raw_uv_index, raw_us_aqi, reject_reason)
        VALUES
          (l_batch_id, l_rows(j).location_id, l_rows(j).reading_time,
           l_rows(j).pm10, l_rows(j).pm2_5, l_rows(j).co, l_rows(j).no2,
           l_rows(j).so2, l_rows(j).o3, l_rows(j).dust, l_rows(j).uv_index,
           l_rows(j).us_aqi, l_rows(j).reject_reason);

      l_read     := l_read + l_rows.COUNT;
      l_loaded   := l_loaded + l_good.COUNT - l_errors;
      l_rejected := l_rejected + l_bad.COUNT;
      COMMIT;
    END LOOP;
    CLOSE c_stage;

    UPDATE load_batches
    SET    finished_at = SYSDATE, rows_read = l_read, rows_loaded = l_loaded,
           rows_rejected = l_rejected, status = 'DONE'
    WHERE  batch_id = l_batch_id;
    COMMIT;

    print_report(l_batch_id);

  EXCEPTION
    WHEN OTHERS THEN
      IF c_stage%ISOPEN THEN
        CLOSE c_stage;
      END IF;
      ROLLBACK;
      IF l_batch_id IS NOT NULL THEN
        UPDATE load_batches
        SET    finished_at = SYSDATE, rows_read = l_read, rows_loaded = l_loaded,
               rows_rejected = l_rejected, status = 'FAILED'
        WHERE  batch_id = l_batch_id;
        COMMIT;
      END IF;
      RAISE;
  END load_readings;

END pkg_data_load;
/





EXEC pkg_security.check_access(2, 'ANALYST,ADMIN');
EXEC pkg_security.check_access(99, 'ANALYST,ADMIN');
EXEC pkg_security.check_access(7, 'CITIZEN');
EXEC pkg_security.check_access(5, 'ANALYST,ADMIN');
EXEC pkg_data_load.load_readings(5);
EXEC pkg_data_load.load_readings(2);