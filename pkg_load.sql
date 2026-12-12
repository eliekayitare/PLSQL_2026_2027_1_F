-- =====================================================================
-- pkg_load: moves the OULAD data from the STG_ staging tables into the
-- ARMS tables, checks every row, and keeps every rejected row with the
-- reason in LOAD_REJECTS.
--
--   EXEC pkg_load.run_load(p_user_id => 1);    -- admin loads once, prints the load report
--   EXEC pkg_load.reset_data(p_user_id => 1);  -- remove the loaded data to load again
--   Both need the RUN_LOAD permission (ADMIN role).
--
-- Big tables use BULK COLLECT ... LIMIT 1000 and FORALL ... SAVE EXCEPTIONS.
-- =====================================================================

CREATE OR REPLACE PACKAGE pkg_load AS
    -- Dataset course codes AAA..GGG become course IDs 101..107
    c_course_offset CONSTANT PLS_INTEGER := 100;
    c_batch_size    CONSTANT PLS_INTEGER := 1000;

    PROCEDURE run_load   (p_user_id IN NUMBER);
    PROCEDURE reset_data (p_user_id IN NUMBER);

    -- Helpers, public so they can be used inside SQL statements
    FUNCTION course_id_of   (p_code_module       VARCHAR2) RETURN NUMBER DETERMINISTIC;
    FUNCTION term_start_of  (p_code_presentation VARCHAR2) RETURN DATE   DETERMINISTIC;
    FUNCTION instructor_of  (p_code_module       VARCHAR2,
                             p_code_presentation VARCHAR2) RETURN NUMBER DETERMINISTIC;
END pkg_load;
/

CREATE OR REPLACE PACKAGE BODY pkg_load AS

    TYPE t_count IS TABLE OF NUMBER INDEX BY VARCHAR2(30);

    g_run_id    NUMBER;
    g_read      t_count;     -- source rows read, per target table
    g_loaded    t_count;     -- rows inserted, per target table
    g_rejected  t_count;     -- rows rejected, per target table

    -- -----------------------------------------------------------------
    -- Helpers
    -- -----------------------------------------------------------------
    FUNCTION course_id_of (p_code_module VARCHAR2) RETURN NUMBER DETERMINISTIC IS
    BEGIN
        IF p_code_module IS NULL OR NOT REGEXP_LIKE(p_code_module, '^[A-G]{3}$') THEN
            RETURN NULL;
        END IF;
        RETURN c_course_offset + ASCII(SUBSTR(p_code_module, 1, 1)) - ASCII('A') + 1;
    END course_id_of;

    -- 2013B = February 2013 start, 2013J = October 2013 start
    FUNCTION term_start_of (p_code_presentation VARCHAR2) RETURN DATE DETERMINISTIC IS
    BEGIN
        IF p_code_presentation IS NULL OR NOT REGEXP_LIKE(p_code_presentation, '^[0-9]{4}[BJ]$') THEN
            RETURN NULL;
        END IF;
        RETURN TO_DATE(SUBSTR(p_code_presentation, 1, 4)
                       || CASE SUBSTR(p_code_presentation, 5, 1) WHEN 'B' THEN '-02-01' ELSE '-10-01' END,
                       'YYYY-MM-DD');
    END term_start_of;

    -- Module n is taught by instructor 100+n. From 2014 on, modules
    -- BBB, DDD and FFF are taught by a new instructor (108, 109, 110).
    FUNCTION instructor_of (p_code_module VARCHAR2, p_code_presentation VARCHAR2) RETURN NUMBER DETERMINISTIC IS
        v_course NUMBER := course_id_of(p_code_module);
        v_n      NUMBER;
    BEGIN
        IF v_course IS NULL OR term_start_of(p_code_presentation) IS NULL THEN
            RETURN NULL;
        END IF;
        v_n := v_course - c_course_offset;
        IF SUBSTR(p_code_presentation, 1, 4) >= '2014' AND MOD(v_n, 2) = 0 THEN
            RETURN 107 + v_n / 2;
        END IF;
        RETURN 100 + v_n;
    END instructor_of;

    FUNCTION to_num (p_text VARCHAR2) RETURN NUMBER IS
    BEGIN
        RETURN TO_NUMBER(TRIM(p_text));
    EXCEPTION
        WHEN VALUE_ERROR THEN RETURN NULL;
    END to_num;

    PROCEDURE count_init (p_table VARCHAR2) IS
    BEGIN
        g_read(p_table) := 0; g_loaded(p_table) := 0; g_rejected(p_table) := 0;
    END count_init;

    PROCEDURE add_reject (p_table VARCHAR2, p_file VARCHAR2, p_key VARCHAR2,
                          p_reason VARCHAR2, p_raw VARCHAR2) IS
    BEGIN
        INSERT INTO Load_Rejects (run_id, source_file, source_key, reason, raw_value)
        VALUES (g_run_id, p_file, SUBSTR(p_key, 1, 200), p_reason, SUBSTR(p_raw, 1, 400));
        g_rejected(p_table) := g_rejected(p_table) + 1;
    END add_reject;

    FUNCTION bulk_reason (p_error_code NUMBER, p_fk_reason VARCHAR2) RETURN VARCHAR2 IS
    BEGIN
        RETURN CASE p_error_code
                   WHEN 1    THEN 'DUPLICATE_ROW'   -- ORA-00001 unique key
                   WHEN 2291 THEN p_fk_reason       -- ORA-02291 parent key not found
                   WHEN 2290 THEN 'RULE_VIOLATION'  -- ORA-02290 check constraint
                   ELSE 'DB_ERROR_' || p_error_code
               END;
    END bulk_reason;

    -- -----------------------------------------------------------------
    -- Step 1: terms, courses, teaching history (small, set-based MERGE)
    -- -----------------------------------------------------------------
    PROCEDURE load_reference IS
    BEGIN
        count_init('TERMS');
        MERGE INTO Terms t
        USING (SELECT code_presentation AS term_name,
                      term_start_of(code_presentation) AS start_date,
                      term_start_of(code_presentation)
                        + MAX(TO_NUMBER(module_presentation_length DEFAULT NULL ON CONVERSION ERROR)) - 1 AS end_date
               FROM   stg_courses
               WHERE  term_start_of(code_presentation) IS NOT NULL
               GROUP  BY code_presentation) s
        ON (t.term_name = s.term_name)
        WHEN NOT MATCHED THEN
            INSERT (term_name, start_date, end_date) VALUES (s.term_name, s.start_date, s.end_date);
        g_loaded('TERMS') := SQL%ROWCOUNT;

        count_init('COURSES');
        MERGE INTO Courses c
        USING (SELECT DISTINCT course_id_of(code_module) AS course_id, code_module
               FROM   stg_courses
               WHERE  course_id_of(code_module) IS NOT NULL) s
        ON (c.course_id = s.course_id)
        WHEN NOT MATCHED THEN
            INSERT (course_id, title, credit_hours, prerequisites)
            VALUES (s.course_id, 'OU Module ' || s.code_module, 4, NULL);
        g_loaded('COURSES') := SQL%ROWCOUNT;

        -- Who taught each course offering
        count_init('TEACHING_ASSIGNMENTS');
        MERGE INTO Teaching_Assignments ta
        USING (SELECT DISTINCT instructor_of(code_module, code_presentation) AS instructor_id,
                      course_id_of(code_module) AS course_id,
                      code_presentation         AS term_name
               FROM   stg_courses
               WHERE  instructor_of(code_module, code_presentation) IS NOT NULL) s
        ON (ta.course_id = s.course_id AND ta.term_name = s.term_name)
        WHEN NOT MATCHED THEN
            INSERT (instructor_id, course_id, term_name)
            VALUES (s.instructor_id, s.course_id, s.term_name);
        g_loaded('TEACHING_ASSIGNMENTS') := SQL%ROWCOUNT;

        -- Who teaches each course now (its latest offering)
        MERGE INTO Courses_Instructors ci
        USING (SELECT course_id_of(code_module) AS course_id,
                      instructor_of(code_module, MAX(code_presentation)) AS instructor_id
               FROM   stg_courses
               WHERE  course_id_of(code_module) IS NOT NULL
               AND    term_start_of(code_presentation) IS NOT NULL
               GROUP  BY code_module) s
        ON (ci.course_id = s.course_id AND ci.instructor_id = s.instructor_id)
        WHEN NOT MATCHED THEN
            INSERT (course_instructor_id, course_id, instructor_id)
            VALUES (s.course_id, s.course_id, s.instructor_id);
    END load_reference;

    -- -----------------------------------------------------------------
    -- Step 2: assessments (206 rows, checked one by one with a cursor)
    -- -----------------------------------------------------------------
    PROCEDURE load_assessments IS
        CURSOR c_src IS
            SELECT code_module, code_presentation, id_assessment, assessment_type, assess_date, weight
            FROM   stg_assessments;
        v_key    VARCHAR2(200);
        v_id     NUMBER;
        v_weight NUMBER;
        v_due    NUMBER;
        v_terms  NUMBER;
    BEGIN
        count_init('ASSESSMENTS');
        FOR r IN c_src LOOP
            g_read('ASSESSMENTS') := g_read('ASSESSMENTS') + 1;
            v_key    := r.code_module || '/' || r.code_presentation || '/' || r.id_assessment;
            v_id     := to_num(r.id_assessment);
            v_weight := to_num(r.weight);
            v_due    := to_num(r.assess_date);   -- private functions cannot be called inside SQL

            SELECT COUNT(*) INTO v_terms FROM Terms WHERE term_name = r.code_presentation;

            IF v_id IS NULL THEN
                add_reject('ASSESSMENTS', 'assessments.csv', v_key, 'BAD_ID', r.id_assessment);
            ELSIF course_id_of(r.code_module) IS NULL OR v_terms = 0 THEN
                add_reject('ASSESSMENTS', 'assessments.csv', v_key, 'UNKNOWN_COURSE', r.code_module || ' ' || r.code_presentation);
            ELSIF r.assessment_type NOT IN ('TMA', 'CMA', 'Exam') OR r.assessment_type IS NULL THEN
                add_reject('ASSESSMENTS', 'assessments.csv', v_key, 'BAD_TYPE', r.assessment_type);
            ELSIF v_weight IS NULL OR v_weight NOT BETWEEN 0 AND 100 THEN
                add_reject('ASSESSMENTS', 'assessments.csv', v_key, 'BAD_WEIGHT', r.weight);
            ELSE
                BEGIN
                    INSERT INTO Assessments (assessment_id, course_id, term_name, assessment_type, due_day, weight)
                    VALUES (v_id, course_id_of(r.code_module), r.code_presentation,
                            r.assessment_type, v_due, v_weight);
                    g_loaded('ASSESSMENTS') := g_loaded('ASSESSMENTS') + 1;
                EXCEPTION
                    WHEN DUP_VAL_ON_INDEX THEN
                        add_reject('ASSESSMENTS', 'assessments.csv', v_key, 'DUPLICATE_ROW', r.id_assessment);
                END;
            END IF;
        END LOOP;
    END load_assessments;

    -- -----------------------------------------------------------------
    -- Step 3: students and their profile (one row per student, set-based)
    -- -----------------------------------------------------------------
    PROCEDURE load_students IS
    BEGIN
        count_init('STUDENTS');
        INSERT INTO Students (student_id, name, contact_info, enrollment_status, enrollment_date)
        SELECT s.student_id,
               'Student ' || s.student_id,
               'student' || s.student_id || '@example.org',
               'Inactive',            -- the dataset ends in 2015: nobody is studying now
               NULL                   -- set after the enrollments are loaded
        FROM  (SELECT DISTINCT TO_NUMBER(id_student DEFAULT NULL ON CONVERSION ERROR) AS student_id
               FROM   stg_student_info) s
        WHERE  s.student_id IS NOT NULL
        AND    NOT EXISTS (SELECT 1 FROM Students x WHERE x.student_id = s.student_id);
        g_loaded('STUDENTS') := SQL%ROWCOUNT;

        -- Profile from the student's latest row in the dataset
        count_init('STUDENT_PROFILES');
        INSERT INTO Student_Profiles (student_id, gender, region, highest_education, imd_band, age_band, disability)
        SELECT student_id, gender, region, highest_education, NULLIF(imd_band, '?'), age_band, disability
        FROM  (SELECT TO_NUMBER(id_student DEFAULT NULL ON CONVERSION ERROR) AS student_id,
                      gender, region, highest_education, imd_band, age_band, disability,
                      ROW_NUMBER() OVER (PARTITION BY id_student
                                         ORDER BY code_presentation DESC, code_module) AS rn
               FROM   stg_student_info) s
        WHERE  rn = 1
        AND    student_id IS NOT NULL
        AND    gender IN ('M', 'F')
        AND    disability IN ('Y', 'N')
        AND    EXISTS     (SELECT 1 FROM Students x         WHERE x.student_id = s.student_id)
        AND    NOT EXISTS (SELECT 1 FROM Student_Profiles p WHERE p.student_id = s.student_id);
        g_loaded('STUDENT_PROFILES') := SQL%ROWCOUNT;
    END load_students;

    -- -----------------------------------------------------------------
    -- Step 4: enrollments (32,593 rows) - BULK COLLECT + FORALL
    -- -----------------------------------------------------------------
    PROCEDURE load_enrollments IS
        CURSOR c_src IS
            SELECT si.code_module, si.code_presentation, si.id_student, si.final_result,
                   si.num_of_prev_attempts, si.studied_credits,
                   r.date_registration, r.date_unregistration
            FROM   stg_student_info si
            LEFT JOIN stg_registration r
                   ON  r.code_module       = si.code_module
                   AND r.code_presentation = si.code_presentation
                   AND r.id_student        = si.id_student;

        TYPE t_src  IS TABLE OF c_src%ROWTYPE;
        TYPE t_rows IS TABLE OF Enrollments%ROWTYPE INDEX BY PLS_INTEGER;
        TYPE t_keys IS TABLE OF VARCHAR2(200)       INDEX BY PLS_INTEGER;
        TYPE t_errs IS TABLE OF NUMBER              INDEX BY PLS_INTEGER;

        v_src      t_src;
        v_rows     t_rows;
        v_keys     t_keys;
        v_err_idx  t_errs;
        v_err_code t_errs;
        v_next_id  NUMBER;
        v_n        PLS_INTEGER;
        v_key      VARCHAR2(200);
        v_sid      NUMBER;
        v_start    DATE;

        e_bulk_errors EXCEPTION;
        PRAGMA EXCEPTION_INIT(e_bulk_errors, -24381);
    BEGIN
        count_init('ENROLLMENTS');
        SELECT NVL(MAX(enrollment_id), 0) INTO v_next_id FROM Enrollments;

        OPEN c_src;
        LOOP
            FETCH c_src BULK COLLECT INTO v_src LIMIT c_batch_size;
            EXIT WHEN v_src.COUNT = 0;

            v_rows.DELETE; v_keys.DELETE; v_n := 0;

            -- Check each row; only good rows go to the FORALL
            FOR i IN 1 .. v_src.COUNT LOOP
                g_read('ENROLLMENTS') := g_read('ENROLLMENTS') + 1;
                v_key   := v_src(i).code_module || '/' || v_src(i).code_presentation || '/' || v_src(i).id_student;
                v_sid   := to_num(v_src(i).id_student);
                v_start := term_start_of(v_src(i).code_presentation);

                IF v_sid IS NULL THEN
                    add_reject('ENROLLMENTS', 'studentInfo.csv', v_key, 'BAD_STUDENT_ID', v_src(i).id_student);
                ELSIF course_id_of(v_src(i).code_module) IS NULL THEN
                    add_reject('ENROLLMENTS', 'studentInfo.csv', v_key, 'UNKNOWN_COURSE', v_src(i).code_module);
                ELSIF v_start IS NULL THEN
                    add_reject('ENROLLMENTS', 'studentInfo.csv', v_key, 'UNKNOWN_TERM', v_src(i).code_presentation);
                ELSIF v_src(i).final_result IS NULL
                   OR v_src(i).final_result NOT IN ('Distinction', 'Pass', 'Fail', 'Withdrawn') THEN
                    add_reject('ENROLLMENTS', 'studentInfo.csv', v_key, 'INVALID_RESULT', v_src(i).final_result);
                ELSE
                    v_n       := v_n + 1;
                    v_next_id := v_next_id + 1;
                    v_rows(v_n).enrollment_id       := v_next_id;
                    v_rows(v_n).student_id          := v_sid;
                    v_rows(v_n).course_id           := course_id_of(v_src(i).code_module);
                    v_rows(v_n).enrollment_date     := v_start + to_num(v_src(i).date_registration);   -- '?' -> NULL
                    v_rows(v_n).term                := v_src(i).code_presentation;
                    v_rows(v_n).final_result        := v_src(i).final_result;
                    v_rows(v_n).unregistration_date := v_start + to_num(v_src(i).date_unregistration);
                    v_rows(v_n).prev_attempts       := to_num(v_src(i).num_of_prev_attempts);
                    v_rows(v_n).studied_credits     := to_num(v_src(i).studied_credits);
                    v_keys(v_n) := v_key;
                END IF;
            END LOOP;

            IF v_n > 0 THEN
                BEGIN
                    FORALL i IN 1 .. v_n SAVE EXCEPTIONS
                        INSERT INTO Enrollments VALUES v_rows(i);
                    g_loaded('ENROLLMENTS') := g_loaded('ENROLLMENTS') + v_n;
                EXCEPTION
                    WHEN e_bulk_errors THEN
                        -- copy the errors first: the next INSERT resets SQL%BULK_EXCEPTIONS
                        FOR j IN 1 .. SQL%BULK_EXCEPTIONS.COUNT LOOP
                            v_err_idx(j)  := SQL%BULK_EXCEPTIONS(j).ERROR_INDEX;
                            v_err_code(j) := SQL%BULK_EXCEPTIONS(j).ERROR_CODE;
                        END LOOP;
                        g_loaded('ENROLLMENTS') := g_loaded('ENROLLMENTS') + v_n - v_err_idx.COUNT;
                        FOR j IN 1 .. v_err_idx.COUNT LOOP
                            add_reject('ENROLLMENTS', 'studentInfo.csv', v_keys(v_err_idx(j)),
                                       bulk_reason(v_err_code(j), 'UNKNOWN_STUDENT'),
                                       'ORA-' || LPAD(v_err_code(j), 5, '0'));
                        END LOOP;
                        v_err_idx.DELETE; v_err_code.DELETE;
                END;
            END IF;
        END LOOP;
        CLOSE c_src;
    END load_enrollments;

    -- -----------------------------------------------------------------
    -- Step 5: assessment scores (173,912 rows) - BULK COLLECT + FORALL
    -- -----------------------------------------------------------------
    PROCEDURE load_results IS
        CURSOR c_src IS
            SELECT id_assessment, id_student, date_submitted, is_banked, score
            FROM   stg_student_assessment;

        TYPE t_src    IS TABLE OF c_src%ROWTYPE;
        TYPE t_rows   IS TABLE OF Assessment_Results%ROWTYPE INDEX BY PLS_INTEGER;
        TYPE t_keys   IS TABLE OF VARCHAR2(200)              INDEX BY PLS_INTEGER;
        TYPE t_errs   IS TABLE OF NUMBER                     INDEX BY PLS_INTEGER;
        TYPE t_exists IS TABLE OF BOOLEAN                    INDEX BY PLS_INTEGER;

        v_src        t_src;
        v_rows       t_rows;
        v_keys       t_keys;
        v_err_idx    t_errs;
        v_err_code   t_errs;
        v_assessment t_exists;    -- assessment IDs that were loaded
        v_n          PLS_INTEGER;
        v_key        VARCHAR2(200);
        v_aid        NUMBER;
        v_sid        NUMBER;
        v_score      NUMBER;
        v_banked     NUMBER;

        e_bulk_errors EXCEPTION;
        PRAGMA EXCEPTION_INIT(e_bulk_errors, -24381);
    BEGIN
        count_init('ASSESSMENT_RESULTS');
        FOR a IN (SELECT assessment_id FROM Assessments) LOOP
            v_assessment(a.assessment_id) := TRUE;
        END LOOP;

        OPEN c_src;
        LOOP
            FETCH c_src BULK COLLECT INTO v_src LIMIT c_batch_size;
            EXIT WHEN v_src.COUNT = 0;

            v_rows.DELETE; v_keys.DELETE; v_n := 0;

            FOR i IN 1 .. v_src.COUNT LOOP
                g_read('ASSESSMENT_RESULTS') := g_read('ASSESSMENT_RESULTS') + 1;
                v_key    := v_src(i).id_assessment || '/' || v_src(i).id_student;
                v_aid    := to_num(v_src(i).id_assessment);
                v_sid    := to_num(v_src(i).id_student);
                v_score  := to_num(v_src(i).score);
                v_banked := to_num(v_src(i).is_banked);

                IF v_aid IS NULL OR v_sid IS NULL THEN
                    add_reject('ASSESSMENT_RESULTS', 'studentAssessment.csv', v_key, 'BAD_ID', v_key);
                ELSIF v_src(i).score IS NULL OR TRIM(v_src(i).score) = '?' THEN
                    add_reject('ASSESSMENT_RESULTS', 'studentAssessment.csv', v_key, 'MISSING_SCORE', v_src(i).score);
                ELSIF v_score IS NULL OR v_score NOT BETWEEN 0 AND 100 THEN
                    add_reject('ASSESSMENT_RESULTS', 'studentAssessment.csv', v_key, 'BAD_SCORE', v_src(i).score);
                ELSIF NOT v_assessment.EXISTS(v_aid) THEN
                    add_reject('ASSESSMENT_RESULTS', 'studentAssessment.csv', v_key, 'UNKNOWN_ASSESSMENT', v_src(i).id_assessment);
                ELSIF v_banked IS NULL OR v_banked NOT IN (0, 1) THEN
                    add_reject('ASSESSMENT_RESULTS', 'studentAssessment.csv', v_key, 'BAD_FLAG', v_src(i).is_banked);
                ELSE
                    v_n := v_n + 1;
                    v_rows(v_n).assessment_id := v_aid;
                    v_rows(v_n).student_id    := v_sid;
                    v_rows(v_n).submitted_day := to_num(v_src(i).date_submitted);
                    v_rows(v_n).is_banked     := v_banked;
                    v_rows(v_n).score         := v_score;
                    v_keys(v_n) := v_key;
                END IF;
            END LOOP;

            IF v_n > 0 THEN
                BEGIN
                    FORALL i IN 1 .. v_n SAVE EXCEPTIONS
                        INSERT INTO Assessment_Results VALUES v_rows(i);
                    g_loaded('ASSESSMENT_RESULTS') := g_loaded('ASSESSMENT_RESULTS') + v_n;
                EXCEPTION
                    WHEN e_bulk_errors THEN
                        FOR j IN 1 .. SQL%BULK_EXCEPTIONS.COUNT LOOP
                            v_err_idx(j)  := SQL%BULK_EXCEPTIONS(j).ERROR_INDEX;
                            v_err_code(j) := SQL%BULK_EXCEPTIONS(j).ERROR_CODE;
                        END LOOP;
                        g_loaded('ASSESSMENT_RESULTS') := g_loaded('ASSESSMENT_RESULTS') + v_n - v_err_idx.COUNT;
                        FOR j IN 1 .. v_err_idx.COUNT LOOP
                            add_reject('ASSESSMENT_RESULTS', 'studentAssessment.csv', v_keys(v_err_idx(j)),
                                       bulk_reason(v_err_code(j), 'UNKNOWN_STUDENT'),
                                       'ORA-' || LPAD(v_err_code(j), 5, '0'));
                        END LOOP;
                        v_err_idx.DELETE; v_err_code.DELETE;
                END;
            END IF;
        END LOOP;
        CLOSE c_src;
    END load_results;

    -- -----------------------------------------------------------------
    -- Step 6: final grades, from the dataset's final result and the
    -- student's weighted average score in that course offering:
    --   Distinction -> A | Pass with average >= 70 -> B | other Pass -> C
    --   Fail -> F        | Withdrawn -> W
    -- -----------------------------------------------------------------
    PROCEDURE load_grades IS
        v_next_id NUMBER;
    BEGIN
        count_init('GRADES');
        SELECT NVL(MAX(grade_id), 0) INTO v_next_id FROM Grades;

        INSERT INTO Grades (grade_id, student_id, course_id, grade, term, comments)
        SELECT v_next_id + ROWNUM, student_id, course_id, grade, term, comments
        FROM (
            SELECT e.student_id, e.course_id, e.term,
                   CASE e.final_result
                       WHEN 'Distinction' THEN 'A'
                       WHEN 'Pass'        THEN CASE WHEN s.avg_score >= 70 THEN 'B' ELSE 'C' END
                       WHEN 'Fail'        THEN 'F'
                       WHEN 'Withdrawn'   THEN 'W'
                   END AS grade,
                   'OU result: ' || e.final_result
                   || CASE WHEN s.avg_score IS NOT NULL
                           THEN ', weighted average score ' || TO_CHAR(ROUND(s.avg_score, 1), 'FM990.0')
                      END AS comments
            FROM   Enrollments e
            LEFT JOIN (SELECT ar.student_id, a.course_id, a.term_name,
                              SUM(ar.score * a.weight) / NULLIF(SUM(a.weight), 0) AS avg_score
                       FROM   Assessment_Results ar
                       JOIN   Assessments a ON a.assessment_id = ar.assessment_id
                       GROUP  BY ar.student_id, a.course_id, a.term_name) s
                   ON  s.student_id = e.student_id
                   AND s.course_id  = e.course_id
                   AND s.term_name  = e.term
            WHERE  e.final_result IS NOT NULL
            AND    NOT EXISTS (SELECT 1 FROM Grades g
                               WHERE  g.student_id = e.student_id
                               AND    g.course_id  = e.course_id
                               AND    g.term       = e.term)
        );
        g_loaded('GRADES') := SQL%ROWCOUNT;

        -- Each student's first registration date
        UPDATE Students s
        SET    s.enrollment_date = (SELECT MIN(e.enrollment_date)
                                    FROM   Enrollments e
                                    WHERE  e.student_id = s.student_id)
        WHERE  s.enrollment_date IS NULL
        AND    EXISTS (SELECT 1 FROM Student_Profiles p WHERE p.student_id = s.student_id);
    END load_grades;

    -- -----------------------------------------------------------------
    -- Load report
    -- -----------------------------------------------------------------
    PROCEDURE print_line (p_label VARCHAR2, p_value NUMBER) IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE(RPAD(p_label || ' ', 34, '.') || ' ' || TO_CHAR(p_value, 'FM999,999,990'));
    END print_line;

    PROCEDURE print_report (p_started TIMESTAMP, p_seconds NUMBER,
                            p_read NUMBER, p_loaded NUMBER, p_rejected NUMBER) IS
        v_t VARCHAR2(30);
    BEGIN
        DBMS_OUTPUT.PUT_LINE('Load run ' || g_run_id || ' started '
                             || TO_CHAR(p_started, 'DD-MON-YYYY HH24:MI:SS'));
        print_line('Rows read from staging', p_read);
        print_line('Rows loaded', p_loaded);
        print_line('Rows rejected', p_rejected);

        DBMS_OUTPUT.PUT_LINE('By table (read / loaded / rejected):');
        v_t := g_loaded.FIRST;
        WHILE v_t IS NOT NULL LOOP
            DBMS_OUTPUT.PUT_LINE('  ' || RPAD(v_t || ' ', 24, '.') || ' '
                || LPAD(TO_CHAR(g_read(v_t), 'FM999,999,990'), 8) || ' / '
                || LPAD(TO_CHAR(g_loaded(v_t), 'FM999,999,990'), 8) || ' / '
                || LPAD(TO_CHAR(g_rejected(v_t), 'FM999,999,990'), 6));
            v_t := g_loaded.NEXT(v_t);
        END LOOP;

        DBMS_OUTPUT.PUT_LINE('Rejected by reason:');
        FOR r IN (SELECT reason, COUNT(*) AS n
                  FROM   Load_Rejects
                  WHERE  run_id = g_run_id
                  GROUP  BY reason
                  ORDER  BY n DESC, reason)
        LOOP
            print_line('  ' || r.reason, r.n);
        END LOOP;

        DBMS_OUTPUT.PUT_LINE('Load finished in ' || ROUND(p_seconds) || ' s ('
            || 'BULK COLLECT LIMIT ' || c_batch_size || ', FORALL SAVE EXCEPTIONS)');
    END print_report;

    -- -----------------------------------------------------------------
    -- Public procedures
    -- -----------------------------------------------------------------
    PROCEDURE run_load (p_user_id IN NUMBER) IS
        v_started  TIMESTAMP := SYSTIMESTAMP;
        v_t0       NUMBER    := DBMS_UTILITY.GET_TIME;
        v_staged   NUMBER;
        v_loaded   NUMBER;
        v_read     NUMBER := 0;
        v_inserted NUMBER := 0;
        v_rejected NUMBER := 0;
        v_t        VARCHAR2(30);
    BEGIN
        g_run_id := NULL;
        pkg_security.check_access(p_user_id, 'RUN_LOAD');
        SELECT COUNT(*) INTO v_staged FROM stg_student_info;
        IF v_staged = 0 THEN
            RAISE_APPLICATION_ERROR(-20301,
                'Staging tables are empty. Load the CSV files first: dataset\load_staging.ps1');
        END IF;

        SELECT COUNT(*) INTO v_loaded FROM Courses WHERE course_id > c_course_offset;
        IF v_loaded > 0 THEN
            RAISE_APPLICATION_ERROR(-20302,
                'The dataset is already loaded. To load it again, run: EXEC pkg_load.reset_data(p_user_id => 1);');
        END IF;

        g_read.DELETE; g_loaded.DELETE; g_rejected.DELETE;

        INSERT INTO Load_Runs (status, loaded_by)
        VALUES ('RUNNING', pkg_security.username_of(p_user_id))
        RETURNING run_id INTO g_run_id;
        COMMIT;   -- keep the run row even if the load fails

        -- One audit row for the whole load instead of one per record
        pkg_audit.start_bulk(p_user_id);

        load_reference;
        load_assessments;
        load_students;
        load_enrollments;
        load_results;
        load_grades;

        -- Rows read come from assessments, studentInfo and studentAssessment;
        -- the other tables are built from those rows, so they add loaded rows only
        v_t := g_loaded.FIRST;
        WHILE v_t IS NOT NULL LOOP
            v_read     := v_read     + g_read(v_t);
            v_inserted := v_inserted + g_loaded(v_t);
            v_rejected := v_rejected + g_rejected(v_t);
            v_t := g_loaded.NEXT(v_t);
        END LOOP;

        UPDATE Load_Runs
        SET    finished_at = SYSTIMESTAMP, status = 'DONE',
               rows_read = v_read, rows_loaded = v_inserted, rows_rejected = v_rejected
        WHERE  run_id = g_run_id;
        pkg_audit.end_bulk('BULK_LOAD', 'run ' || g_run_id || ': ' || v_read || ' rows read, '
                           || v_inserted || ' loaded, ' || v_rejected || ' rejected');
        COMMIT;

        print_report(v_started, (DBMS_UTILITY.GET_TIME - v_t0) / 100, v_read, v_inserted, v_rejected);
    EXCEPTION
        WHEN OTHERS THEN
            ROLLBACK;
            pkg_audit.cancel_bulk;
            IF g_run_id IS NOT NULL THEN
                UPDATE Load_Runs SET finished_at = SYSTIMESTAMP, status = 'FAILED'
                WHERE  run_id = g_run_id AND status = 'RUNNING';
                COMMIT;
            END IF;
            RAISE;
    END run_load;

    PROCEDURE reset_data (p_user_id IN NUMBER) IS
        TYPE t_ids IS TABLE OF NUMBER;
        v_ids t_ids;
    BEGIN
        pkg_security.check_access(p_user_id, 'RUN_LOAD');
        pkg_audit.start_bulk(p_user_id);
        DELETE FROM Grades             WHERE course_id > c_course_offset;
        DELETE FROM Assessment_Results;
        DELETE FROM Assessments;
        DELETE FROM Enrollments        WHERE course_id > c_course_offset;

        SELECT student_id BULK COLLECT INTO v_ids FROM Student_Profiles;
        DELETE FROM Student_Profiles;
        FORALL i IN 1 .. v_ids.COUNT
            DELETE FROM Students WHERE student_id = v_ids(i);

        DELETE FROM Teaching_Assignments WHERE course_id > c_course_offset;
        DELETE FROM Courses_Instructors  WHERE course_id > c_course_offset;
        DELETE FROM Courses              WHERE course_id > c_course_offset;
        DELETE FROM Terms t
        WHERE  REGEXP_LIKE(t.term_name, '^[0-9]{4}[BJ]$')
        AND    NOT EXISTS (SELECT 1 FROM Enrollments e WHERE e.term = t.term_name)
        AND    NOT EXISTS (SELECT 1 FROM Grades g      WHERE g.term = t.term_name);
        pkg_audit.end_bulk('BULK_DELETE', v_ids.COUNT || ' students and their records removed');
        COMMIT;
        DBMS_OUTPUT.PUT_LINE('Dataset removed (' || v_ids.COUNT || ' students). Load history kept in LOAD_RUNS.');
    EXCEPTION
        WHEN OTHERS THEN
            ROLLBACK;
            pkg_audit.cancel_bulk;
            RAISE;
    END reset_data;

END pkg_load;
/
