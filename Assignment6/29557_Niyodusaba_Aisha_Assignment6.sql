-- ============================================
-- 01_setup_and_baseline.sql
-- ============================================
SET SERVEROUTPUT ON SIZE UNLIMITED

-- PHASE 0.1: AUDIT TABLE AND SEQUENCE (types copied from ENROLLMENTS)
DECLARE
    v_count NUMBER;

    FUNCTION col_type(p_col IN VARCHAR2) RETURN VARCHAR2 IS
        v_type VARCHAR2(60);
    BEGIN
        SELECT data_type ||
               CASE
                   WHEN data_type IN ('VARCHAR2', 'CHAR')
                        THEN '(' || char_length || ')'
                   WHEN data_type = 'NUMBER' AND data_precision IS NOT NULL
                        THEN '(' || data_precision || ',' || NVL(data_scale, 0) || ')'
                   ELSE ''
               END
        INTO   v_type
        FROM   user_tab_columns
        WHERE  table_name = 'ENROLLMENTS' AND column_name = p_col;
        RETURN v_type;
    END col_type;
BEGIN
    SELECT COUNT(*) INTO v_count FROM user_tables
    WHERE table_name = 'ENROLLMENT_AUDIT';
    IF v_count = 0 THEN
        EXECUTE IMMEDIATE
            'CREATE TABLE enrollment_audit (
                audit_id      NUMBER PRIMARY KEY,
                enrollment_id ' || col_type('ENROLLMENT_ID') || ',
                student_id    ' || col_type('STUDENT_ID')    || ',
                course_id     ' || col_type('COURSE_ID')     || ',
                action        CHAR(1) NOT NULL,
                old_status    ' || col_type('STATUS') || ',
                new_status    ' || col_type('STATUS') || ',
                old_score     ' || col_type('SCORE')  || ',
                new_score     ' || col_type('SCORE')  || ',
                old_grade     ' || col_type('GRADE')  || ',
                new_grade     ' || col_type('GRADE')  || ',
                changed_by    VARCHAR2(30) DEFAULT USER,
                changed_at    TIMESTAMP DEFAULT SYSTIMESTAMP,
                CONSTRAINT chk_audit_action CHECK (action IN (''I'', ''U'', ''D''))
            )';
        DBMS_OUTPUT.PUT_LINE('ENROLLMENT_AUDIT created.');
    ELSE
        DBMS_OUTPUT.PUT_LINE('ENROLLMENT_AUDIT already exists.');
    END IF;

    SELECT COUNT(*) INTO v_count FROM user_sequences
    WHERE sequence_name = 'ENROLLMENT_AUDIT_SEQ';
    IF v_count = 0 THEN
        EXECUTE IMMEDIATE 'CREATE SEQUENCE enrollment_audit_seq
                           START WITH 1 INCREMENT BY 1 NOCACHE';
        DBMS_OUTPUT.PUT_LINE('ENROLLMENT_AUDIT_SEQ created.');
    ELSE
        DBMS_OUTPUT.PUT_LINE('ENROLLMENT_AUDIT_SEQ already exists.');
    END IF;
END;
/

-- PHASE 0.2.1: GRADE MISMATCHES
SELECT *
FROM (SELECT e.enrollment_id,
             s.first_name || ' ' || s.last_name AS student_name,
             c.course_code,
             e.score,
             e.grade AS stored_grade,
             CASE WHEN e.score >= 90 THEN 'A'
                  WHEN e.score >= 80 THEN 'B'
                  WHEN e.score >= 70 THEN 'C'
                  WHEN e.score >= 60 THEN 'D'
                  ELSE 'F'
             END AS correct_grade
      FROM   enrollments e
      JOIN   students s ON s.student_id = e.student_id
      JOIN   courses  c ON c.course_id  = e.course_id
      WHERE  e.score IS NOT NULL)
WHERE NVL(stored_grade, '?') <> correct_grade
ORDER BY enrollment_id;

-- PHASE 0.2.2: CAPACITY CHECK (empty result is valid)
SELECT c.course_code,
       c.max_students,
       COUNT(*) AS active_enrollments
FROM   courses c
JOIN   enrollments e ON e.course_id = c.course_id
                    AND e.status = 'Active'
GROUP BY c.course_id, c.course_code, c.max_students
HAVING COUNT(*) > c.max_students;

-- PHASE 0.2.3: FORMATTING CHECK
SELECT student_id, first_name, last_name, email
FROM   students
WHERE  email      <> LOWER(email)
   OR  first_name <> INITCAP(first_name)
   OR  last_name  <> INITCAP(last_name)
ORDER BY student_id;


-- ============================================
-- 02_trg_support_pkg.sql
-- ============================================
SET SERVEROUTPUT ON SIZE UNLIMITED

CREATE OR REPLACE PACKAGE trg_support_pkg AS
    c_err_invalid_student     CONSTANT PLS_INTEGER := -20101;
    c_err_student_not_active  CONSTANT PLS_INTEGER := -20102;
    c_err_course_full         CONSTANT PLS_INTEGER := -20103;
    c_err_invalid_score       CONSTANT PLS_INTEGER := -20104;
    c_err_grade_change        CONSTANT PLS_INTEGER := -20105;
    c_err_course_in_use       CONSTANT PLS_INTEGER := -20106;
    c_err_capacity_too_low    CONSTANT PLS_INTEGER := -20107;
    c_err_maintenance_mode    CONSTANT PLS_INTEGER := -20108;
    c_err_gpa_too_low         CONSTANT PLS_INTEGER := -20109;

    PROCEDURE raise_error(p_code   IN PLS_INTEGER,
                          p_detail IN VARCHAR2 DEFAULT NULL);

    PROCEDURE set_maintenance_mode(p_on IN BOOLEAN);

    FUNCTION is_maintenance_mode RETURN BOOLEAN;
END trg_support_pkg;
/
SHOW ERRORS

CREATE OR REPLACE PACKAGE BODY trg_support_pkg AS

    -- private flag, only changed through set_maintenance_mode
    g_maintenance BOOLEAN := FALSE;

    -- private: standard text for each error code
    FUNCTION error_text(p_code IN PLS_INTEGER) RETURN VARCHAR2 IS
    BEGIN
        RETURN CASE p_code
            WHEN c_err_invalid_student    THEN 'Invalid student data'
            WHEN c_err_student_not_active THEN 'Student is not active'
            WHEN c_err_course_full        THEN 'Course is full'
            WHEN c_err_invalid_score      THEN 'Invalid score'
            WHEN c_err_grade_change       THEN 'Grade cannot be changed directly'
            WHEN c_err_course_in_use      THEN 'Course has enrollments'
            WHEN c_err_capacity_too_low   THEN 'Capacity below current enrollments'
            WHEN c_err_maintenance_mode   THEN 'Maintenance mode is on'
            WHEN c_err_gpa_too_low        THEN 'GPA too low for 500-level course'
            ELSE 'Unknown error'
        END;
    END error_text;

    -- raise the error with the standard text, then the detail
    PROCEDURE raise_error(p_code   IN PLS_INTEGER,
                          p_detail IN VARCHAR2 DEFAULT NULL) IS
    BEGIN
        RAISE_APPLICATION_ERROR(p_code,
            error_text(p_code) ||
            CASE WHEN p_detail IS NOT NULL THEN ': ' || p_detail END);
    END raise_error;

    PROCEDURE set_maintenance_mode(p_on IN BOOLEAN) IS
    BEGIN
        g_maintenance := NVL(p_on, FALSE);
    END set_maintenance_mode;

    FUNCTION is_maintenance_mode RETURN BOOLEAN IS
    BEGIN
        RETURN g_maintenance;
    END is_maintenance_mode;

END trg_support_pkg;
/

-- Test: two error codes, each in its own inner block
BEGIN
    BEGIN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full,
                                    'CS202 has 25 of 25 seats taken');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('SQLCODE = ' || SQLCODE || ' | constant = '
                || trg_support_pkg.c_err_course_full || ' | '
                || CASE WHEN SQLCODE = trg_support_pkg.c_err_course_full
                        THEN 'MATCH' ELSE 'NO MATCH' END);
            DBMS_OUTPUT.PUT_LINE(SQLERRM);
    END;

    BEGIN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_score,
                                    'score 105');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('SQLCODE = ' || SQLCODE || ' | constant = '
                || trg_support_pkg.c_err_invalid_score || ' | '
                || CASE WHEN SQLCODE = trg_support_pkg.c_err_invalid_score
                        THEN 'MATCH' ELSE 'NO MATCH' END);
            DBMS_OUTPUT.PUT_LINE(SQLERRM);
    END;

    -- maintenance flag
    DBMS_OUTPUT.PUT_LINE('Default maintenance mode: '
        || CASE WHEN trg_support_pkg.is_maintenance_mode THEN 'ON' ELSE 'OFF' END);
    trg_support_pkg.set_maintenance_mode(TRUE);
    DBMS_OUTPUT.PUT_LINE('After set TRUE: '
        || CASE WHEN trg_support_pkg.is_maintenance_mode THEN 'ON' ELSE 'OFF' END);
    trg_support_pkg.set_maintenance_mode(FALSE);
END;
/

-- Assignment 5 helper functions still work
SELECT reg_util_pkg.letter_grade(90)    AS g90,
       reg_util_pkg.letter_grade(89.9)  AS g899,
       reg_util_pkg.letter_grade(59)    AS g59,
       reg_util_pkg.letter_grade(NULL)  AS gnull,
       reg_util_pkg.round_score(87.3)   AS r873,
       reg_util_pkg.round_score(87.2)   AS r872
FROM   dual;


-- ============================================
-- 03_validation_triggers.sql
-- ============================================
SET SERVEROUTPUT ON SIZE UNLIMITED

-- ===========================================
-- TRIGGER : trg_students_validate
-- Table   : STUDENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE
-- Rules   : R1
-- ===========================================
CREATE OR REPLACE TRIGGER trg_students_validate
BEFORE INSERT OR UPDATE ON students
FOR EACH ROW
DECLARE
    v_at PLS_INTEGER;
BEGIN
    :NEW.first_name := INITCAP(TRIM(:NEW.first_name));
    :NEW.last_name  := INITCAP(TRIM(:NEW.last_name));
    :NEW.email      := LOWER(TRIM(:NEW.email));

    IF :NEW.status IS NULL THEN
        :NEW.status := reg_constants_pkg.c_student_active;
    END IF;

    IF :NEW.email IS NOT NULL THEN
        v_at := INSTR(:NEW.email, '@');
        IF v_at = 0 OR INSTR(:NEW.email, '.', v_at) = 0 THEN
            trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,
                'invalid e-mail ' || :NEW.email);
        END IF;
    END IF;

    IF :NEW.status NOT IN ('Active', 'Inactive', 'Suspended', 'Graduated') THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,
            'invalid status ' || :NEW.status);
    END IF;
END trg_students_validate;
/


-- ===========================================
-- TRIGGER : trg_enrollments_before_insert
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT
-- Rules   : R2, R3, R11
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_before_insert
BEFORE INSERT ON enrollments
FOR EACH ROW
DECLARE
    v_status students.status%TYPE;
    v_gpa    students.gpa%TYPE;
    v_code   courses.course_code%TYPE;
BEGIN
    :NEW.enrollment_date := NVL(:NEW.enrollment_date, SYSDATE);
    :NEW.status := NVL(:NEW.status, reg_constants_pkg.c_enrollment_active);

    -- unknown student or course: the foreign keys reject it
    BEGIN
        SELECT status, gpa INTO v_status, v_gpa
        FROM   students WHERE student_id = :NEW.student_id;
        SELECT course_code INTO v_code
        FROM   courses WHERE course_id = :NEW.course_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN RETURN;
    END;

    IF v_status <> reg_constants_pkg.c_student_active THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_student_not_active,
            'student ' || :NEW.student_id || ' is ' || v_status);
    END IF;

    IF REGEXP_SUBSTR(v_code, '[0-9]') = '5'
       AND NVL(v_gpa, 0) < reg_constants_pkg.c_min_gpa_500 THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_gpa_too_low,
            v_code || ' needs GPA ' || reg_constants_pkg.c_min_gpa_500
            || ', student has ' || NVL(TO_CHAR(v_gpa), 'none'));
    END IF;
END trg_enrollments_before_insert;
/


-- ===========================================
-- TRIGGER : trg_enrollments_score
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE OF score, grade
-- Rules   : R5, R6
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_score
BEFORE INSERT OR UPDATE OF score, grade ON enrollments
FOR EACH ROW
FOLLOWS trg_enrollments_before_insert
BEGIN
    -- grade alone cannot be changed
    IF UPDATING('GRADE') AND NOT UPDATING('SCORE') THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_grade_change,
            'enrollment ' || :OLD.enrollment_id);
    END IF;

    IF :NEW.score IS NOT NULL
       AND (:NEW.score < reg_constants_pkg.c_min_score
            OR :NEW.score > reg_constants_pkg.c_max_score) THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_score,
            'score ' || :NEW.score || ' is outside '
            || reg_constants_pkg.c_min_score || ' to '
            || reg_constants_pkg.c_max_score);
    END IF;

    :NEW.score := reg_util_pkg.round_score(:NEW.score);
    :NEW.grade := reg_util_pkg.letter_grade(:NEW.score);
END trg_enrollments_score;
/
SHOW ERRORS

-- ===========================================
-- TRIGGER : trg_courses_protect
-- Table   : COURSES
-- Timing  : BEFORE | Level: ROW
-- Events  : DELETE OR UPDATE OF max_students
-- Rules   : R9
-- ===========================================
CREATE OR REPLACE TRIGGER trg_courses_protect
BEFORE DELETE OR UPDATE OF max_students ON courses
FOR EACH ROW
DECLARE
    v_total  NUMBER;
    v_active NUMBER;
BEGIN
    IF DELETING THEN
        SELECT COUNT(*) INTO v_total
        FROM   enrollments WHERE course_id = :OLD.course_id;
        IF v_total > 0 THEN
            trg_support_pkg.raise_error(trg_support_pkg.c_err_course_in_use,
                :OLD.course_code || ' has ' || v_total || ' enrollment(s)');
        END IF;
    ELSIF UPDATING THEN
        SELECT COUNT(*) INTO v_active
        FROM   enrollments
        WHERE  course_id = :OLD.course_id
        AND    status = reg_constants_pkg.c_enrollment_active;
        IF :NEW.max_students < v_active THEN
            trg_support_pkg.raise_error(trg_support_pkg.c_err_capacity_too_low,
                :OLD.course_code || ' has ' || v_active
                || ' Active enrollments, new limit is ' || :NEW.max_students);
        END IF;
    END IF;
END trg_courses_protect;
/
SHOW ERRORS


-- ============================================
-- 04_audit_cascade_triggers.sql
-- ============================================
SET SERVEROUTPUT ON SIZE UNLIMITED

-- ===========================================
-- TRIGGER : trg_enrollments_audit
-- Table   : ENROLLMENTS
-- Timing  : AFTER | Level: ROW
-- Events  : INSERT OR UPDATE OR DELETE
-- Rules   : R7
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_audit
AFTER INSERT OR UPDATE OR DELETE ON enrollments
FOR EACH ROW
DECLARE
    v_action CHAR(1);
BEGIN
    IF INSERTING THEN
        v_action := 'I';
    ELSIF UPDATING THEN
        v_action := 'U';
    ELSE
        v_action := 'D';
    END IF;

    INSERT INTO enrollment_audit
           (audit_id, enrollment_id, student_id, course_id, action,
            old_status, new_status, old_score, new_score,
            old_grade, new_grade)
    VALUES (enrollment_audit_seq.NEXTVAL,
            NVL(:NEW.enrollment_id, :OLD.enrollment_id),
            NVL(:NEW.student_id,    :OLD.student_id),
            NVL(:NEW.course_id,     :OLD.course_id),
            v_action,
            :OLD.status, :NEW.status,
            :OLD.score,  :NEW.score,
            :OLD.grade,  :NEW.grade);
END trg_enrollments_audit;
/
SHOW ERRORS

-- ===========================================
-- TRIGGER : trg_students_status_cascade
-- Table   : STUDENTS
-- Timing  : AFTER | Level: ROW (with WHEN)
-- Events  : UPDATE OF status
-- Rules   : R8
-- ===========================================
CREATE OR REPLACE TRIGGER trg_students_status_cascade
AFTER UPDATE OF status ON students
FOR EACH ROW
WHEN (OLD.status = 'Active' AND NEW.status <> 'Active')
BEGIN
    UPDATE enrollments
    SET    status = 'Dropped'
    WHERE  student_id = :NEW.student_id
    AND    status = reg_constants_pkg.c_enrollment_active;

    DBMS_OUTPUT.PUT_LINE('Cascade: ' || SQL%ROWCOUNT
        || ' enrollment(s) of student ' || :NEW.student_id || ' set to Dropped');
END trg_students_status_cascade;
/
SHOW ERRORS

-- ===========================================
-- TRIGGER : trg_enrollments_capacity
-- Table   : ENROLLMENTS
-- Timing  : AFTER | Level: STATEMENT
-- Events  : INSERT OR UPDATE OF status
-- Rules   : R4
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_capacity
AFTER INSERT OR UPDATE OF status ON enrollments
BEGIN
    -- statement level: the table is not mutating here
    FOR r IN (SELECT c.course_code, c.max_students,
                     COUNT(*) AS active_cnt
              FROM   courses c
              JOIN   enrollments e ON e.course_id = c.course_id
                                  AND e.status = reg_constants_pkg.c_enrollment_active
              GROUP BY c.course_id, c.course_code, c.max_students
              HAVING COUNT(*) > c.max_students) LOOP
        trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full,
            r.course_code || ' has ' || r.active_cnt || ' of '
            || r.max_students || ' seats taken');
    END LOOP;
END trg_enrollments_capacity;
/
SHOW ERRORS

-- ===========================================
-- TRIGGER : trg_enrollments_maintenance
--============================================================
CREATE OR REPLACE TRIGGER trg_enrollments_maintenance
BEFORE INSERT OR UPDATE OR DELETE ON enrollments
BEGIN
    IF trg_support_pkg.is_maintenance_mode THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_maintenance_mode,
            'ENROLLMENTS is read-only');
    END IF;
END trg_enrollments_maintenance;
/
SHOW ERRORS




-- ============================================
-- 05_report_pkg_audit.sql
-- ============================================
SET SERVEROUTPUT ON SIZE UNLIMITED

CREATE OR REPLACE PACKAGE report_pkg AS
    FUNCTION  tuition_for_credits(p_credits IN NUMBER) RETURN NUMBER;
    FUNCTION  tuition_for_student(p_student_id IN NUMBER) RETURN NUMBER;
    PROCEDURE student_transcript(p_student_id IN NUMBER);
    PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL);
    PROCEDURE audit_report(p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP));
END report_pkg;
/
SHOW ERRORS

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

    -- audit_report: changes since p_since, grouped by enrollment
    PROCEDURE audit_report(p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)) IS
        -- outer: distinct enrollments with audit rows since p_since
        CURSOR c_enr IS
            SELECT DISTINCT a.enrollment_id, a.student_id, c.course_code
            FROM   enrollment_audit a
            LEFT JOIN courses c ON c.course_id = a.course_id
            WHERE  a.changed_at >= p_since
            ORDER BY a.enrollment_id;

        -- inner: the audit rows of one enrollment, in order
        CURSOR c_aud(p_enrollment_id NUMBER) IS
            SELECT audit_id, action, old_status, new_status,
                   old_score, new_score, old_grade, new_grade,
                   changed_by, changed_at
            FROM   enrollment_audit
            WHERE  enrollment_id = p_enrollment_id
            AND    changed_at >= p_since
            ORDER BY audit_id;

        v_enr c_enr%ROWTYPE;
        v_i NUMBER := 0;
        v_u NUMBER := 0;
        v_d NUMBER := 0;
    BEGIN
        DBMS_OUTPUT.PUT_LINE('--- Audit report since '
            || TO_CHAR(p_since, 'YYYY-MM-DD HH24:MI:SS') || ' ---');

        OPEN c_enr;
        LOOP
            FETCH c_enr INTO v_enr;
            EXIT WHEN c_enr%NOTFOUND;

            DBMS_OUTPUT.PUT_LINE('Enrollment ' || v_enr.enrollment_id || ' | '
                || reg_util_pkg.student_name(v_enr.student_id) || ' | '
                || v_enr.course_code);

            FOR a IN c_aud(v_enr.enrollment_id) LOOP
                DBMS_OUTPUT.PUT_LINE(a.action
                    || ' | status ' || NVL(a.old_status, '-') || ' -> ' || NVL(a.new_status, '-')
                    || ' | score ' || NVL(TO_CHAR(a.old_score), '-') || ' -> ' || NVL(TO_CHAR(a.new_score), '-')
                    || ' | grade ' || NVL(a.old_grade, '-') || ' -> ' || NVL(a.new_grade, '-')
                    || ' | by ' || a.changed_by
                    || ' at ' || TO_CHAR(a.changed_at, 'HH24:MI:SS'));
                CASE a.action
                    WHEN 'I' THEN v_i := v_i + 1;
                    WHEN 'U' THEN v_u := v_u + 1;
                    WHEN 'D' THEN v_d := v_d + 1;
                END CASE;
            END LOOP;
        END LOOP;
        CLOSE c_enr;

        DBMS_OUTPUT.PUT_LINE('Inserts: ' || v_i || ' | Updates: ' || v_u
                             || ' | Deletes: ' || v_d);
    END audit_report;

END report_pkg;
/

-- ============================================
-- 06_go_live_test.sql
-- ============================================
SET SERVEROUTPUT ON SIZE UNLIMITED

-- One transaction: no COMMIT anywhere, ended by ROLLBACK below
DECLARE
    v_start   TIMESTAMP := SYSTIMESTAMP;
    v_new_stu NUMBER;
    v_g5      NUMBER;
    v_cnt     NUMBER;
    v_rows    NUMBER;
    v_i       NUMBER;
    v_u       NUMBER;
    v_d       NUMBER;
    v_fn      students.first_name%TYPE;
    v_ln      students.last_name%TYPE;
    v_em      students.email%TYPE;
    v_st      students.status%TYPE;
    v_score   enrollments.score%TYPE;
    v_grade   enrollments.grade%TYPE;
    v_date    enrollments.enrollment_date%TYPE;
BEGIN
    SELECT MAX(student_id) + 1 INTO v_new_stu FROM students;

    -- G1: re-save every score, grades get fixed
    BEGIN
        UPDATE enrollments SET score = score WHERE score IS NOT NULL;
        v_rows := SQL%ROWCOUNT;
        SELECT COUNT(*) INTO v_cnt
        FROM (SELECT e.grade,
                     CASE WHEN e.score >= 90 THEN 'A'
                          WHEN e.score >= 80 THEN 'B'
                          WHEN e.score >= 70 THEN 'C'
                          WHEN e.score >= 60 THEN 'D'
                          ELSE 'F' END AS correct_grade
              FROM   enrollments e WHERE e.score IS NOT NULL)
        WHERE NVL(grade, '?') <> correct_grade;
        DBMS_OUTPUT.PUT_LINE('G1  ' || CASE WHEN v_cnt = 0 THEN 'PASS' ELSE 'FAIL' END
            || ': ' || v_rows || ' rows updated, mismatches now ' || v_cnt);
    EXCEPTION WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('G1  FAIL: ' || SQLERRM);
    END;

    -- G2: student with messy data and no status
    BEGIN
        INSERT INTO students (student_id, first_name, last_name, email)
        VALUES (v_new_stu, '  jane ', ' DOE', 'Jane.Doe@Email.com');
        SELECT first_name, last_name, email, status
        INTO   v_fn, v_ln, v_em, v_st
        FROM   students WHERE student_id = v_new_stu;
        DBMS_OUTPUT.PUT_LINE('G2  '
            || CASE WHEN v_fn = 'Jane' AND v_ln = 'Doe'
                     AND v_em = 'jane.doe@email.com' AND v_st = 'Active'
                    THEN 'PASS' ELSE 'FAIL' END
            || ': ' || v_fn || ' / ' || v_ln || ' / ' || v_em || ' / ' || v_st);
    EXCEPTION WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('G2  FAIL: ' || SQLERRM);
    END;

    -- G3: invalid e-mail
    BEGIN
        INSERT INTO students (student_id, first_name, last_name, email)
        VALUES (v_new_stu + 1, 'Jane', 'Doe', 'jane.doe-at-email');
        DBMS_OUTPUT.PUT_LINE('G3  FAIL: no error');
    EXCEPTION WHEN OTHERS THEN
        IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
            DBMS_OUTPUT.PUT_LINE('G3  PASS: ' || SQLERRM);
        ELSE
            DBMS_OUTPUT.PUT_LINE('G3  FAIL: ' || SQLERRM);
        END IF;
    END;

    -- G4: invalid status
    BEGIN
        UPDATE students SET status = 'Expelled' WHERE student_id = 1001;
        DBMS_OUTPUT.PUT_LINE('G4  FAIL: no error');
    EXCEPTION WHEN OTHERS THEN
        IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
            DBMS_OUTPUT.PUT_LINE('G4  PASS: ' || SQLERRM);
        ELSE
            DBMS_OUTPUT.PUT_LINE('G4  FAIL: ' || SQLERRM);
        END IF;
    END;

    -- G5: enrollment without date or status
    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (enrollment_seq.NEXTVAL, 1010, 103);
        SELECT enrollment_id, enrollment_date, status
        INTO   v_g5, v_date, v_st
        FROM   enrollments WHERE student_id = 1010 AND course_id = 103;
        DBMS_OUTPUT.PUT_LINE('G5  '
            || CASE WHEN TRUNC(v_date) = TRUNC(SYSDATE) AND v_st = 'Active'
                    THEN 'PASS' ELSE 'FAIL' END
            || ': enrollment ' || v_g5 || ', date '
            || TO_CHAR(v_date, 'YYYY-MM-DD') || ', status ' || v_st);
    EXCEPTION WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('G5  FAIL: ' || SQLERRM);
    END;

    -- G6: 500-level course, GPA too low
    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (enrollment_seq.NEXTVAL, 1016, 110);
        DBMS_OUTPUT.PUT_LINE('G6  FAIL: no error');
    EXCEPTION WHEN OTHERS THEN
        IF SQLCODE = trg_support_pkg.c_err_gpa_too_low THEN
            DBMS_OUTPUT.PUT_LINE('G6  PASS: ' || SQLERRM);
        ELSE
            DBMS_OUTPUT.PUT_LINE('G6  FAIL: ' || SQLERRM);
        END IF;
    END;

    -- G7: suspend a student, cascade drops the enrollments
    BEGIN
        SELECT COUNT(*) INTO v_cnt FROM enrollments
        WHERE  student_id = 1049 AND status = 'Active';
        UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
        SELECT COUNT(*) INTO v_rows FROM enrollments
        WHERE  student_id = 1049 AND status = 'Active';
        SELECT COUNT(*) INTO v_i FROM enrollments
        WHERE  student_id = 1049 AND status = 'Dropped';
        DBMS_OUTPUT.PUT_LINE('G7  '
            || CASE WHEN v_cnt > 0 AND v_rows = 0 THEN 'PASS' ELSE 'FAIL' END
            || ': Active before ' || v_cnt || ', Active after ' || v_rows
            || ', Dropped now ' || v_i);
    EXCEPTION WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('G7  FAIL: ' || SQLERRM);
    END;

    -- G8: enroll the suspended student
    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (enrollment_seq.NEXTVAL, 1049, 105);
        DBMS_OUTPUT.PUT_LINE('G8  FAIL: no error');
    EXCEPTION WHEN OTHERS THEN
        IF SQLCODE = trg_support_pkg.c_err_student_not_active THEN
            DBMS_OUTPUT.PUT_LINE('G8  PASS: ' || SQLERRM);
        ELSE
            DBMS_OUTPUT.PUT_LINE('G8  FAIL: ' || SQLERRM);
        END IF;
    END;

    -- G9: lower the capacity of course 115 to its current Active count
    BEGIN
        UPDATE courses SET max_students = 3 WHERE course_id = 115;
        DBMS_OUTPUT.PUT_LINE('G9  PASS: max_students set to 3');
    EXCEPTION WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('G9  FAIL: ' || SQLERRM);
    END;

    -- G10: course 115 is now full
    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (enrollment_seq.NEXTVAL, 1020, 115);
        DBMS_OUTPUT.PUT_LINE('G10 FAIL: no error');
    EXCEPTION WHEN OTHERS THEN
        SELECT COUNT(*) INTO v_cnt FROM enrollments
        WHERE  student_id = 1020 AND course_id = 115;
        IF SQLCODE = trg_support_pkg.c_err_course_full AND v_cnt = 0 THEN
            DBMS_OUTPUT.PUT_LINE('G10 PASS (insert undone): ' || SQLERRM);
        ELSE
            DBMS_OUTPUT.PUT_LINE('G10 FAIL: ' || SQLERRM);
        END IF;
    END;

    -- G11: capacity below the Active count
    BEGIN
        UPDATE courses SET max_students = 2 WHERE course_id = 115;
        DBMS_OUTPUT.PUT_LINE('G11 FAIL: no error');
    EXCEPTION WHEN OTHERS THEN
        IF SQLCODE = trg_support_pkg.c_err_capacity_too_low THEN
            DBMS_OUTPUT.PUT_LINE('G11 PASS: ' || SQLERRM);
        ELSE
            DBMS_OUTPUT.PUT_LINE('G11 FAIL: ' || SQLERRM);
        END IF;
    END;

    -- G12: score is rounded and the grade derived
    BEGIN
        UPDATE enrollments SET score = 87.3 WHERE enrollment_id = v_g5;
        SELECT score, grade INTO v_score, v_grade
        FROM   enrollments WHERE enrollment_id = v_g5;
        DBMS_OUTPUT.PUT_LINE('G12 '
            || CASE WHEN v_score = 87.5 AND v_grade = 'B' THEN 'PASS' ELSE 'FAIL' END
            || ': score ' || v_score || ', grade ' || v_grade);
    EXCEPTION WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('G12 FAIL: ' || SQLERRM);
    END;

    -- G13: score out of range
    BEGIN
        UPDATE enrollments SET score = 105 WHERE enrollment_id = 5;
        DBMS_OUTPUT.PUT_LINE('G13 FAIL: no error');
    EXCEPTION WHEN OTHERS THEN
        IF SQLCODE = trg_support_pkg.c_err_invalid_score THEN
            DBMS_OUTPUT.PUT_LINE('G13 PASS: ' || SQLERRM);
        ELSE
            DBMS_OUTPUT.PUT_LINE('G13 FAIL: ' || SQLERRM);
        END IF;
    END;

    -- G14: grade changed on its own
    BEGIN
        UPDATE enrollments SET grade = 'A' WHERE enrollment_id = 5;
        DBMS_OUTPUT.PUT_LINE('G14 FAIL: no error');
    EXCEPTION WHEN OTHERS THEN
        IF SQLCODE = trg_support_pkg.c_err_grade_change THEN
            DBMS_OUTPUT.PUT_LINE('G14 PASS: ' || SQLERRM);
        ELSE
            DBMS_OUTPUT.PUT_LINE('G14 FAIL: ' || SQLERRM);
        END IF;
    END;

    -- G15: delete a course that has enrollments
    BEGIN
        DELETE FROM courses WHERE course_id = 101;
        DBMS_OUTPUT.PUT_LINE('G15 FAIL: no error');
    EXCEPTION WHEN OTHERS THEN
        IF SQLCODE = trg_support_pkg.c_err_course_in_use THEN
            DBMS_OUTPUT.PUT_LINE('G15 PASS: ' || SQLERRM);
        ELSE
            DBMS_OUTPUT.PUT_LINE('G15 FAIL: ' || SQLERRM);
        END IF;
    END;

    -- G16: maintenance mode on, delete, then off
    BEGIN
        trg_support_pkg.set_maintenance_mode(TRUE);
        DELETE FROM enrollments WHERE enrollment_id = 75;
        trg_support_pkg.set_maintenance_mode(FALSE);
        DBMS_OUTPUT.PUT_LINE('G16 FAIL: no error');
    EXCEPTION WHEN OTHERS THEN
        trg_support_pkg.set_maintenance_mode(FALSE);
        IF SQLCODE = trg_support_pkg.c_err_maintenance_mode THEN
            DBMS_OUTPUT.PUT_LINE('G16 PASS: ' || SQLERRM);
        ELSE
            DBMS_OUTPUT.PUT_LINE('G16 FAIL: ' || SQLERRM);
        END IF;
    END;

    -- G17: audit rows by action for this run
    BEGIN
        SELECT NVL(SUM(CASE action WHEN 'I' THEN 1 ELSE 0 END), 0),
               NVL(SUM(CASE action WHEN 'U' THEN 1 ELSE 0 END), 0),
               NVL(SUM(CASE action WHEN 'D' THEN 1 ELSE 0 END), 0)
        INTO   v_i, v_u, v_d
        FROM   enrollment_audit
        WHERE  changed_at >= v_start;
        DBMS_OUTPUT.PUT_LINE('G17 '
            || CASE WHEN v_i = 1 AND v_u = 73 AND v_d = 0 THEN 'PASS' ELSE 'FAIL' END
            || ': I = ' || v_i || ', U = ' || v_u || ', D = ' || v_d);
    EXCEPTION WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('G17 FAIL: ' || SQLERRM);
    END;

    -- audit report for this run
    report_pkg.audit_report(v_start);
END;
/

-- G18: rollback and proof
ROLLBACK;

SELECT (SELECT COUNT(*) FROM enrollments)                          AS enrollments,
       (SELECT COUNT(*) FROM students)                             AS students,
       (SELECT max_students FROM courses WHERE course_id = 115)    AS course_115_seats,
       (SELECT COUNT(*) FROM enrollment_audit)                     AS audit_rows
FROM   dual;


-- ============================================
-- 07_trigger_management.sql
-- ============================================
SET SERVEROUTPUT ON SIZE UNLIMITED

-- 1. all triggers
SELECT trigger_name, table_name, trigger_type, triggering_event, status
FROM   user_triggers
ORDER BY table_name, trigger_name;

-- 2. disable the audit trigger and test
--    (ALTER TRIGGER is DDL, so it commits first)
ALTER TRIGGER trg_enrollments_audit DISABLE;

UPDATE enrollments SET score = score WHERE enrollment_id = 1;

SELECT COUNT(*) AS audit_rows_for_enrollment_1
FROM   enrollment_audit
WHERE  enrollment_id = 1;

ROLLBACK;

ALTER TRIGGER trg_enrollments_audit ENABLE;

-- 3. everything VALID and ENABLED
SELECT t.trigger_name, t.status AS enabled_status, o.status AS valid_status
FROM   user_triggers t
JOIN   user_objects o ON o.object_name = t.trigger_name
                     AND o.object_type = 'TRIGGER'
ORDER BY t.trigger_name;

SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name IN ('TRG_SUPPORT_PKG', 'REPORT_PKG')
ORDER BY object_name, object_type;

-- 4. Phase 0 baseline queries again
SELECT *
FROM (SELECT e.enrollment_id,
             s.first_name || ' ' || s.last_name AS student_name,
             c.course_code,
             e.score,
             e.grade AS stored_grade,
             CASE WHEN e.score >= 90 THEN 'A'
                  WHEN e.score >= 80 THEN 'B'
                  WHEN e.score >= 70 THEN 'C'
                  WHEN e.score >= 60 THEN 'D'
                  ELSE 'F'
             END AS correct_grade
      FROM   enrollments e
      JOIN   students s ON s.student_id = e.student_id
      JOIN   courses  c ON c.course_id  = e.course_id
      WHERE  e.score IS NOT NULL)
WHERE NVL(stored_grade, '?') <> correct_grade
ORDER BY enrollment_id;

SELECT c.course_code,
       c.max_students,
       COUNT(*) AS active_enrollments
FROM   courses c
JOIN   enrollments e ON e.course_id = c.course_id
                    AND e.status = 'Active'
GROUP BY c.course_id, c.course_code, c.max_students
HAVING COUNT(*) > c.max_students;

SELECT student_id, first_name, last_name, email
FROM   students
WHERE  email      <> LOWER(email)
   OR  first_name <> INITCAP(first_name)
   OR  last_name  <> INITCAP(last_name)
ORDER BY student_id;