-- ============================================================
-- File   : 03_validation_triggers.sql
-- Phase  : 2 - Row-level validation triggers (BEFORE)
-- Course : INSY 8311 - Database Development with PL/SQL
-- Author : isingizwe hugue christophe  ID: 28541
-- Needs  : trg_support_pkg (02), reg_util_pkg (Assignment 5)
-- ============================================================
SET SERVEROUTPUT ON
SET LINESIZE 200

-- ------------------------------------------------------------
-- TRIGGER: trg_students_validate
-- Table  : STUDENTS
-- Timing : BEFORE   Level: ROW
-- Events : INSERT OR UPDATE
-- Rules  : R1
-- Author : isingizwe hugue christophe  ID: 28541
-- Purpose: Clean names/e-mail, default and validate the status,
--          validate the e-mail format.
-- ------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_students_validate
BEFORE INSERT OR UPDATE ON students
FOR EACH ROW
DECLARE
    v_at PLS_INTEGER;
BEGIN
    -- Clean the values
    :NEW.first_name := INITCAP(TRIM(:NEW.first_name));
    :NEW.last_name  := INITCAP(TRIM(:NEW.last_name));
    :NEW.email      := LOWER(TRIM(:NEW.email));
    :NEW.status     := TRIM(:NEW.status);

    -- Default status
    IF :NEW.status IS NULL THEN
        :NEW.status := 'Active';
    END IF;

    -- Validate status
    IF :NEW.status NOT IN ('Active', 'Inactive', 'Suspended', 'Graduated') THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,
                                    'invalid status ''' || :NEW.status || '''');
    END IF;

    -- Validate e-mail: must contain '@' and a '.' after it (NULL is allowed)
    IF :NEW.email IS NOT NULL THEN
        v_at := INSTR(:NEW.email, '@');
        IF v_at = 0 OR INSTR(:NEW.email, '.', v_at + 1) = 0 THEN
            trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,
                                        'invalid e-mail ''' || :NEW.email || '''');
        END IF;
    END IF;
END trg_students_validate;
/
SHOW ERRORS

-- ------------------------------------------------------------
-- TRIGGER: trg_enrollments_before_insert
-- Table  : ENROLLMENTS
-- Timing : BEFORE   Level: ROW
-- Events : INSERT
-- Rules  : R2, R3, R11
-- Author : isingizwe hugue christophe  ID: 28541
-- Purpose: Default date/status, only Active students may enroll,
--          500-level courses need a GPA >= 3.0.
-- Note   : reads STUDENTS and COURSES only (not ENROLLMENTS), so no
--          mutating-table error. Unknown students/courses are left
--          to the foreign keys.
-- ------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_enrollments_before_insert
BEFORE INSERT ON enrollments
FOR EACH ROW
DECLARE
    c_min_gpa CONSTANT NUMBER := 3.0;
    v_status  students.status%TYPE;
    v_gpa     students.gpa%TYPE;
    v_code    courses.course_code%TYPE;
BEGIN
    -- R2: defaults. The column defaults (SYSDATE and 'Active') are applied
    -- before this trigger runs, so the date always arrives with a time of day
    -- and is cut to midnight here; an explicit NULL is also replaced.
    :NEW.enrollment_date := TRUNC(NVL(:NEW.enrollment_date, SYSDATE));
    IF :NEW.status IS NULL THEN
        :NEW.status := 'Active';
    END IF;

    -- Look up the student (if not found, the foreign key will reject the row)
    BEGIN
        SELECT status, gpa
        INTO   v_status, v_gpa
        FROM   students
        WHERE  student_id = :NEW.student_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN RETURN;
    END;

    -- Look up the course code
    BEGIN
        SELECT course_code
        INTO   v_code
        FROM   courses
        WHERE  course_id = :NEW.course_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN RETURN;
    END;

    -- R3: only Active students may enroll
    IF NVL(v_status, 'None') <> 'Active' THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_student_not_active,
                                    'student ' || :NEW.student_id ||
                                    ' has status ' || NVL(v_status, 'NULL'));
    END IF;

    -- R11: 500-level courses (e.g. CS501) need GPA >= 3.0
    IF REGEXP_LIKE(v_code, '^[A-Za-z]+5[0-9]{2}$')
       AND NVL(v_gpa, 0) < c_min_gpa THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_gpa_too_low,
                                    v_code || ' needs GPA ' ||
                                    TO_CHAR(c_min_gpa, 'FM0.0') ||
                                    ', student has ' ||
                                    TO_CHAR(NVL(v_gpa, 0), 'FM0.00'));
    END IF;
END trg_enrollments_before_insert;
/
SHOW ERRORS

-- ------------------------------------------------------------
-- TRIGGER: trg_enrollments_score
-- Table  : ENROLLMENTS
-- Timing : BEFORE   Level: ROW
-- Events : INSERT OR UPDATE OF score, grade
-- Rules  : R5, R6
-- Author : isingizwe hugue christophe  ID: 28541
-- Purpose: Validate and round the score, always derive the grade
--          from the score, never allow a grade-only change.
-- Note   : FOLLOWS makes the firing order fixed (before_insert first).
-- ------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_enrollments_score
BEFORE INSERT OR UPDATE OF score, grade ON enrollments
FOR EACH ROW
FOLLOWS trg_enrollments_before_insert
BEGIN
    -- R6: the grade cannot be changed on its own
    IF UPDATING('GRADE') AND NOT UPDATING('SCORE') THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_grade_change,
                                    'enrollment ' || :OLD.enrollment_id);
    END IF;

    -- R5: validate, round, derive the grade
    IF INSERTING OR UPDATING('SCORE') THEN
        IF :NEW.score IS NOT NULL AND (:NEW.score < 0 OR :NEW.score > 100) THEN
            trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_score,
                                        'score ' || :NEW.score ||
                                        ' is not between 0 and 100');
        END IF;

        IF :NEW.score IS NULL THEN
            :NEW.grade := NULL;
        ELSE
            :NEW.score := reg_util_pkg.round_score(:NEW.score);
            :NEW.grade := reg_util_pkg.letter_grade(:NEW.score);
        END IF;
    END IF;
END trg_enrollments_score;
/
SHOW ERRORS

-- ------------------------------------------------------------
-- TRIGGER: trg_courses_protect
-- Table  : COURSES
-- Timing : BEFORE   Level: ROW
-- Events : DELETE OR UPDATE OF max_students
-- Rules  : R9
-- Author : isingizwe hugue christophe  ID: 28541
-- Purpose: Refuse to delete a course that has enrollments, refuse a
--          max_students below the current Active enrollments.
-- Note   : reads ENROLLMENTS (a different table), so no mutating error.
-- ------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_courses_protect
BEFORE DELETE OR UPDATE OF max_students ON courses
FOR EACH ROW
DECLARE
    v_count PLS_INTEGER;
BEGIN
    IF DELETING THEN
        SELECT COUNT(*)
        INTO   v_count
        FROM   enrollments
        WHERE  course_id = :OLD.course_id;

        IF v_count > 0 THEN
            trg_support_pkg.raise_error(trg_support_pkg.c_err_course_in_use,
                                        :OLD.course_code || ' has ' || v_count ||
                                        ' enrollment(s)');
        END IF;

    ELSIF UPDATING('MAX_STUDENTS') THEN
        SELECT COUNT(*)
        INTO   v_count
        FROM   enrollments
        WHERE  course_id = :NEW.course_id
        AND    status    = 'Active';

        IF :NEW.max_students < v_count THEN
            trg_support_pkg.raise_error(trg_support_pkg.c_err_capacity_too_low,
                                        :NEW.course_code || ': new capacity ' ||
                                        :NEW.max_students || ' but ' || v_count ||
                                        ' Active enrollments');
        END IF;
    END IF;
END trg_courses_protect;
/
SHOW ERRORS

-- ------------------------------------------------------------
-- Compile status
-- ------------------------------------------------------------
SELECT trigger_name, table_name, trigger_type, triggering_event, status
FROM   user_triggers
WHERE  trigger_name IN ('TRG_STUDENTS_VALIDATE', 'TRG_ENROLLMENTS_BEFORE_INSERT',
                        'TRG_ENROLLMENTS_SCORE', 'TRG_COURSES_PROTECT')
ORDER  BY trigger_name;

SELECT object_name, status
FROM   user_objects
WHERE  object_type = 'TRIGGER'
AND    object_name IN ('TRG_STUDENTS_VALIDATE', 'TRG_ENROLLMENTS_BEFORE_INSERT',
                       'TRG_ENROLLMENTS_SCORE', 'TRG_COURSES_PROTECT');

                       