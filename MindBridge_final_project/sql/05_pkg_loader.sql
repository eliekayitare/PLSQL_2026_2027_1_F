-- Run as MINDBRIDGE.
-- mb_loader: turns the raw lines in stg_survey_lines into cities, degrees and survey_respondents.
-- Bad rows are never dropped: each one goes to load_rejects with its line number and the reason.

CREATE OR REPLACE PACKAGE mb_loader AS
  c_source_file    CONSTANT VARCHAR2(100) := 'student_depression.arff';
  c_batch_size     CONSTANT PLS_INTEGER   := 5000;
  c_columns        CONSTANT PLS_INTEGER   := 18;
  -- A city must appear at least this many times to count as a real city. Real cities appear
  -- hundreds of times; the junk values (people's names, degrees, numbers) appear once or twice.
  c_min_city_rows  CONSTANT PLS_INTEGER   := 50;

  -- Cleaning helpers. Public so they can also be used in SQL.
  FUNCTION clean_text(p_value IN VARCHAR2)   RETURN VARCHAR2 DETERMINISTIC;
  FUNCTION to_num(p_value IN VARCHAR2)       RETURN NUMBER   DETERMINISTIC;
  FUNCTION std_sleep(p_value IN VARCHAR2)    RETURN VARCHAR2 DETERMINISTIC;
  FUNCTION std_diet(p_value IN VARCHAR2)     RETURN VARCHAR2 DETERMINISTIC;
  FUNCTION yes_no(p_value IN VARCHAR2)       RETURN VARCHAR2 DETERMINISTIC;
  FUNCTION degree_level(p_value IN VARCHAR2) RETURN VARCHAR2 DETERMINISTIC;

  PROCEDURE stage_from_file;
  PROCEDURE run_load(p_batch_id OUT NUMBER);
  PROCEDURE print_report(p_batch_id IN NUMBER DEFAULT NULL);
END mb_loader;
/

CREATE OR REPLACE PACKAGE BODY mb_loader AS

  e_bulk_errors EXCEPTION;
  PRAGMA EXCEPTION_INIT(e_bulk_errors, -24381);

  TYPE t_fields    IS TABLE OF VARCHAR2(400)  INDEX BY PLS_INTEGER;
  TYPE t_num_list  IS TABLE OF NUMBER         INDEX BY PLS_INTEGER;
  TYPE t_char_list IS TABLE OF VARCHAR2(10)   INDEX BY PLS_INTEGER;
  TYPE t_text_list IS TABLE OF VARCHAR2(1000) INDEX BY PLS_INTEGER;
  TYPE t_id_map    IS TABLE OF NUMBER         INDEX BY VARCHAR2(400);
  TYPE t_seen_map  IS TABLE OF BOOLEAN        INDEX BY VARCHAR2(40);

  CURSOR c_lines IS SELECT line_no, raw_line FROM stg_survey_lines ORDER BY line_no;
  TYPE t_lines IS TABLE OF c_lines%ROWTYPE;

  -- Rejects are collected in memory and written with FORALL at the end of each batch.
  -- (Package variables must be declared before the first procedure or function.)
  g_rej_line   t_num_list;
  g_rej_raw    t_text_list;
  g_rej_reason t_text_list;

  ---------------------------------------------------------------- helpers
  FUNCTION clean_text(p_value IN VARCHAR2) RETURN VARCHAR2 DETERMINISTIC IS
  BEGIN
    -- Windows files end lines with CR+LF; the CR sticks to the end of the line.
    RETURN TRIM(REGEXP_REPLACE(REPLACE(REPLACE(p_value, CHR(13)), CHR(9), ' '), ' {2,}', ' '));
  END clean_text;

  FUNCTION to_num(p_value IN VARCHAR2) RETURN NUMBER DETERMINISTIC IS
    l_value VARCHAR2(100) := clean_text(p_value);
    l_dec   VARCHAR2(1);
  BEGIN
    -- Numbers are written "24.0". "?" means missing in ARFF files.
    IF l_value IS NULL OR l_value = '?' OR NOT REGEXP_LIKE(l_value, '^-?[0-9]+(\.[0-9]+)?$') THEN
      RETURN NULL;
    END IF;
    -- The file uses "." for decimals, but some Windows settings expect ",".
    l_dec := SUBSTR(TO_CHAR(0.5, 'FM0D0'), 2, 1);
    RETURN TO_NUMBER(REPLACE(l_value, '.', l_dec));
  END to_num;

  FUNCTION std_sleep(p_value IN VARCHAR2) RETURN VARCHAR2 DETERMINISTIC IS
  BEGIN
    RETURN CASE UPPER(clean_text(p_value))
             WHEN 'LESS THAN 5 HOURS' THEN '<5'
             WHEN '5-6 HOURS'         THEN '5-6'
             WHEN '7-8 HOURS'         THEN '7-8'
             WHEN 'MORE THAN 8 HOURS' THEN '>8'
             WHEN 'OTHERS'            THEN 'UNKNOWN'
           END;
  END std_sleep;

  FUNCTION std_diet(p_value IN VARCHAR2) RETURN VARCHAR2 DETERMINISTIC IS
  BEGIN
    RETURN CASE UPPER(clean_text(p_value))
             WHEN 'HEALTHY'   THEN 'HEALTHY'
             WHEN 'MODERATE'  THEN 'MODERATE'
             WHEN 'UNHEALTHY' THEN 'UNHEALTHY'
             WHEN 'OTHERS'    THEN 'UNKNOWN'
           END;
  END std_diet;

  FUNCTION yes_no(p_value IN VARCHAR2) RETURN VARCHAR2 DETERMINISTIC IS
  BEGIN
    RETURN CASE UPPER(clean_text(p_value)) WHEN 'YES' THEN 'Y' WHEN 'NO' THEN 'N' END;
  END yes_no;

  FUNCTION degree_level(p_value IN VARCHAR2) RETURN VARCHAR2 DETERMINISTIC IS
    l_value VARCHAR2(100) := UPPER(clean_text(p_value));
  BEGIN
    RETURN CASE
             WHEN l_value = 'CLASS 12' THEN 'SCHOOL'
             WHEN l_value = 'PHD'      THEN 'DOCTORATE'
             WHEN l_value IN ('MBBS', 'LLB', 'BA', 'BBA', 'BCA', 'BE', 'BHM', 'BSC') OR l_value LIKE 'B.%' THEN 'BACHELOR'
             WHEN l_value IN ('MD', 'ME', 'MA', 'MBA', 'MCA', 'MSC', 'MHM', 'LLM') OR l_value LIKE 'M.%' THEN 'MASTER'
             ELSE 'OTHER'
           END;
  END degree_level;

  -- Splits one data line into its columns. Text in the file can be wrapped in single quotes
  -- ('5-6 hours'), so a comma inside quotes is not a separator.
  FUNCTION split_line(p_line IN VARCHAR2) RETURN t_fields IS
    l_fields t_fields;
    l_buf    VARCHAR2(4000);
    l_quote  VARCHAR2(1);
    l_ch     VARCHAR2(1);
    l_n      PLS_INTEGER := 0;
  BEGIN
    FOR i IN 1 .. NVL(LENGTH(p_line), 0) LOOP
      l_ch := SUBSTR(p_line, i, 1);
      IF l_quote IS NOT NULL THEN
        IF l_ch = l_quote THEN l_quote := NULL; ELSE l_buf := l_buf || l_ch; END IF;
      ELSIF l_ch IN ('''', '"') THEN
        l_quote := l_ch;
      ELSIF l_ch = ',' THEN
        l_n := l_n + 1;
        l_fields(l_n) := SUBSTR(TRIM(l_buf), 1, 400);
        l_buf := NULL;
      ELSE
        l_buf := l_buf || l_ch;
      END IF;
    END LOOP;
    l_n := l_n + 1;
    l_fields(l_n) := SUBSTR(TRIM(l_buf), 1, 400);
    RETURN l_fields;
  END split_line;

  FUNCTION is_data_line(p_line IN VARCHAR2) RETURN BOOLEAN IS
    l_line VARCHAR2(4000) := clean_text(p_line);
  BEGIN
    RETURN l_line IS NOT NULL AND SUBSTR(l_line, 1, 1) NOT IN ('%', '@');
  END is_data_line;

  -- "khaziabad" -> "Khaziabad" -> corrected to "Ghaziabad" if city_corrections says so.
  FUNCTION fix_city(p_value IN VARCHAR2) RETURN VARCHAR2 IS
    l_city VARCHAR2(400) := INITCAP(clean_text(p_value));
    l_fixed city_corrections.right_name%TYPE;
  BEGIN
    SELECT right_name INTO l_fixed FROM city_corrections WHERE wrong_name = l_city;
    RETURN l_fixed;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN RETURN l_city;
  END fix_city;

  ---------------------------------------------------------------- staging
  PROCEDURE stage_from_file IS
    e_ext_table EXCEPTION;
    PRAGMA EXCEPTION_INIT(e_ext_table, -29913);
    l_rows NUMBER;
  BEGIN
    mb_core.require_role('ADMIN');

    EXECUTE IMMEDIATE 'TRUNCATE TABLE stg_survey_lines';

    -- ROWNUM numbers the lines in the order the file is read, so every reject can point to its line.
    INSERT INTO stg_survey_lines (line_no, raw_line)
    SELECT ROWNUM, raw_line FROM stg_survey_ext;
    l_rows := SQL%ROWCOUNT;
    COMMIT;

    DBMS_OUTPUT.PUT_LINE('Staged ' || l_rows || ' raw lines into STG_SURVEY_LINES.');
    mb_core.log_audit('STG_SURVEY_LINES', 'ALL', 'STAGE', NULL, 'file=' || c_source_file || ' lines=' || l_rows);
  EXCEPTION
    WHEN e_ext_table THEN
      mb_core.raise_error(mb_core.c_err_bad_input,
        'Oracle could not read ' || c_source_file || ' from MB_DATA_DIR (C:\mindbridge_data). '
        || 'Check the folder and the file name.');
  END stage_from_file;

  ---------------------------------------------------------------- reject buffer
  PROCEDURE add_reject(p_line_no IN NUMBER, p_raw IN VARCHAR2, p_reason IN VARCHAR2) IS
    l_i PLS_INTEGER := g_rej_line.COUNT + 1;
  BEGIN
    g_rej_line(l_i)   := p_line_no;
    g_rej_raw(l_i)    := SUBSTR(p_raw, 1, 1000);
    g_rej_reason(l_i) := SUBSTR(p_reason, 1, 200);
  END add_reject;

  PROCEDURE flush_rejects(p_batch_id IN NUMBER) IS
  BEGIN
    IF g_rej_line.COUNT > 0 THEN
      FORALL i IN 1 .. g_rej_line.COUNT
        INSERT INTO load_rejects (batch_id, line_no, raw_row, reason)
        VALUES (p_batch_id, g_rej_line(i), g_rej_raw(i), g_rej_reason(i));
    END IF;
    g_rej_line.DELETE;  g_rej_raw.DELETE;  g_rej_reason.DELETE;
  END flush_rejects;

  ---------------------------------------------------------------- pass 1: cities and degrees
  -- Reads every data line once to count how often each city and degree appears.
  PROCEDURE load_lookups(p_cities OUT t_id_map, p_degrees OUT t_id_map) IS
    l_lines       t_lines;
    l_fields      t_fields;
    l_city_count  t_id_map;
    l_degree_seen t_id_map;
    l_key         VARCHAR2(400);
    l_names       t_text_list;
    l_ids         t_num_list;
  BEGIN
    OPEN c_lines;
    LOOP
      FETCH c_lines BULK COLLECT INTO l_lines LIMIT c_batch_size;
      EXIT WHEN l_lines.COUNT = 0;
      FOR i IN 1 .. l_lines.COUNT LOOP
        IF is_data_line(l_lines(i).raw_line) THEN
          l_fields := split_line(clean_text(l_lines(i).raw_line));
          IF l_fields.COUNT = c_columns THEN
            l_key := fix_city(l_fields(4));
            IF l_key IS NOT NULL THEN
              l_city_count(l_key) := CASE WHEN l_city_count.EXISTS(l_key) THEN l_city_count(l_key) + 1 ELSE 1 END;
            END IF;
            IF clean_text(l_fields(13)) IS NOT NULL THEN
              l_degree_seen(clean_text(l_fields(13))) := 1;
            END IF;
          END IF;
        END IF;
      END LOOP;
    END LOOP;
    CLOSE c_lines;

    l_key := l_city_count.FIRST;
    WHILE l_key IS NOT NULL LOOP
      IF l_city_count(l_key) >= c_min_city_rows THEN
        BEGIN
          INSERT INTO cities (city_name) VALUES (l_key);
        EXCEPTION
          WHEN DUP_VAL_ON_INDEX THEN NULL;   -- already there from an earlier load
        END;
      END IF;
      l_key := l_city_count.NEXT(l_key);
    END LOOP;

    l_key := l_degree_seen.FIRST;
    WHILE l_key IS NOT NULL LOOP
      BEGIN
        INSERT INTO degrees (degree_name, degree_level) VALUES (l_key, degree_level(l_key));
      EXCEPTION
        WHEN DUP_VAL_ON_INDEX THEN NULL;
      END;
      l_key := l_degree_seen.NEXT(l_key);
    END LOOP;

    SELECT city_name, city_id BULK COLLECT INTO l_names, l_ids FROM cities;
    FOR i IN 1 .. l_names.COUNT LOOP p_cities(l_names(i)) := l_ids(i); END LOOP;

    SELECT degree_name, degree_id BULK COLLECT INTO l_names, l_ids FROM degrees;
    FOR i IN 1 .. l_names.COUNT LOOP p_degrees(l_names(i)) := l_ids(i); END LOOP;
  EXCEPTION
    WHEN OTHERS THEN
      IF c_lines%ISOPEN THEN CLOSE c_lines; END IF;
      RAISE;
  END load_lookups;

  ---------------------------------------------------------------- pass 2: students
  PROCEDURE run_load(p_batch_id OUT NUMBER) IS
    l_lines     t_lines;
    l_f         t_fields;
    l_cities    t_id_map;
    l_degrees   t_id_map;
    l_seen      t_seen_map;

    -- rows that passed every check in the current batch
    l_ok_line   t_num_list;
    l_ok_id     t_num_list;
    l_ok_gender t_char_list;
    l_ok_age    t_num_list;
    l_ok_city   t_num_list;
    l_ok_degree t_num_list;
    l_ok_cgpa   t_num_list;
    l_ok_acad   t_num_list;
    l_ok_sat    t_num_list;
    l_ok_fin    t_num_list;
    l_ok_sleep  t_char_list;
    l_ok_diet   t_char_list;
    l_ok_hours  t_num_list;
    l_ok_suic   t_char_list;
    l_ok_fam    t_char_list;
    l_ok_dep    t_num_list;

    l_skipped   NUMBER := 0;
    l_read      NUMBER := 0;
    l_loaded    NUMBER := 0;
    l_rejected  NUMBER := 0;
    l_fixed     NUMBER := 0;
    l_existing  NUMBER;

    l_reason    VARCHAR2(200);
    l_line      VARCHAR2(4000);
    l_id        NUMBER;
    l_gender    VARCHAR2(1);
    l_age       NUMBER;
    l_city      VARCHAR2(400);
    l_cgpa      NUMBER;
    l_acad      NUMBER;
    l_sat       NUMBER;
    l_fin       NUMBER;
    l_sleep     VARCHAR2(10);
    l_diet      VARCHAR2(10);
    l_hours     NUMBER;
    l_suic      VARCHAR2(1);
    l_fam       VARCHAR2(1);
    l_dep       NUMBER;
    l_was_fixed BOOLEAN;
    l_n         PLS_INTEGER;

    -- Scales go 1-5. A 0 or "?" means "not answered": kept as NULL instead of losing the student.
    FUNCTION scale(p_raw IN VARCHAR2, p_name IN VARCHAR2) RETURN NUMBER IS
      l_v NUMBER := to_num(p_raw);
    BEGIN
      IF clean_text(p_raw) = '?' OR l_v = 0 THEN
        l_was_fixed := TRUE;
        RETURN NULL;
      ELSIF l_v IS NULL OR l_v NOT IN (1, 2, 3, 4, 5) THEN
        l_reason := NVL(l_reason, p_name || ' is not on the 1-5 scale: ' || clean_text(p_raw));
      END IF;
      RETURN l_v;
    END scale;
  BEGIN
    mb_core.require_role('ADMIN');

    SELECT COUNT(*) INTO l_existing FROM survey_respondents;
    IF l_existing > 0 THEN
      mb_core.raise_error(mb_core.c_err_rule,
        'The dataset is already loaded (' || l_existing || ' students). Run 99_reset.sql before loading again.');
    END IF;

    INSERT INTO load_batches (source_file) VALUES (c_source_file) RETURNING batch_id INTO p_batch_id;
    load_lookups(l_cities, l_degrees);

    OPEN c_lines;
    LOOP
      FETCH c_lines BULK COLLECT INTO l_lines LIMIT c_batch_size;
      EXIT WHEN l_lines.COUNT = 0;

      l_ok_line.DELETE; l_ok_id.DELETE; l_ok_gender.DELETE; l_ok_age.DELETE; l_ok_city.DELETE;
      l_ok_degree.DELETE; l_ok_cgpa.DELETE; l_ok_acad.DELETE; l_ok_sat.DELETE; l_ok_fin.DELETE;
      l_ok_sleep.DELETE; l_ok_diet.DELETE; l_ok_hours.DELETE; l_ok_suic.DELETE; l_ok_fam.DELETE;
      l_ok_dep.DELETE;

      FOR i IN 1 .. l_lines.COUNT LOOP
        -- Header, comment and empty lines are not students: skip them (counted, not rejected).
        IF NOT is_data_line(l_lines(i).raw_line) THEN
          l_skipped := l_skipped + 1;
          CONTINUE;
        END IF;

        l_read      := l_read + 1;
        l_reason    := NULL;
        l_was_fixed := FALSE;
        l_line      := clean_text(l_lines(i).raw_line);
        l_f         := split_line(l_line);

        IF l_f.COUNT <> c_columns THEN
          l_reason := 'Wrong number of columns: ' || l_f.COUNT || ' instead of ' || c_columns;
        ELSE
          l_id     := to_num(l_f(1));
          l_gender := CASE UPPER(l_f(2)) WHEN 'MALE' THEN 'M' WHEN 'FEMALE' THEN 'F' END;
          l_age    := to_num(l_f(3));
          l_city   := fix_city(l_f(4));
          IF l_city <> INITCAP(clean_text(l_f(4))) THEN
            l_was_fixed := TRUE;   -- spelling corrected
          END IF;

          -- The first problem found is the reason recorded.
          IF l_id IS NULL OR l_id <> TRUNC(l_id) OR l_id <= 0 THEN
            l_reason := 'Student ID missing or not a whole number: ' || l_f(1);
          ELSIF l_seen.EXISTS(TO_CHAR(l_id)) THEN
            l_reason := 'Duplicate student ID ' || l_id;
          ELSIF l_gender IS NULL THEN
            l_reason := 'Unknown gender: ' || l_f(2);
          ELSIF l_age IS NULL OR l_age <> TRUNC(l_age) OR l_age NOT BETWEEN 15 AND 70 THEN
            l_reason := 'Impossible age: ' || l_f(3);
          ELSIF UPPER(l_f(5)) <> 'STUDENT' THEN
            l_reason := 'Not a student (profession: ' || l_f(5) || ')';
          ELSIF l_city IS NULL OR NOT l_cities.EXISTS(l_city) THEN
            l_reason := 'Not a real city: "' || l_f(4) || '" (a person''s name, a degree or a shifted value)';
          ELSIF l_f(13) IS NULL OR NOT l_degrees.EXISTS(clean_text(l_f(13))) THEN
            l_reason := 'Missing degree';
          END IF;

          l_acad := scale(l_f(6),  'Academic pressure');
          l_sat  := scale(l_f(9),  'Study satisfaction');
          l_fin  := scale(l_f(16), 'Financial stress');

          l_cgpa := to_num(l_f(8));
          IF l_cgpa = 0 THEN
            l_cgpa := NULL;            -- 0 is not a real grade: unknown
            l_was_fixed := TRUE;
          ELSIF l_cgpa IS NULL OR l_cgpa NOT BETWEEN 0 AND 10 THEN
            l_reason := NVL(l_reason, 'CGPA outside 0-10: ' || l_f(8));
          END IF;

          l_sleep := std_sleep(l_f(11));
          l_diet  := std_diet(l_f(12));
          l_hours := to_num(l_f(15));
          l_suic  := yes_no(l_f(14));
          l_fam   := yes_no(l_f(17));
          l_dep   := to_num(l_f(18));

          IF l_sleep IS NULL THEN
            l_reason := NVL(l_reason, 'Unknown sleep duration: ' || l_f(11));
          ELSIF l_diet IS NULL THEN
            l_reason := NVL(l_reason, 'Unknown dietary habit: ' || l_f(12));
          ELSIF l_hours IS NULL OR l_hours <> TRUNC(l_hours) OR l_hours NOT BETWEEN 0 AND 16 THEN
            l_reason := NVL(l_reason, 'Study hours outside 0-16: ' || l_f(15));
          ELSIF l_suic IS NULL OR l_fam IS NULL THEN
            l_reason := NVL(l_reason, 'A Yes/No answer is missing or not Yes/No');
          ELSIF l_dep IS NULL OR l_dep NOT IN (0, 1) THEN
            l_reason := NVL(l_reason, 'Depression value is not 0 or 1: ' || l_f(18));
          END IF;

          IF l_sleep = 'UNKNOWN' OR l_diet = 'UNKNOWN' THEN
            l_was_fixed := TRUE;   -- "Others" kept as UNKNOWN
          END IF;
        END IF;

        IF l_reason IS NOT NULL THEN
          add_reject(l_lines(i).line_no, l_line, l_reason);
          l_rejected := l_rejected + 1;
        ELSE
          l_seen(TO_CHAR(l_id)) := TRUE;
          IF l_was_fixed THEN
            l_fixed := l_fixed + 1;
          END IF;

          l_n := l_ok_id.COUNT + 1;
          l_ok_line(l_n)   := l_lines(i).line_no;
          l_ok_id(l_n)     := l_id;
          l_ok_gender(l_n) := l_gender;
          l_ok_age(l_n)    := l_age;
          l_ok_city(l_n)   := l_cities(l_city);
          l_ok_degree(l_n) := l_degrees(clean_text(l_f(13)));
          l_ok_cgpa(l_n)   := l_cgpa;
          l_ok_acad(l_n)   := l_acad;
          l_ok_sat(l_n)    := l_sat;
          l_ok_fin(l_n)    := l_fin;
          l_ok_sleep(l_n)  := l_sleep;
          l_ok_diet(l_n)   := l_diet;
          l_ok_hours(l_n)  := l_hours;
          l_ok_suic(l_n)   := l_suic;
          l_ok_fam(l_n)    := l_fam;
          l_ok_dep(l_n)    := l_dep;
        END IF;
      END LOOP;

      IF l_ok_id.COUNT > 0 THEN
        BEGIN
          FORALL i IN 1 .. l_ok_id.COUNT SAVE EXCEPTIONS
            INSERT INTO survey_respondents (respondent_id, gender, age, city_id, degree_id, cgpa,
                                            academic_pressure, study_satisfaction, financial_stress,
                                            sleep_band, diet, study_hours, suicidal_thoughts,
                                            family_history, depression)
            VALUES (l_ok_id(i), l_ok_gender(i), l_ok_age(i), l_ok_city(i), l_ok_degree(i), l_ok_cgpa(i),
                    l_ok_acad(i), l_ok_sat(i), l_ok_fin(i), l_ok_sleep(i), l_ok_diet(i), l_ok_hours(i),
                    l_ok_suic(i), l_ok_fam(i), l_ok_dep(i));
          l_loaded := l_loaded + l_ok_id.COUNT;
        EXCEPTION
          WHEN e_bulk_errors THEN
            l_loaded := l_loaded + l_ok_id.COUNT - SQL%BULK_EXCEPTIONS.COUNT;
            FOR j IN 1 .. SQL%BULK_EXCEPTIONS.COUNT LOOP
              add_reject(l_ok_line(SQL%BULK_EXCEPTIONS(j).ERROR_INDEX),
                         'student id=' || l_ok_id(SQL%BULK_EXCEPTIONS(j).ERROR_INDEX),
                         'Database rejected the row: ' || SQLERRM(-SQL%BULK_EXCEPTIONS(j).ERROR_CODE));
              l_rejected := l_rejected + 1;
            END LOOP;
        END;
      END IF;

      flush_rejects(p_batch_id);
    END LOOP;
    CLOSE c_lines;

    UPDATE load_batches
       SET finished_at = SYSDATE, lines_skipped = l_skipped, rows_read = l_read, rows_loaded = l_loaded,
           rows_rejected = l_rejected, rows_fixed = l_fixed, status = 'DONE'
     WHERE batch_id = p_batch_id;

    mb_core.log_audit('LOAD_BATCHES', p_batch_id, 'LOAD',
                      NULL, 'read=' || l_read || ' loaded=' || l_loaded || ' rejected=' || l_rejected);
    COMMIT;
  EXCEPTION
    WHEN OTHERS THEN
      IF c_lines%ISOPEN THEN CLOSE c_lines; END IF;
      ROLLBACK;
      RAISE;
  END run_load;

  ---------------------------------------------------------------- report
  PROCEDURE print_report(p_batch_id IN NUMBER DEFAULT NULL) IS
    l_batch   load_batches%ROWTYPE;
    l_cities  NUMBER;
    l_degrees NUMBER;
  BEGIN
    mb_core.require_role('ADMIN');

    SELECT * INTO l_batch
      FROM load_batches
     WHERE batch_id = NVL(p_batch_id, (SELECT MAX(batch_id) FROM load_batches));
    SELECT COUNT(*) INTO l_cities  FROM cities;
    SELECT COUNT(*) INTO l_degrees FROM degrees;

    DBMS_OUTPUT.PUT_LINE('==================== DATA LOAD REPORT ====================');
    DBMS_OUTPUT.PUT_LINE('Batch            : ' || l_batch.batch_id || '  (' || l_batch.source_file || ')');
    DBMS_OUTPUT.PUT_LINE('Started/finished : ' || TO_CHAR(l_batch.started_at, 'YYYY-MM-DD HH24:MI:SS')
                         || ' / ' || NVL(TO_CHAR(l_batch.finished_at, 'HH24:MI:SS'), '-'));
    DBMS_OUTPUT.PUT_LINE('Status           : ' || l_batch.status);
    DBMS_OUTPUT.PUT_LINE('Header lines     : ' || TO_CHAR(l_batch.lines_skipped, '99,999') || '  (skipped: comments, @ATTRIBUTE, empty)');
    DBMS_OUTPUT.PUT_LINE('Students read    : ' || TO_CHAR(l_batch.rows_read, '99,999'));
    DBMS_OUTPUT.PUT_LINE('Students loaded  : ' || TO_CHAR(l_batch.rows_loaded, '99,999'));
    DBMS_OUTPUT.PUT_LINE('Students rejected: ' || TO_CHAR(l_batch.rows_rejected, '99,999'));
    DBMS_OUTPUT.PUT_LINE('Students fixed   : ' || TO_CHAR(l_batch.rows_fixed, '99,999')
                         || '  (city spelling, 0/? answers set to unknown, "Others" set to UNKNOWN)');
    DBMS_OUTPUT.PUT_LINE('Cities kept      : ' || l_cities || '   Degrees: ' || l_degrees);
    DBMS_OUTPUT.PUT_LINE('----------------------------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Rejected students by reason:');

    FOR r IN (SELECT REGEXP_REPLACE(reason, '[:(].*$') AS reason_group, COUNT(*) AS n
                FROM load_rejects
               WHERE batch_id = l_batch.batch_id
               GROUP BY REGEXP_REPLACE(reason, '[:(].*$')
               ORDER BY n DESC) LOOP
      DBMS_OUTPUT.PUT_LINE('  ' || RPAD(r.reason_group, 50, '.') || LPAD(r.n, 6));
    END LOOP;
    DBMS_OUTPUT.PUT_LINE('See every rejected row: SELECT * FROM load_rejects WHERE batch_id = ' || l_batch.batch_id || ';');
    DBMS_OUTPUT.PUT_LINE('==========================================================');
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      mb_core.raise_error(mb_core.c_err_not_found, 'No load batch found. Run the data load first.');
  END print_report;
END mb_loader;
/
