--Names: AISHA NIYODUSABA
-- ID:29557
--Assignment 5
-- ============================================
-- 01_setup_and_baseline.sql
-- ============================================
SET SERVEROUTPUT ON

DECLARE
    v_count NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_count FROM user_tables
    WHERE table_name = 'REGISTRAR_LOG';
    IF v_count = 0 THEN
        EXECUTE IMMEDIATE '
            CREATE TABLE registrar_log (
                log_id     NUMBER PRIMARY KEY,
                action     VARCHAR2(30) NOT NULL,
                student_id NUMBER,
                course_id  NUMBER,
                details    VARCHAR2(400),
                logged_by  VARCHAR2(30) DEFAULT USER,
                logged_at  DATE DEFAULT SYSDATE,
                CONSTRAINT chk_registrar_action CHECK (action IN (
                    ''ENROLL'', ''ENROLL_REJECTED'', ''SCORE'',
                    ''SCORE_REJECTED'', ''GPA_UPDATE''))
            )';
        DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG created.');
    ELSE
        DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG already exists.');
    END IF;

    SELECT COUNT(*) INTO v_count FROM user_sequences
    WHERE sequence_name = 'REGISTRAR_LOG_SEQ';
    IF v_count = 0 THEN
        EXECUTE IMMEDIATE 'CREATE SEQUENCE registrar_log_seq
                           START WITH 1 INCREMENT BY 1 NOCACHE';
        DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG_SEQ created.');
    ELSE
        DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG_SEQ already exists.');
    END IF;
END;
/

-- QUERY 1: TUITION BASELINE
SELECT s.student_id,
       s.first_name || ' ' || s.last_name AS full_name,
       COUNT(e.enrollment_id)             AS active_enrollments,
       NVL(SUM(c.credits), 0)             AS total_credits,
       NVL(SUM(c.credits), 0) * 150000    AS tuition
FROM   students s
LEFT JOIN enrollments e ON e.student_id = s.student_id AND e.status = 'Active'
LEFT JOIN courses c     ON c.course_id = e.course_id
WHERE  s.student_id BETWEEN 1001 AND 1010
GROUP BY s.student_id, s.first_name, s.last_name
ORDER BY s.student_id;

-- QUERY 2: GRADE DISTRIBUTION, COMPUTER SCIENCE
SELECT c.course_code, c.course_name,
       COUNT(CASE WHEN e.score >= 90 THEN 1 END)                  AS grade_a,
       COUNT(CASE WHEN e.score >= 80 AND e.score < 90 THEN 1 END) AS grade_b,
       COUNT(CASE WHEN e.score >= 70 AND e.score < 80 THEN 1 END) AS grade_c,
       COUNT(CASE WHEN e.score >= 60 AND e.score < 70 THEN 1 END) AS grade_d,
       COUNT(CASE WHEN e.score < 60 THEN 1 END)                   AS grade_f,
       COUNT(CASE WHEN e.enrollment_id IS NOT NULL
                   AND e.score IS NULL THEN 1 END)                AS ungraded
FROM   courses c
JOIN   departments d ON d.department_name = c.department
LEFT JOIN enrollments e ON e.course_id = c.course_id
WHERE  d.department_name = 'Computer Science'
GROUP BY c.course_code, c.course_name
ORDER BY c.course_code;

-- QUERY 3: STANDALONE FUNCTIONS AND PROCEDURES
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_type IN ('FUNCTION', 'PROCEDURE')
ORDER BY object_type, object_name;


-- ============================================
-- 02_reg_constants_pkg.sql
-- ============================================
CREATE OR REPLACE PACKAGE reg_constants_pkg AS
    c_grade_a_min  CONSTANT NUMBER := 90;
    c_grade_b_min  CONSTANT NUMBER := 80;
    c_grade_c_min  CONSTANT NUMBER := 70;
    c_grade_d_min  CONSTANT NUMBER := 60;
    c_pass_mark    CONSTANT NUMBER := 60;

    c_min_score    CONSTANT NUMBER := 0;
    c_max_score    CONSTANT NUMBER := 100;
    c_score_step   CONSTANT NUMBER := 0.5;

    c_gpa_divisor  CONSTANT NUMBER := 25;
    c_gpa_max      CONSTANT NUMBER := 4;
    c_min_gpa_500  CONSTANT NUMBER := 3.0;

    c_tuition_per_credit CONSTANT NUMBER := 150000;

    c_student_active    CONSTANT VARCHAR2(20) := 'Active';
    c_enrollment_active CONSTANT VARCHAR2(20) := 'Active';

    c_log_enroll          CONSTANT VARCHAR2(30) := 'ENROLL';
    c_log_enroll_rejected CONSTANT VARCHAR2(30) := 'ENROLL_REJECTED';
    c_log_score           CONSTANT VARCHAR2(30) := 'SCORE';
    c_log_score_rejected  CONSTANT VARCHAR2(30) := 'SCORE_REJECTED';
    c_log_gpa_update      CONSTANT VARCHAR2(30) := 'GPA_UPDATE';
END reg_constants_pkg;
/

-- ============================================
-- 03_reg_util_pkg.sql
-- ============================================
CREATE OR REPLACE PACKAGE reg_util_pkg AS
    FUNCTION letter_grade (p_score IN NUMBER) RETURN VARCHAR2;
    FUNCTION round_score  (p_score IN NUMBER) RETURN NUMBER;

    FUNCTION student_name (p_student_id IN NUMBER) RETURN VARCHAR2;
    FUNCTION student_name (p_first_name IN VARCHAR2,
                           p_last_name  IN VARCHAR2) RETURN VARCHAR2;

    FUNCTION seats_left (p_course_id   IN NUMBER)   RETURN NUMBER;
    FUNCTION seats_left (p_course_code IN VARCHAR2) RETURN NUMBER;

    FUNCTION format_rwf (p_amount IN NUMBER) RETURN VARCHAR2;
END reg_util_pkg;
/
-- Overloading: Oracle picks the version from the number and type of the
-- arguments. Two versions with one NUMBER parameter would have the same
-- signature, so seats_left(103) would be ambiguous.

CREATE OR REPLACE PACKAGE BODY reg_util_pkg AS

    FUNCTION letter_grade (p_score IN NUMBER) RETURN VARCHAR2 IS
    BEGIN
        RETURN CASE
            WHEN p_score IS NULL THEN NULL
            WHEN p_score >= reg_constants_pkg.c_grade_a_min THEN 'A'
            WHEN p_score >= reg_constants_pkg.c_grade_b_min THEN 'B'
            WHEN p_score >= reg_constants_pkg.c_grade_c_min THEN 'C'
            WHEN p_score >= reg_constants_pkg.c_grade_d_min THEN 'D'
            ELSE 'F'
        END;
    END letter_grade;

    FUNCTION round_score (p_score IN NUMBER) RETURN NUMBER IS
    BEGIN
        RETURN ROUND(p_score / reg_constants_pkg.c_score_step)
               * reg_constants_pkg.c_score_step;
    END round_score;

    FUNCTION student_name (p_student_id IN NUMBER) RETURN VARCHAR2 IS
        v_first students.first_name%TYPE;
        v_last  students.last_name%TYPE;
    BEGIN
        SELECT first_name, last_name INTO v_first, v_last
        FROM   students WHERE student_id = p_student_id;
        RETURN v_first || ' ' || v_last;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN RETURN 'Unknown student';
    END student_name;

    FUNCTION student_name (p_first_name IN VARCHAR2,
                           p_last_name  IN VARCHAR2) RETURN VARCHAR2 IS
    BEGIN
        RETURN INITCAP(TRIM(p_first_name)) || ' ' || INITCAP(TRIM(p_last_name));
    END student_name;

    FUNCTION seats_left (p_course_id IN NUMBER) RETURN NUMBER IS
        v_max    courses.max_students%TYPE;
        v_active NUMBER;
    BEGIN
        SELECT max_students INTO v_max
        FROM   courses WHERE course_id = p_course_id;
        SELECT COUNT(*) INTO v_active
        FROM   enrollments
        WHERE  course_id = p_course_id
        AND    status = reg_constants_pkg.c_enrollment_active;
        RETURN v_max - v_active;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN RETURN NULL;
    END seats_left;

    FUNCTION seats_left (p_course_code IN VARCHAR2) RETURN NUMBER IS
        v_id courses.course_id%TYPE;
    BEGIN
        SELECT course_id INTO v_id
        FROM   courses WHERE course_code = p_course_code;
        RETURN seats_left(v_id);
    EXCEPTION
        WHEN NO_DATA_FOUND THEN RETURN NULL;
    END seats_left;

    FUNCTION format_rwf (p_amount IN NUMBER) RETURN VARCHAR2 IS
    BEGIN
        RETURN 'RWF ' || TO_CHAR(NVL(p_amount, 0), 'FM999,999,999,990');
    END format_rwf;

END reg_util_pkg;
/

-- ============================================
-- 04_registrar_pkg.sql
-- ============================================
CREATE OR REPLACE PACKAGE registrar_pkg AS
    PROCEDURE enroll_student(p_student_id IN  NUMBER,
                             p_course_id  IN  NUMBER,
                             p_message    OUT VARCHAR2);
    PROCEDURE enroll_student(p_student_id  IN  NUMBER,
                             p_course_code IN  VARCHAR2,
                             p_message     OUT VARCHAR2);
    PROCEDURE record_score(p_enrollment_id IN  NUMBER,
                           p_score         IN  NUMBER,
                           p_message       OUT VARCHAR2);
    PROCEDURE recalculate_gpa(p_student_id IN  NUMBER,
                              p_old_gpa    OUT NUMBER,
                              p_new_gpa    OUT NUMBER);
    PROCEDURE print_session_summary;
    PROCEDURE reset_session;
END registrar_pkg;
/

CREATE OR REPLACE PACKAGE BODY registrar_pkg AS

    -- private session state
    g_enrolled        NUMBER := 0;
    g_rejected        NUMBER := 0;
    g_scores_saved    NUMBER := 0;
    g_scores_rejected NUMBER := 0;
    g_gpa_updates     NUMBER := 0;
    g_start_time      TIMESTAMP;
    g_semester        courses.semester%TYPE;

    -- private: write one row to REGISTRAR_LOG (R8)
    PROCEDURE log_action(p_action     IN VARCHAR2,
                         p_student_id IN NUMBER,
                         p_course_id  IN NUMBER,
                         p_details    IN VARCHAR2) IS
    BEGIN
        INSERT INTO registrar_log
               (log_id, action, student_id, course_id, details)
        VALUES (registrar_log_seq.NEXTVAL, p_action, p_student_id,
                p_course_id, SUBSTR(p_details, 1, 400));
    END log_action;

    -- private: 'OK' or the first failing rule (R1-R4)
    FUNCTION can_enroll(p_student_id IN NUMBER,
                        p_course_id  IN NUMBER) RETURN VARCHAR2 IS
        v_status students.status%TYPE;
        v_gpa    students.gpa%TYPE;
        v_code   courses.course_code%TYPE;
        v_count  NUMBER;
    BEGIN
        BEGIN
            SELECT status, gpa INTO v_status, v_gpa
            FROM   students WHERE student_id = p_student_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN RETURN 'STUDENT NOT FOUND';
        END;

        IF v_status <> reg_constants_pkg.c_student_active THEN
            RETURN 'STUDENT NOT ACTIVE';
        END IF;

        BEGIN
            SELECT course_code INTO v_code
            FROM   courses WHERE course_id = p_course_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN RETURN 'COURSE NOT FOUND';
        END;

        SELECT COUNT(*) INTO v_count FROM enrollments
        WHERE  student_id = p_student_id AND course_id = p_course_id;
        IF v_count > 0 THEN RETURN 'ALREADY ENROLLED'; END IF;

        IF reg_util_pkg.seats_left(p_course_id) <= 0 THEN
            RETURN 'COURSE FULL';
        END IF;

        IF REGEXP_SUBSTR(v_code, '[0-9]') = '5'
           AND NVL(v_gpa, 0) < reg_constants_pkg.c_min_gpa_500 THEN
            RETURN 'GPA TOO LOW';
        END IF;

        RETURN 'OK';
    END can_enroll;

    -- enroll by course ID (R1-R4, R8), no COMMIT (R9)
    PROCEDURE enroll_student(p_student_id IN  NUMBER,
                             p_course_id  IN  NUMBER,
                             p_message    OUT VARCHAR2) IS
        v_reason VARCHAR2(50);
        v_code   courses.course_code%TYPE;
    BEGIN
        v_reason := can_enroll(p_student_id, p_course_id);

        IF v_reason = 'OK' THEN
            INSERT INTO enrollments
                   (enrollment_id, student_id, course_id,
                    enrollment_date, status, score, grade)
            VALUES (enrollment_seq.NEXTVAL, p_student_id, p_course_id,
                    SYSDATE, reg_constants_pkg.c_enrollment_active,
                    NULL, NULL);

            SELECT course_code INTO v_code
            FROM   courses WHERE course_id = p_course_id;

            p_message := 'Enrolled: ' || reg_util_pkg.student_name(p_student_id)
                         || ' in ' || v_code || ' (' || g_semester || ')';
            log_action(reg_constants_pkg.c_log_enroll,
                       p_student_id, p_course_id, p_message);
            g_enrolled := g_enrolled + 1;
        ELSE
            p_message := 'Rejected: ' || v_reason;
            log_action(reg_constants_pkg.c_log_enroll_rejected,
                       p_student_id, p_course_id, p_message);
            g_rejected := g_rejected + 1;
        END IF;
    END enroll_student;

    -- enroll by course code: find the ID, then call the ID version
    PROCEDURE enroll_student(p_student_id  IN  NUMBER,
                             p_course_code IN  VARCHAR2,
                             p_message     OUT VARCHAR2) IS
        v_course_id courses.course_id%TYPE;
    BEGIN
        BEGIN
            SELECT course_id INTO v_course_id
            FROM   courses WHERE course_code = p_course_code;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                p_message := 'Rejected: COURSE NOT FOUND';
                log_action(reg_constants_pkg.c_log_enroll_rejected,
                           p_student_id, NULL,
                           p_message || ' (' || p_course_code || ')');
                g_rejected := g_rejected + 1;
                RETURN;
        END;
        enroll_student(p_student_id, v_course_id, p_message);
    END enroll_student;

    -- save a score: range check, round, grade (R5, R6, R8)
    PROCEDURE record_score(p_enrollment_id IN  NUMBER,
                           p_score         IN  NUMBER,
                           p_message       OUT VARCHAR2) IS
        v_student_id enrollments.student_id%TYPE;
        v_course_id  enrollments.course_id%TYPE;
        v_old_score  enrollments.score%TYPE;
        v_score      NUMBER;
        v_grade      VARCHAR2(2);
    BEGIN
        BEGIN
            SELECT student_id, course_id, score
            INTO   v_student_id, v_course_id, v_old_score
            FROM   enrollments WHERE enrollment_id = p_enrollment_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                p_message := 'Rejected: ENROLLMENT NOT FOUND';
                log_action(reg_constants_pkg.c_log_score_rejected, NULL, NULL,
                           p_message || ' (' || p_enrollment_id || ')');
                g_scores_rejected := g_scores_rejected + 1;
                RETURN;
        END;

        IF p_score IS NULL
           OR p_score < reg_constants_pkg.c_min_score
           OR p_score > reg_constants_pkg.c_max_score THEN
            p_message := 'Rejected: score must be between '
                         || reg_constants_pkg.c_min_score || ' and '
                         || reg_constants_pkg.c_max_score;
            log_action(reg_constants_pkg.c_log_score_rejected,
                       v_student_id, v_course_id,
                       p_message || ' (got ' || NVL(TO_CHAR(p_score), 'NULL') || ')');
            g_scores_rejected := g_scores_rejected + 1;
            RETURN;
        END IF;

        v_score := reg_util_pkg.round_score(p_score);
        v_grade := reg_util_pkg.letter_grade(v_score);

        UPDATE enrollments SET score = v_score, grade = v_grade
        WHERE  enrollment_id = p_enrollment_id;

        p_message := 'Score saved: ' || TO_CHAR(v_score, 'FM990.0')
                     || ' (' || v_grade || ')';
        log_action(reg_constants_pkg.c_log_score, v_student_id, v_course_id,
                   'Old: ' || NVL(TO_CHAR(v_old_score), 'none')
                   || ' New: ' || TO_CHAR(v_score, 'FM990.0'));
        g_scores_saved := g_scores_saved + 1;
    END record_score;

    -- GPA = average score / divisor, 2 decimals, capped (R7)
    PROCEDURE recalculate_gpa(p_student_id IN  NUMBER,
                              p_old_gpa    OUT NUMBER,
                              p_new_gpa    OUT NUMBER) IS
        v_avg    NUMBER;
        v_graded NUMBER;
    BEGIN
        BEGIN
            SELECT gpa INTO p_old_gpa
            FROM   students WHERE student_id = p_student_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                p_old_gpa := NULL;
                p_new_gpa := NULL;
                RETURN;
        END;

        SELECT AVG(score), COUNT(score) INTO v_avg, v_graded
        FROM   enrollments
        WHERE  student_id = p_student_id AND score IS NOT NULL;

        IF v_graded = 0 THEN
            p_new_gpa := p_old_gpa;
        ELSE
            p_new_gpa := LEAST(ROUND(v_avg / reg_constants_pkg.c_gpa_divisor, 2),
                               reg_constants_pkg.c_gpa_max);
            IF p_old_gpa IS NULL OR p_new_gpa <> p_old_gpa THEN
                UPDATE students SET gpa = p_new_gpa
                WHERE  student_id = p_student_id;
                log_action(reg_constants_pkg.c_log_gpa_update, p_student_id, NULL,
                           'GPA ' || TO_CHAR(p_old_gpa) || ' -> ' || TO_CHAR(p_new_gpa));
                g_gpa_updates := g_gpa_updates + 1;
            END IF;
        END IF;
    END recalculate_gpa;

    PROCEDURE print_session_summary IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE('--- Session summary ---');
        DBMS_OUTPUT.PUT_LINE('Session started : '
                             || TO_CHAR(g_start_time, 'YYYY-MM-DD HH24:MI:SS'));
        DBMS_OUTPUT.PUT_LINE('Enrolled        : ' || g_enrolled);
        DBMS_OUTPUT.PUT_LINE('Rejected        : ' || g_rejected);
        DBMS_OUTPUT.PUT_LINE('Scores saved    : ' || g_scores_saved);
        DBMS_OUTPUT.PUT_LINE('Scores rejected : ' || g_scores_rejected);
        DBMS_OUTPUT.PUT_LINE('GPA updates     : ' || g_gpa_updates);
    END print_session_summary;

    PROCEDURE reset_session IS
    BEGIN
        g_enrolled := 0;
        g_rejected := 0;
        g_scores_saved := 0;
        g_scores_rejected := 0;
        g_gpa_updates := 0;
    END reset_session;

-- initialization: runs once per session, on first call
BEGIN
    g_start_time := SYSTIMESTAMP;
    BEGIN
        SELECT MAX(semester) INTO g_semester FROM courses;
    EXCEPTION
        WHEN OTHERS THEN g_semester := 'Unknown';
    END;
    DBMS_OUTPUT.PUT_LINE('registrar_pkg loaded for ' || g_semester);
END registrar_pkg;
/


-- ============================================
-- 05_report_pkg.sql
-- ============================================
CREATE OR REPLACE PACKAGE report_pkg AS
    FUNCTION  tuition_for_credits(p_credits IN NUMBER) RETURN NUMBER;
    FUNCTION  tuition_for_student(p_student_id IN NUMBER) RETURN NUMBER;
    PROCEDURE student_transcript(p_student_id IN NUMBER);
    PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL);
END report_pkg;
/


CREATE OR REPLACE PACKAGE BODY report_pkg AS

    FUNCTION tuition_for_credits(p_credits IN NUMBER) RETURN NUMBER IS
    BEGIN
        RETURN NVL(p_credits, 0) * reg_constants_pkg.c_tuition_per_credit;
    END tuition_for_credits;

    FUNCTION tuition_for_student(p_student_id IN NUMBER) RETURN NUMBER IS
        v_credits NUMBER;
    BEGIN
        SELECT NVL(SUM(c.credits), 0) INTO v_credits
        FROM   enrollments e
        JOIN   courses c ON c.course_id = e.course_id
        WHERE  e.student_id = p_student_id
        AND    e.status = reg_constants_pkg.c_enrollment_active;
        RETURN tuition_for_credits(v_credits);
    END tuition_for_student;

    PROCEDURE student_transcript(p_student_id IN NUMBER) IS
        v_gpa     students.gpa%TYPE;
        v_credits NUMBER := 0;
    BEGIN
        DBMS_OUTPUT.PUT_LINE('Transcript: '
                             || reg_util_pkg.student_name(p_student_id));
        DBMS_OUTPUT.PUT_LINE(RPAD('Code', 10) || RPAD('Course', 32)
                             || RPAD('Cr', 4) || RPAD('Score', 12) || 'Grade');

        FOR r IN (SELECT c.course_code, c.course_name, c.credits,
                         e.score, e.status
                  FROM   enrollments e
                  JOIN   courses c ON c.course_id = e.course_id
                  WHERE  e.student_id = p_student_id
                  ORDER BY c.course_code) LOOP
            DBMS_OUTPUT.PUT_LINE(
                RPAD(r.course_code, 10) || RPAD(r.course_name, 32)
                || RPAD(r.credits, 4)
                || RPAD(NVL(TO_CHAR(r.score), 'Not graded'), 12)
                || NVL(reg_util_pkg.letter_grade(r.score), '-'));
            IF r.status = reg_constants_pkg.c_enrollment_active THEN
                v_credits := v_credits + r.credits;
            END IF;
        END LOOP;

        BEGIN
            SELECT gpa INTO v_gpa FROM students
            WHERE  student_id = p_student_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN v_gpa := NULL;
        END;

        DBMS_OUTPUT.PUT_LINE('GPA           : ' || NVL(TO_CHAR(v_gpa), 'n/a'));
        DBMS_OUTPUT.PUT_LINE('Total credits : ' || v_credits);
        DBMS_OUTPUT.PUT_LINE('Tuition       : '
            || reg_util_pkg.format_rwf(tuition_for_credits(v_credits)));
    END student_transcript;

    PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL) IS
        CURSOR c_courses IS
            SELECT course_id, course_code, course_name
            FROM   courses
            WHERE  p_department IS NULL OR department = p_department
            ORDER BY course_code;

        CURSOR c_enr(p_course_id NUMBER) IS
            SELECT score FROM enrollments WHERE course_id = p_course_id;

        v_course c_courses%ROWTYPE;
        v_enr    c_enr%ROWTYPE;
        v_a NUMBER; v_b NUMBER; v_c NUMBER; v_d NUMBER; v_f NUMBER;
        v_ungraded NUMBER;
    BEGIN
        OPEN c_courses;
        LOOP
            FETCH c_courses INTO v_course;
            EXIT WHEN c_courses%NOTFOUND;

            v_a := 0; v_b := 0; v_c := 0; v_d := 0; v_f := 0; v_ungraded := 0;

            OPEN c_enr(v_course.course_id);
            LOOP
                FETCH c_enr INTO v_enr;
                EXIT WHEN c_enr%NOTFOUND;
                IF v_enr.score IS NULL THEN
                    v_ungraded := v_ungraded + 1;
                ELSE
                    CASE reg_util_pkg.letter_grade(v_enr.score)
                        WHEN 'A' THEN v_a := v_a + 1;
                        WHEN 'B' THEN v_b := v_b + 1;
                        WHEN 'C' THEN v_c := v_c + 1;
                        WHEN 'D' THEN v_d := v_d + 1;
                        ELSE v_f := v_f + 1;
                    END CASE;
                END IF;
            END LOOP;
            CLOSE c_enr;

            DBMS_OUTPUT.PUT_LINE(v_course.course_code || ' - ' || v_course.course_name
                || ' | seats left: ' || reg_util_pkg.seats_left(v_course.course_id)
                || ' | A=' || v_a || ' B=' || v_b || ' C=' || v_c
                || ' D=' || v_d || ' F=' || v_f || ' Ungraded=' || v_ungraded);
        END LOOP;
        CLOSE c_courses;
    END course_report;

END report_pkg;
/


-- ============================================
-- 06_integration_test.sql
-- ============================================
SET SERVEROUTPUT ON

VARIABLE enr_before NUMBER
VARIABLE log_before NUMBER
BEGIN
    SELECT COUNT(*) INTO :enr_before FROM enrollments;
    SELECT COUNT(*) INTO :log_before FROM registrar_log;
    DBMS_OUTPUT.PUT_LINE('Before: enrollments=' || :enr_before
                         || ' log rows=' || :log_before);
END;
/

-- test conditions
UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
UPDATE courses  SET max_students = 3     WHERE course_id = 115;

DECLARE
    v_msg    VARCHAR2(400);
    v_enr_id NUMBER;
    v_old    NUMBER;
    v_new    NUMBER;
BEGIN
    registrar_pkg.reset_session;

    registrar_pkg.enroll_student(1010, 103, v_msg);
    DBMS_OUTPUT.PUT_LINE('P1 : ' || v_msg);
    registrar_pkg.enroll_student(1001, 'CS101', v_msg);
    DBMS_OUTPUT.PUT_LINE('P2 : ' || v_msg);
    registrar_pkg.enroll_student(1016, 'CS501', v_msg);
    DBMS_OUTPUT.PUT_LINE('P3 : ' || v_msg);
    registrar_pkg.enroll_student(1049, 104, v_msg);
    DBMS_OUTPUT.PUT_LINE('P4 : ' || v_msg);
    registrar_pkg.enroll_student(1020, 'ENG101', v_msg);
    DBMS_OUTPUT.PUT_LINE('P5 : ' || v_msg);
    registrar_pkg.enroll_student(1030, 'XX999', v_msg);
    DBMS_OUTPUT.PUT_LINE('P6 : ' || v_msg);

    DBMS_OUTPUT.PUT_LINE('P7 : seats_left(103)=' || reg_util_pkg.seats_left(103)
                         || ' seats_left(CS202)=' || reg_util_pkg.seats_left('CS202'));

    SELECT enrollment_id INTO v_enr_id
    FROM   enrollments WHERE student_id = 1010 AND course_id = 103;

    registrar_pkg.record_score(v_enr_id, 87.3, v_msg);
    DBMS_OUTPUT.PUT_LINE('P8 : ' || v_msg);
    registrar_pkg.record_score(5, 105, v_msg);
    DBMS_OUTPUT.PUT_LINE('P9 : ' || v_msg);

    registrar_pkg.recalculate_gpa(1010, v_old, v_new);
    DBMS_OUTPUT.PUT_LINE('P10: ' || TO_CHAR(v_old, 'FM0.00')
                         || ' -> ' || TO_CHAR(v_new, 'FM0.00'));

    DBMS_OUTPUT.PUT_LINE('P11: 1001='
        || reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1001))
        || ' 1010='
        || reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1010)));

    DBMS_OUTPUT.PUT_LINE('P12:');
    registrar_pkg.print_session_summary;
END;
/

-- P14: uncomment, run, screenshot the PLS-00302 error, comment out again
-- BEGIN
--     DBMS_OUTPUT.PUT_LINE(registrar_pkg.can_enroll(1010, 103));
-- END;
-- /

-- P15: rollback and proof
ROLLBACK;

SELECT COUNT(*) AS enrollments_after FROM enrollments;
SELECT COUNT(*) AS log_rows_after, :log_before AS log_rows_before
FROM   registrar_log;
SELECT student_id, status FROM students WHERE student_id = 1049;
SELECT course_id, max_students FROM courses WHERE course_id = 115;

-- summary after ROLLBACK, before reset (README question 3)
BEGIN
    DBMS_OUTPUT.PUT_LINE('After ROLLBACK, before reset:');
    registrar_pkg.print_session_summary;
END;
/

-- P13: reset, then summary
BEGIN
    registrar_pkg.reset_session;
    DBMS_OUTPUT.PUT_LINE('P13: after reset_session');
    registrar_pkg.print_session_summary;
END;
/

-- ============================================
-- 07_package_management.sql
-- ============================================
SET SERVEROUTPUT ON

-- 1. packages and status
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG',
                       'REGISTRAR_PKG', 'REPORT_PKG')
ORDER BY object_name, object_type;

-- 2. source lines
SELECT name, type, COUNT(*) AS source_lines
FROM   user_source
WHERE  name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG',
                'REGISTRAR_PKG', 'REPORT_PKG')
GROUP BY name, type
ORDER BY name, type;

-- 3. dependencies on the constants and util packages
SELECT name, type, referenced_name
FROM   user_dependencies
WHERE  referenced_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG')
AND    name IN ('REG_UTIL_PKG', 'REGISTRAR_PKG', 'REPORT_PKG')
ORDER BY referenced_name, name, type;

-- 4. recompile the body and check status
ALTER PACKAGE registrar_pkg COMPILE BODY;

SELECT object_name, object_type, status
FROM   user_objects WHERE object_name = 'REGISTRAR_PKG';

-- 5a. standalone objects to retire
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_type IN ('FUNCTION', 'PROCEDURE')
ORDER BY object_type, object_name;

-- 5b. do the packages use them? (expect no rows)
SELECT name, type, referenced_name, referenced_type
FROM   user_dependencies
WHERE  name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG',
                'REGISTRAR_PKG', 'REPORT_PKG')
AND    referenced_type IN ('FUNCTION', 'PROCEDURE')
AND    referenced_owner = USER;

-- 5c. drop them (drops ALL standalone functions and procedures)
BEGIN
    FOR r IN (SELECT object_name, object_type FROM user_objects
              WHERE  object_type IN ('FUNCTION', 'PROCEDURE')) LOOP
        EXECUTE IMMEDIATE 'DROP ' || r.object_type || ' ' || r.object_name;
        DBMS_OUTPUT.PUT_LINE('Dropped ' || r.object_type || ' ' || r.object_name);
    END LOOP;
END;
/

-- 5d. final object list
SELECT object_name, object_type, status
FROM   user_objects
ORDER BY object_type, object_name;
