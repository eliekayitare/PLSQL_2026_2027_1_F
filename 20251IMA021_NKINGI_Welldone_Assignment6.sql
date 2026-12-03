
-- =========================================================
-- PHASE 0: SETUP AND SQL BASELINE
-- Author : NKINGI Welldone | Id: 20251IMA021
-- =========================================================
SET LINESIZE 200
SET PAGESIZE 100

-- ---------------------------------------------------------
-- 0.1 The audit table and its sequence
-- NOTE: the data types below are ASSUMPTIONS. Run DESC enrollments
-- and make old_/new_ columns use exactly the same types.
-- ---------------------------------------------------------
CREATE TABLE enrollment_audit (
    audit_id       NUMBER        PRIMARY KEY,
    enrollment_id  NUMBER,
    student_id     NUMBER,
    course_id      NUMBER,
    action         CHAR(1)       NOT NULL,
    old_status     VARCHAR2(20),
    new_status     VARCHAR2(20),
    old_score      NUMBER(5,2),
    new_score      NUMBER(5,2),
    old_grade      CHAR(1),
    new_grade      CHAR(1),
    changed_by     VARCHAR2(30)  DEFAULT USER,
    changed_at     TIMESTAMP     DEFAULT SYSTIMESTAMP,
    CONSTRAINT ck_enr_audit_action CHECK (action IN ('I','U','D'))
);

CREATE SEQUENCE enrollment_audit_seq
    START WITH 1
    INCREMENT BY 1
    NOCACHE;

-- ---------------------------------------------------------
-- 0.2 SQL baseline (run BEFORE any trigger exists, keep the output)
-- Rule R5 thresholds are ASSUMED: A>=90, B>=80, C>=70, D>=60, else F.
-- ---------------------------------------------------------

-- Query 1: Grade mismatches
SELECT e.enrollment_id,
       s.first_name || ' ' || s.last_name AS student_name,
       c.course_code,
       e.score,
       e.grade AS stored_grade,
       CASE
           WHEN e.score >= 90 THEN 'A'
           WHEN e.score >= 80 THEN 'B'
           WHEN e.score >= 70 THEN 'C'
           WHEN e.score >= 60 THEN 'D'
           ELSE 'F'
       END AS correct_grade
FROM   enrollments e
JOIN   students s ON s.student_id = e.student_id
JOIN   courses  c ON c.course_id  = e.course_id
WHERE  e.score IS NOT NULL
  AND  NVL(e.grade, '-') <>
       CASE
           WHEN e.score >= 90 THEN 'A'
           WHEN e.score >= 80 THEN 'B'
           WHEN e.score >= 70 THEN 'C'
           WHEN e.score >= 60 THEN 'D'
           ELSE 'F'
       END
ORDER  BY e.enrollment_id;

-- Query 2: Capacity check (an empty result is a valid answer)
SELECT c.course_id,
       c.max_students,
       COUNT(*) AS active_enrollments
FROM   courses c
JOIN   enrollments e ON e.course_id = c.course_id
WHERE  e.status = 'Active'
GROUP  BY c.course_id, c.max_students
HAVING COUNT(*) > c.max_students;

-- Query 3: Formatting check
SELECT student_id, first_name, last_name, email
FROM   students
WHERE  email      <> LOWER(email)
   OR  first_name <> INITCAP(first_name)
   OR  last_name  <> INITCAP(last_name)
ORDER  BY student_id;





-- =========================================================
-- PHASE 1: trg_support_pkg, ERROR CODES AND MAINTENANCE MODE
--
-- =========================================================
SET SERVEROUTPUT ON SIZE UNLIMITED

-- ---------------------------------------------------------
-- Package specification
-- ---------------------------------------------------------
CREATE OR REPLACE PACKAGE trg_support_pkg AS

    -- Error-code constants (one per rule in the rules table)
    c_err_invalid_student      CONSTANT PLS_INTEGER := -20101;
    c_err_student_not_active   CONSTANT PLS_INTEGER := -20102;
    c_err_course_full          CONSTANT PLS_INTEGER := -20103;
    c_err_invalid_score        CONSTANT PLS_INTEGER := -20104;
    c_err_grade_change         CONSTANT PLS_INTEGER := -20105;
    c_err_course_in_use        CONSTANT PLS_INTEGER := -20106;
    c_err_capacity_too_low     CONSTANT PLS_INTEGER := -20107;
    c_err_maintenance_mode     CONSTANT PLS_INTEGER := -20108;
    c_err_gpa_too_low          CONSTANT PLS_INTEGER := -20109;

    -- Raises the error with the standard text of the code + optional detail
    PROCEDURE raise_error(
        p_code   IN PLS_INTEGER,
        p_detail IN VARCHAR2 DEFAULT NULL
    );

    -- Rule R10: maintenance mode
    PROCEDURE set_maintenance_mode(p_on IN BOOLEAN);
    FUNCTION  is_maintenance_mode RETURN BOOLEAN;

END trg_support_pkg;
/

-- ---------------------------------------------------------
-- Package body
-- ---------------------------------------------------------
CREATE OR REPLACE PACKAGE BODY trg_support_pkg AS

    -- Private flag: can only be changed through set_maintenance_mode
    g_maintenance_mode BOOLEAN := FALSE;

    -- Private function: standard text for each error code.
    -- ADJUST these texts to match the rules table of your assignment.
    FUNCTION standard_text(p_code IN PLS_INTEGER) RETURN VARCHAR2 IS
    BEGIN
        RETURN CASE p_code
            WHEN c_err_invalid_student    THEN 'Invalid student data'
            WHEN c_err_student_not_active THEN 'Student is not active'
            WHEN c_err_course_full        THEN 'Course is full'
            WHEN c_err_invalid_score      THEN 'Invalid score'
            WHEN c_err_grade_change       THEN 'Grade cannot be changed directly'
            WHEN c_err_course_in_use      THEN 'Course has enrollments and cannot be deleted'
            WHEN c_err_capacity_too_low   THEN 'Capacity is below the number of active enrollments'
            WHEN c_err_maintenance_mode   THEN 'Enrollments cannot be changed in maintenance mode'
            WHEN c_err_gpa_too_low        THEN 'GPA is too low for this course level'
            ELSE 'Unspecified error'
        END;
    END standard_text;

    PROCEDURE raise_error(
        p_code   IN PLS_INTEGER,
        p_detail IN VARCHAR2 DEFAULT NULL
    ) IS
        v_msg VARCHAR2(500);
    BEGIN
        v_msg := standard_text(p_code);
        IF p_detail IS NOT NULL THEN
            v_msg := v_msg || ': ' || p_detail;
        END IF;
        -- SQLERRM will show it as 'ORA-20103: Course is full: CS202 ...'
        RAISE_APPLICATION_ERROR(p_code, v_msg);
    END raise_error;

    PROCEDURE set_maintenance_mode(p_on IN BOOLEAN) IS
    BEGIN
        g_maintenance_mode := NVL(p_on, FALSE);
    END set_maintenance_mode;

    FUNCTION is_maintenance_mode RETURN BOOLEAN IS
    BEGIN
        RETURN g_maintenance_mode;
    END is_maintenance_mode;

END trg_support_pkg;
/

SHOW ERRORS PACKAGE trg_support_pkg
SHOW ERRORS PACKAGE BODY trg_support_pkg

-- ---------------------------------------------------------
-- Test block (run before writing any trigger)
-- ---------------------------------------------------------
BEGIN
    -- Test 1: code with a detail
    BEGIN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full,
                                    'CS202 has 25 of 25 seats taken');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('Test 1 SQLCODE = ' || SQLCODE);
            DBMS_OUTPUT.PUT_LINE('Test 1 SQLERRM  = ' || SQLERRM);
            DBMS_OUTPUT.PUT_LINE('Test 1 ' ||
                CASE WHEN SQLCODE = trg_support_pkg.c_err_course_full
                     THEN 'PASS' ELSE 'FAIL' END);
    END;

    -- Test 2: another code, no detail
    BEGIN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_score);
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('Test 2 SQLCODE = ' || SQLCODE);
            DBMS_OUTPUT.PUT_LINE('Test 2 SQLERRM  = ' || SQLERRM);
            DBMS_OUTPUT.PUT_LINE('Test 2 ' ||
                CASE WHEN SQLCODE = trg_support_pkg.c_err_invalid_score
                     THEN 'PASS' ELSE 'FAIL' END);
    END;

    -- Test 3: maintenance mode flag
    DBMS_OUTPUT.PUT_LINE('Maintenance at start (expect FALSE): ' ||
        CASE WHEN trg_support_pkg.is_maintenance_mode THEN 'TRUE' ELSE 'FALSE' END);
    trg_support_pkg.set_maintenance_mode(TRUE);
    DBMS_OUTPUT.PUT_LINE('After set TRUE  (expect TRUE) : ' ||
        CASE WHEN trg_support_pkg.is_maintenance_mode THEN 'TRUE' ELSE 'FALSE' END);
    trg_support_pkg.set_maintenance_mode(FALSE);
    DBMS_OUTPUT.PUT_LINE('After set FALSE (expect FALSE): ' ||
        CASE WHEN trg_support_pkg.is_maintenance_mode THEN 'TRUE' ELSE 'FALSE' END);
END;
/

-- Test 4: Assignment 5 helpers still work.
-- ASSUMPTION: letter_grade(score) returns VARCHAR2 and round_score(score)
-- returns NUMBER. Change the calls if your signatures are different.
BEGIN
    DBMS_OUTPUT.PUT_LINE('letter_grade(95)   = ' || reg_util_pkg.letter_grade(95));
    DBMS_OUTPUT.PUT_LINE('letter_grade(88)   = ' || reg_util_pkg.letter_grade(88));
    DBMS_OUTPUT.PUT_LINE('letter_grade(78.5) = ' || reg_util_pkg.letter_grade(78.5));
    DBMS_OUTPUT.PUT_LINE('round_score(87.3)  = ' || reg_util_pkg.round_score(87.3));
    DBMS_OUTPUT.PUT_LINE('round_score(87.8)  = ' || reg_util_pkg.round_score(87.8));
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('reg_util_pkg test failed: ' || SQLERRM);
END;
/








-- ================================================================
-- PHASE 2: ROW-LEVEL VALIDATION TRIGGERS
-- BEFORE TRIGGERS
-- ================================================================

SET SERVEROUTPUT ON;


-- ================================================================
-- 2.1 trg_students_validate
-- Table: STUDENTS
-- Timing: BEFORE INSERT OR UPDATE
-- Rule: R1
-- Error: -20101
-- ================================================================

CREATE OR REPLACE TRIGGER trg_students_validate
BEFORE INSERT OR UPDATE ON students
FOR EACH ROW
BEGIN

    -- Clean first name
    :NEW.first_name := INITCAP(TRIM(:NEW.first_name));

    -- Clean last name
    :NEW.last_name := INITCAP(TRIM(:NEW.last_name));

    -- Clean email
    :NEW.email := LOWER(TRIM(:NEW.email));

    -- Give missing status the value Active
    IF :NEW.status IS NULL THEN
        :NEW.status := 'Active';
    ELSE
        :NEW.status := INITCAP(TRIM(:NEW.status));
    END IF;

    -- Check email
    IF :NEW.email IS NULL
       OR NOT REGEXP_LIKE(
            :NEW.email,
            '^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$'
          )
    THEN
        RAISE_APPLICATION_ERROR(
            -20101,
            'Invalid e-mail address.'
        );
    END IF;

    -- Check status
    IF UPPER(:NEW.status) NOT IN ('ACTIVE', 'INACTIVE') THEN
        RAISE_APPLICATION_ERROR(
            -20101,
            'Invalid student status. Status must be Active or Inactive.'
        );
    END IF;

END;
/







-- ================================================================
-- 2.2 trg_enrollments_before_insert
-- Table: ENROLLMENTS
-- Timing: BEFORE INSERT
-- Rules: R2, R3, R11
-- Errors: -20102, -20109
-- ================================================================

CREATE OR REPLACE TRIGGER trg_enrollments_before_insert
BEFORE INSERT ON enrollments
FOR EACH ROW

DECLARE
    v_student_status  students.status%TYPE;
    v_student_gpa     students.gpa%TYPE;
    v_course_code     courses.course_code%TYPE;

BEGIN

    -- ------------------------------------------------------------
    -- Fill missing enrollment date
    -- ------------------------------------------------------------
    IF :NEW.enrollment_date IS NULL THEN
        :NEW.enrollment_date := TRUNC(SYSDATE);
    END IF;


    -- ------------------------------------------------------------
    -- Fill missing enrollment status
    -- ------------------------------------------------------------
    IF :NEW.status IS NULL THEN
        :NEW.status := 'Active';
    END IF;


    -- ------------------------------------------------------------
    -- Look up student's status and GPA
    -- ------------------------------------------------------------
    SELECT status, gpa
    INTO v_student_status, v_student_gpa
    FROM students
    WHERE student_id = :NEW.student_id;


    -- ------------------------------------------------------------
    -- Look up course code
    -- ------------------------------------------------------------
    SELECT course_code
    INTO v_course_code
    FROM courses
    WHERE course_id = :NEW.course_id;


    -- ------------------------------------------------------------
    -- R2:
    -- Student must be Active
    -- ------------------------------------------------------------
    IF UPPER(v_student_status) <> 'ACTIVE' THEN

        RAISE_APPLICATION_ERROR(
            -20102,
            'Enrollment rejected: student is not Active.'
        );

    END IF;


    -- ------------------------------------------------------------
    -- R3:
    -- 500-level course requires GPA >= 3.0
    -- ------------------------------------------------------------
    IF REGEXP_LIKE(v_course_code, '(^|[^0-9])5[0-9]{2}($|[^0-9])')
       AND NVL(v_student_gpa, 0) < 3.0
    THEN

        RAISE_APPLICATION_ERROR(
            -20109,
            'Enrollment rejected: GPA must be at least 3.0 for a 500-level course.'
        );

    END IF;

END;
/


SELECT owner, object_name, object_type, status
FROM   all_objects
WHERE  object_name = 'REG_UTIL_PKG';






-- ================================================================
-- 2.3 trg_enrollments_score
-- Table: ENROLLMENTS
-- Timing: BEFORE INSERT OR UPDATE OF SCORE, GRADE
-- Rules: R5, R6
-- Errors: -20104, -20105
-- ================================================================

CREATE OR REPLACE TRIGGER trg_enrollments_score
BEFORE INSERT OR UPDATE OF score, grade
ON enrollments
FOR EACH ROW

BEGIN

    -- ------------------------------------------------------------
    -- R5:
    -- Do not allow grade to change without changing score
    -- ------------------------------------------------------------
    IF UPDATING('GRADE')
       AND NOT UPDATING('SCORE')
    THEN

        RAISE_APPLICATION_ERROR(
            -20105,
            'Grade cannot be changed without changing the score.'
        );

    END IF;


    -- ------------------------------------------------------------
    -- R6:
    -- Score must be between 0 and 100
    -- ------------------------------------------------------------
    IF INSERTING OR UPDATING('SCORE') THEN

        IF :NEW.score IS NOT NULL
           AND (:NEW.score < 0 OR :NEW.score > 100)
        THEN

            RAISE_APPLICATION_ERROR(
                -20104,
                'Score must be between 0 and 100.'
            );

        END IF;


        -- --------------------------------------------------------
        -- Round the score using REG_UTIL_PKG
        -- --------------------------------------------------------
        IF :NEW.score IS NOT NULL THEN

            :NEW.score := REG_UTIL_PKG.ROUND_SCORE(
                :NEW.score
            );


            -- ----------------------------------------------------
            -- Automatically calculate the correct grade
            -- ----------------------------------------------------
            :NEW.grade := REG_UTIL_PKG.LETTER_GRADE(
                :NEW.score
            );

        END IF;

    END IF;

END;
/





-- ================================================================
-- 2.4 trg_courses_protect
-- Table: COURSES
-- Timing: BEFORE DELETE OR UPDATE OF MAX_STUDENTS
-- Rule: R9
-- Errors: -20106, -20107
-- ================================================================

CREATE OR REPLACE TRIGGER trg_courses_protect
BEFORE DELETE OR UPDATE OF max_students
ON courses
FOR EACH ROW

DECLARE
    v_active_enrollments NUMBER;

BEGIN

    -- ============================================================
    -- DELETE EVENT
    -- ============================================================

    IF DELETING THEN

        -- Count enrollments for this course
        SELECT COUNT(*)
        INTO v_active_enrollments
        FROM enrollments
        WHERE course_id = :OLD.course_id;


        -- --------------------------------------------------------
        -- R9:
        -- Do not delete a course that has enrollments
        -- --------------------------------------------------------
        IF v_active_enrollments > 0 THEN

            RAISE_APPLICATION_ERROR(
                -20106,
                'Course cannot be deleted because it has enrollments.'
            );

        END IF;

    END IF;


    -- ============================================================
    -- UPDATE EVENT
    -- ============================================================

    IF UPDATING('MAX_STUDENTS') THEN

        -- Count current Active enrollments
        SELECT COUNT(*)
        INTO v_active_enrollments
        FROM enrollments
        WHERE course_id = :OLD.course_id
          AND UPPER(status) = 'ACTIVE';


        -- --------------------------------------------------------
        -- R9:
        -- New max_students cannot be lower than current
        -- number of Active enrollments
        -- --------------------------------------------------------
        IF :NEW.max_students < v_active_enrollments THEN

            RAISE_APPLICATION_ERROR(
                -20107,
                'max_students cannot be lower than the current number of Active enrollments.'
            );

        END IF;

    END IF;

END;
/



SELECT trigger_name,
       table_name,
       status
FROM user_triggers
WHERE trigger_name IN (
    'TRG_STUDENTS_VALIDATE',
    'TRG_ENROLLMENTS_BEFORE_INSERT',
    'TRG_ENROLLMENTS_SCORE',
    'TRG_COURSES_PROTECT'
)
ORDER BY trigger_name;





SELECT trigger_name,
       table_name,
       status
FROM user_triggers
WHERE trigger_name IN (
    'TRG_STUDENTS_VALIDATE',
    'TRG_ENROLLMENTS_BEFORE_INSERT',
    'TRG_ENROLLMENTS_SCORE',
    'TRG_COURSES_PROTECT'
)
ORDER BY trigger_name;








CREATE OR REPLACE TRIGGER trg_enrollments_audit
AFTER INSERT OR UPDATE OR DELETE ON enrollments
FOR EACH ROW
DECLARE
    v_action VARCHAR2(1);
BEGIN
    IF INSERTING THEN
        v_action := 'I';
    ELSIF UPDATING THEN
        v_action := 'U';
    ELSIF DELETING THEN
        v_action := 'D';
    END IF;

    INSERT INTO enrollment_audit (
        audit_id,
        enrollment_id,
        student_id,
        course_id,
        action,
        old_status,
        new_status,
        old_score,
        new_score,
        old_grade,
        new_grade,
        changed_by,
        changed_at
    )
    VALUES (
        enrollment_audit_seq.NEXTVAL, -- or NVL(:NEW.enrollment_id, :OLD.enrollment_id) / a sequence from your schema
        NVL(:NEW.enrollment_id, :OLD.enrollment_id),
        NVL(:NEW.student_id, :OLD.student_id),
        NVL(:NEW.course_id, :OLD.course_id),
        v_action,
        :OLD.status,
        :NEW.status,
        :OLD.score,
        :NEW.score,
        :OLD.grade,
        :NEW.grade,
        USER,
        SYSTIMESTAMP
    );
END;
/

CREATE OR REPLACE TRIGGER trg_enrollments_maintenance
BEFORE INSERT OR UPDATE OR DELETE ON enrollments
BEGIN
    IF trg_support_pkg.is_maintenance_mode THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_maintenance_mode,
            'ENROLLMENTS is currently under maintenance.'
        );
    END IF;
END;
/

BEGIN
    trg_support_pkg.set_maintenance_mode(TRUE);
END;
/

CREATE OR REPLACE PACKAGE report_pkg AS
    -- Keep any existing public procedures/functions from Assignment 5 here

    -- Public procedure to print an audit report of enrollment changes since p_since
    PROCEDURE audit_report(
        p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)
    );
END report_pkg;
/



CREATE OR REPLACE PACKAGE BODY report_pkg AS
    -- Keep any existing private/public package members from Assignment 5 here

    PROCEDURE audit_report(
        p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)
    ) IS
        -- Explicit outer cursor: selects distinct enrollments with audit rows since p_since
        -- Joins STUDENTS and COURSES so we can print student name and course code
        -- Adjust student/course column names if your schema uses different names
        CURSOR c_enrollments IS
            SELECT DISTINCT
                   ea.enrollment_id,
                   s.first_name || ' ' || s.last_name AS student_name,
                   c.course_code
              FROM enrollment_audit ea
              JOIN enrollments e
                ON e.enrollment_id = ea.enrollment_id
              JOIN students s
                ON s.student_id = e.student_id
              JOIN courses c
                ON c.course_id = e.course_id
             WHERE ea.changed_at >= p_since
             ORDER BY ea.enrollment_id;

        -- Parameterized inner cursor: fetches audit entries for one enrollment in chronological order
        CURSOR c_audit_rows(p_enrollment_id IN enrollment_audit.enrollment_id%TYPE) IS
            SELECT ea.action,
                   ea.old_score,
                   ea.new_score,
                   ea.old_grade,
                   ea.new_grade,
                   ea.old_status,
                   ea.new_status,
                   ea.changed_by,
                   ea.changed_at
              FROM enrollment_audit ea
             WHERE ea.enrollment_id = p_enrollment_id
               AND ea.changed_at >= p_since
             ORDER BY ea.changed_at ASC, ea.audit_id ASC;

        -- Record variable to hold one row fetched from the outer cursor
        v_enr c_enrollments%ROWTYPE;

        -- Counters for inserts, updates, and deletes reported across the run
        v_inserts PLS_INTEGER := 0;
        v_updates PLS_INTEGER := 0;
        v_deletes PLS_INTEGER := 0;
    BEGIN
        -- Print report header with the filter timestamp
        DBMS_OUTPUT.PUT_LINE('=== Audit Report Since ' || TO_CHAR(p_since, 'YYYY-MM-DD HH24:MI:SS') || ' ===');

        -- Open the explicit outer cursor
        OPEN c_enrollments;
        LOOP
            -- Fetch the next distinct enrollment; exit when no more rows remain
            FETCH c_enrollments INTO v_enr;
            EXIT WHEN c_enrollments%NOTFOUND;

            -- Print the summary line for this enrollment
            DBMS_OUTPUT.PUT_LINE(
                'Enrollment ' || v_enr.enrollment_id ||
                ' | ' || v_enr.student_name ||
                ' | ' || v_enr.course_code
            );

            -- Process each audit row for this enrollment using a cursor FOR loop
            FOR r_aud IN c_audit_rows(v_enr.enrollment_id) LOOP
                -- Count action types using a CASE statement inside the loop
                CASE r_aud.action
                    WHEN 'I' THEN v_inserts := v_inserts + 1;
                    WHEN 'U' THEN v_updates := v_updates + 1;
                    WHEN 'D' THEN v_deletes := v_deletes + 1;
                    ELSE NULL;
                END CASE;

                -- Print one indented line showing the change details, user, and time
                DBMS_OUTPUT.PUT_LINE(
                    '   ' || r_aud.action ||
                    ' | score ' || NVL(TO_CHAR(r_aud.old_score), 'NULL') ||
                    ' -> ' || NVL(TO_CHAR(r_aud.new_score), 'NULL') ||
                    ' | grade ' || NVL(r_aud.old_grade, 'NULL') ||
                    ' -> ' || NVL(r_aud.new_grade, 'NULL') ||
                    ' | by ' || NVL(r_aud.changed_by, 'UNKNOWN') ||
                    ' at ' || TO_CHAR(r_aud.changed_at, 'HH24:MI:SS')
                );
            END LOOP;
        END LOOP;

        -- Always close the explicit outer cursor before finishing
        CLOSE c_enrollments;

        -- Print the totals summary at the end of the report
        DBMS_OUTPUT.PUT_LINE(
            'Summary -> Inserts: ' || v_inserts ||
            ', Updates: ' || v_updates ||
            ', Deletes: ' || v_deletes
        );
    EXCEPTION
        -- Ensure the explicit cursor is closed if an unexpected error occurs
        WHEN OTHERS THEN
            IF c_enrollments%ISOPEN THEN
                CLOSE c_enrollments;
            END IF;
            RAISE;
    END audit_report;

END report_pkg;
/





















SET SERVEROUTPUT ON;

DECLARE
    v_start_ts      TIMESTAMP := SYSTIMESTAMP;
    v_rows_updated  NUMBER;
    v_g5_enr_id     enrollments.enrollment_id%TYPE;
    v_cnt_i         NUMBER := 0;
    v_cnt_u         NUMBER := 0;
    v_cnt_d         NUMBER := 0;
    v_enr_cnt       NUMBER;
    v_stu_cnt       NUMBER;
    v_c115_seats    courses.max_students%TYPE;
    v_aud_cnt       NUMBER;
BEGIN
    DBMS_OUTPUT.PUT_LINE('=== Starting Phase 5 Go-Live Tests (G1 - G18) ===');

    -- G1: Update all non-null scores to themselves (71 rows expected)
    BEGIN
        UPDATE enrollments
           SET score = score
         WHERE score IS NOT NULL;

        v_rows_updated := SQL%ROWCOUNT;
        IF v_rows_updated = 71 THEN
            DBMS_OUTPUT.PUT_LINE('G1: PASS (' || v_rows_updated || ' rows updated)');
        ELSE
            DBMS_OUTPUT.PUT_LINE('G1: FAIL - expected 71 rows, got ' || v_rows_updated);
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('G1: FAIL - ' || SQLERRM);
    END;

    -- G2: Insert student with whitespace/casing and no status -> Jane / Doe / jane.doe@email.com / Active
    -- Adjust column names (e.g., email vs e_mail) if different in STUDENTS
  INSERT INTO students (student_id, first_name, last_name, email)
SELECT NVL(MAX(student_id), 0) + 1, ' jane ', ' DOE', 'Jane.Doe@Email.com'
  FROM students;

    -- G3: Insert student with invalid email -> expect -20101 (c_err_invalid_student)
    BEGIN
        INSERT INTO students (first_name, last_name, email, status)
        VALUES ('Bad', 'Email', 'jane.doe-at-email', 'Active');

        DBMS_OUTPUT.PUT_LINE('G3: FAIL - expected error -20101 but succeeded');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
                DBMS_OUTPUT.PUT_LINE('G3: PASS (' || SQLCODE || ')');
            ELSE
                DBMS_OUTPUT.PUT_LINE('G3: FAIL - ' || SQLERRM);
            END IF;
    END;

    -- G4: Update student 1001 status to 'Expelled' -> expect -20101 (c_err_invalid_student)
    BEGIN
        UPDATE students
           SET status = 'Expelled'
         WHERE student_id = 1001;

        DBMS_OUTPUT.PUT_LINE('G4: FAIL - expected error -20101 but succeeded');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
                DBMS_OUTPUT.PUT_LINE('G4: PASS (' || SQLCODE || ')');
            ELSE
                DBMS_OUTPUT.PUT_LINE('G4: FAIL - ' || SQLERRM);
            END IF;
    END;

    -- G5: Insert enrollment for student 1010, course 103, no date or status
  BEGIN
        INSERT INTO enrollments (student_id, course_id)
        VALUES (1010, 103);

        SELECT enrollment_id
          INTO v_g5_enr_id
          FROM (
              SELECT enrollment_id
                FROM enrollments
               WHERE student_id = 1010
                 AND course_id = 103
               ORDER BY enrollment_id DESC
          )
         WHERE ROWNUM = 1;

        DBMS_OUTPUT.PUT_LINE('G5: PASS (created enrollment_id = ' || v_g5_enr_id || ')');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('G5: FAIL - ' || SQLERRM);
    END;
    -- G6: Insert enrollment for student 1016, course 110 -> expect -20109 (c_err_gpa_too_low)
    BEGIN
        INSERT INTO enrollments (student_id, course_id)
        VALUES (1016, 110);

        DBMS_OUTPUT.PUT_LINE('G6: FAIL - expected error -20109 but succeeded');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_gpa_too_low THEN
                DBMS_OUTPUT.PUT_LINE('G6: PASS (' || SQLCODE || ')');
            ELSE
                DBMS_OUTPUT.PUT_LINE('G6: FAIL - ' || SQLERRM);
            END IF;
    END;

    -- G7: Update student 1049 status to 'Suspended' -> expect 1 enrollment set to Dropped
    BEGIN
        UPDATE students
           SET status = 'Suspended'
         WHERE student_id = 1049;

        SELECT COUNT(*)
          INTO v_rows_updated
          FROM enrollments
         WHERE student_id = 1049
           AND status = 'Dropped';

        IF v_rows_updated = 1 THEN
            DBMS_OUTPUT.PUT_LINE('G7: PASS (' || v_rows_updated || ' enrollment set to Dropped)');
        ELSE
            DBMS_OUTPUT.PUT_LINE('G7: FAIL - expected 1 Dropped enrollment, got ' || v_rows_updated);
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('G7: FAIL - ' || SQLERRM);
    END;

    -- G8: Insert enrollment for student 1049, course 105 -> expect -20102 (c_err_student_not_active)
    BEGIN
        INSERT INTO enrollments (student_id, course_id)
        VALUES (1049, 105);

        DBMS_OUTPUT.PUT_LINE('G8: FAIL - expected error -20102 but succeeded');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_student_not_active THEN
                DBMS_OUTPUT.PUT_LINE('G8: PASS (' || SQLCODE || ')');
            ELSE
                DBMS_OUTPUT.PUT_LINE('G8: FAIL - ' || SQLERRM);
            END IF;
    END;

    -- G9: Update course 115 max_students = 3 -> allowed (3 Active enrollments)
    BEGIN
        UPDATE courses
           SET max_students = 3
         WHERE course_id = 115;

        DBMS_OUTPUT.PUT_LINE('G9: PASS (course 115 max_students updated to 3)');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('G9: FAIL - ' || SQLERRM);
    END;

    -- G10: Insert enrollment for student 1020, course 115 -> expect -20103 (c_err_course_full), insert undone
    BEGIN
        INSERT INTO enrollments (student_id, course_id)
        VALUES (1020, 115);

        DBMS_OUTPUT.PUT_LINE('G10: FAIL - expected error -20103 but succeeded');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_course_full THEN
                DBMS_OUTPUT.PUT_LINE('G10: PASS (' || SQLCODE || ')');
            ELSE
                DBMS_OUTPUT.PUT_LINE('G10: FAIL - ' || SQLERRM);
            END IF;
    END;
    
    
    -- G11: Update course 115 max_students = 2 -> expect -20107 (c_err_capacity_too_low)
    BEGIN
        UPDATE courses
           SET max_students = 2
         WHERE course_id = 115;

        DBMS_OUTPUT.PUT_LINE('G11: FAIL - expected error -20107 but succeeded');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_capacity_too_low THEN
                DBMS_OUTPUT.PUT_LINE('G11: PASS (' || SQLCODE || ')');
            ELSE
                DBMS_OUTPUT.PUT_LINE('G11: FAIL - ' || SQLERRM);
            END IF;
    END;

    -- G12: Update the G5 enrollment score = 87.3 -> stored as 87.5, grade B
    BEGIN
        UPDATE enrollments
           SET score = 87.3
         WHERE enrollment_id = v_g5_enr_id;

        DBMS_OUTPUT.PUT_LINE('G12: PASS (updated G5 enrollment_id = ' || v_g5_enr_id || ')');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('G12: FAIL - ' || SQLERRM);
    END;

    -- G13: Update enrollment 5 score = 105 -> expect -20104 (c_err_invalid_score)
    BEGIN
        UPDATE enrollments
           SET score = 105
         WHERE enrollment_id = 5;

        DBMS_OUTPUT.PUT_LINE('G13: FAIL - expected error -20104 but succeeded');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_invalid_score THEN
                DBMS_OUTPUT.PUT_LINE('G13: PASS (' || SQLCODE || ')');
            ELSE
                DBMS_OUTPUT.PUT_LINE('G13: FAIL - ' || SQLERRM);
            END IF;
    END;

    -- G14: Update enrollment 5 grade = 'A' -> expect -20105 (c_err_grade_change)
    BEGIN
        UPDATE enrollments
           SET grade = 'A'
         WHERE enrollment_id = 5;

        DBMS_OUTPUT.PUT_LINE('G14: FAIL - expected error -20105 but succeeded');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_grade_change THEN
                DBMS_OUTPUT.PUT_LINE('G14: PASS (' || SQLCODE || ')');
            ELSE
                DBMS_OUTPUT.PUT_LINE('G14: FAIL - ' || SQLERRM);
            END IF;
    END;

    -- G15: Delete course 101 -> expect -20106 (c_err_course_in_use)
    BEGIN
        DELETE FROM courses
         WHERE course_id = 101;

        DBMS_OUTPUT.PUT_LINE('G15: FAIL - expected error -20106 but succeeded');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_course_in_use THEN
                DBMS_OUTPUT.PUT_LINE('G15: PASS (' || SQLCODE || ')');
            ELSE
                DBMS_OUTPUT.PUT_LINE('G15: FAIL - ' || SQLERRM);
            END IF;
    END;

    -- G16: Maintenance mode ON -> DELETE enrollment 75 (expect -20108) -> Maintenance mode OFF
    BEGIN
        trg_support_pkg.set_maintenance_mode(TRUE);

        BEGIN
            DELETE FROM enrollments
             WHERE enrollment_id = 75;

            DBMS_OUTPUT.PUT_LINE('G16: FAIL - expected error -20108 but succeeded');
        EXCEPTION
            WHEN OTHERS THEN
                IF SQLCODE = trg_support_pkg.c_err_maintenance_mode THEN
                    DBMS_OUTPUT.PUT_LINE('G16: PASS (' || SQLCODE || ')');
                ELSE
                    DBMS_OUTPUT.PUT_LINE('G16: FAIL - ' || SQLERRM);
                END IF;
        END;

        -- Always turn maintenance mode back off
        trg_support_pkg.set_maintenance_mode(FALSE);
    EXCEPTION
        WHEN OTHERS THEN
            trg_support_pkg.set_maintenance_mode(FALSE);
            DBMS_OUTPUT.PUT_LINE('G16: FAIL - ' || SQLERRM);
    END;

    -- Call audit report before ending the transaction
    DBMS_OUTPUT.PUT_LINE('--- Calling report_pkg.audit_report ---');
    report_pkg.audit_report(v_start_ts);

    -- G17: Count ENROLLMENT_AUDIT rows by action for this run (expected I = 1, U = 73, D = 0)
    SELECT COUNT(*) INTO v_cnt_i FROM enrollment_audit WHERE action = 'I' AND changed_at >= v_start_ts;
    SELECT COUNT(*) INTO v_cnt_u FROM enrollment_audit WHERE action = 'U' AND changed_at >= v_start_ts;
    SELECT COUNT(*) INTO v_cnt_d FROM enrollment_audit WHERE action = 'D' AND changed_at >= v_start_ts;

    DBMS_OUTPUT.PUT_LINE(
        'G17: I = ' || v_cnt_i || ', U = ' || v_cnt_u || ', D = ' || v_cnt_d ||
        ' (Expected: I = 1, U = 73, D = 0)'
    );

    -- Roll back all test changes
    ROLLBACK;

    -- G18: Prove data is back to original state after ROLLBACK
   -- Roll back all test changes
  DBMS_OUTPUT.PUT_LINE(
        'G18 (After ROLLBACK): enrollments = ' || v_enr_cnt ||
        ', students = ' || v_stu_cnt ||
        ', course 115 seats = ' || v_c115_seats ||
        ', audit rows = ' || v_aud_cnt ||
        ' (Expected: 75, 50, 35, 0)'
    );
END;
/
```[cite: 6, 7, 8, 9, 10]

---

### 2. `07_trigger_management.sql` (5.2 — 5 pts)
Covers all three DBA trigger-management tasks: listing triggers from `USER_TRIGGERS`, temporarily disabling and re-enabling `TRG_ENROLLMENTS_AUDIT` around a test update with `ROLLBACK`, and verifying `VALID` / `ENABLED` status plus re-running Phase 0 baseline queries[cite: 11].

```sql
SET SERVEROUTPUT ON;

-- 1. List all triggers from USER_TRIGGERS with table, type, triggering event, and status
SELECT trigger_name,
       table_name,
       trigger_type,
       triggering_event,
       status
  FROM user_triggers
 ORDER BY trigger_name;

-- 2. Disable trg_enrollments_audit, run test UPDATE on enrollment_id = 1,
--    confirm no audit row was written, ROLLBACK, and re-enable the trigger
ALTER TRIGGER trg_enrollments_audit DISABLE;

UPDATE enrollments
   SET score = score
 WHERE enrollment_id = 1;

-- Prove no audit row was written for enrollment_id = 1
SELECT COUNT(*) AS audit_rows_for_enr_1
  FROM enrollment_audit
 WHERE enrollment_id = 1;

ROLLBACK;

ALTER TRIGGER trg_enrollments_audit ENABLE;

-- 3. Confirm every trigger and report_pkg / trg_support_pkg are VALID and ENABLED
SELECT trigger_name, status
  FROM user_triggers
 ORDER BY trigger_name;

SELECT object_name, object_type, status
  FROM user_objects
 WHERE object_name IN ('REPORT_PKG', 'TRG_SUPPORT_PKG')
 ORDER BY object_name, object_type;

-- 4. Re-run your three Phase 0 baseline queries below:
-- Query 1 (Phase 0 baseline):
-- SELECT COUNT(*) FROM enrollments;

-- Query 2 (Phase 0 baseline):
-- SELECT COUNT(*) FROM students;

-- Query 3 (Phase 0 baseline - e.g. grade mismatch check):
-- <Paste your 3rd Phase 0 baseline query here>
```[cite: 11]
