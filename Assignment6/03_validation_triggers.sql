-- ===========================================
-- SCRIPT  : 03_validation_triggers.sql
-- Phase   : 2 - Row-level validation triggers (BEFORE)
-- Purpose : cleans and validates students, fills enrollment defaults,
--           derives the grade from the score and protects courses
-- Objects : trg_students_validate, trg_enrollments_before_insert,
--           trg_enrollments_score, trg_courses_protect
-- Rules   : R1, R2, R3, R5, R6, R9, R11
-- Author  : GIRUMUGISHA UWURUKUNDO Leonce | ID: 20251SEN473
-- ===========================================
-- No trigger queries or changes the table it is defined on. The two
-- triggers that need another table (enrollments_before_insert reads
-- STUDENTS and COURSES; courses_protect reads ENROLLMENTS) are safe:
-- the rule is about the triggering table, not about every table.
-- ===========================================

SET ECHO ON
SET SERVEROUTPUT ON SIZE UNLIMITED
SET SQLBLANKLINES ON
SET DEFINE OFF
SET LINESIZE 220
SET PAGESIZE 300
SET FEEDBACK ON
SET VERIFY OFF

COLUMN trigger_name FORMAT A30 HEADING 'TRIGGER'
COLUMN trigger_type FORMAT A18 HEADING 'TYPE'
COLUMN triggering_event FORMAT A34 HEADING 'EVENT'
COLUMN status FORMAT A10 HEADING 'STATUS'


-- ===========================================
-- TRIGGER : trg_students_validate
-- Table   : STUDENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE
-- Rules   : R1
-- Author  : GIRUMUGISHA UWURUKUNDO Leonce | ID: 20251SEN473
-- ===========================================
CREATE OR REPLACE TRIGGER trg_students_validate
BEFORE INSERT OR UPDATE ON students
FOR EACH ROW
DECLARE
    v_status VARCHAR2(20);
BEGIN
    -- R1: names are stored trimmed and in proper case.
    IF :NEW.first_name IS NULL OR TRIM(:NEW.first_name) IS NULL THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_invalid_student,
            'First name is required');
    END IF;

    IF :NEW.last_name IS NULL OR TRIM(:NEW.last_name) IS NULL THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_invalid_student,
            'Last name is required');
    END IF;

    :NEW.first_name := INITCAP(TRIM(:NEW.first_name));
    :NEW.last_name  := INITCAP(TRIM(:NEW.last_name));

    -- R1: e-mail is stored lower case and must have @ and a dot after it.
    :NEW.email := LOWER(TRIM(:NEW.email));

    IF :NEW.email IS NULL
       OR INSTR(:NEW.email, '@') <= 1
       OR INSTR(:NEW.email, '.', INSTR(:NEW.email, '@')) <= INSTR(:NEW.email, '@')
    THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_invalid_student,
            'Invalid e-mail: ' || NVL(:NEW.email, 'NULL'));
    END IF;

    -- R1: status is one of the four names; omitted status becomes Active.
    v_status := INITCAP(TRIM(:NEW.status));

    IF v_status IS NULL THEN
        v_status := reg_constants_pkg.c_status_active;
    END IF;

    IF v_status NOT IN (reg_constants_pkg.c_status_active,
                        'Inactive',
                        reg_constants_pkg.c_status_suspended,
                        'Graduated')
    THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_invalid_student,
            'Invalid status: ' || v_status);
    END IF;

    :NEW.status := v_status;
END;
/


-- ===========================================
-- TRIGGER : trg_enrollments_before_insert
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT
-- Rules   : R2, R3, R11
-- Author  : GIRUMUGISHA UWURUKUNDO Leonce | ID: 20251SEN473
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_before_insert
BEFORE INSERT ON enrollments
FOR EACH ROW
DECLARE
    v_student_found BOOLEAN := FALSE;
    v_course_found  BOOLEAN := FALSE;
    v_status        students.status%TYPE;
    v_gpa           students.gpa%TYPE;
    v_course_code   courses.course_code%TYPE;
BEGIN
    -- R2: defaults when the caller supplied neither value.
    IF :NEW.enrollment_date IS NULL THEN
        :NEW.enrollment_date := TRUNC(SYSDATE);
    END IF;

    IF :NEW.status IS NULL OR TRIM(:NEW.status) IS NULL THEN
        :NEW.status := reg_constants_pkg.c_status_active;
    ELSE
        :NEW.status := TRIM(:NEW.status);
    END IF;

    -- The foreign keys still reject unknown students and courses. These
    -- lookups only provide the values the rules need.
    BEGIN
        SELECT status, gpa
        INTO   v_status, v_gpa
        FROM   students
        WHERE  student_id = :NEW.student_id;

        v_student_found := TRUE;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            v_student_found := FALSE;
    END;

    BEGIN
        SELECT course_code
        INTO   v_course_code
        FROM   courses
        WHERE  course_id = :NEW.course_id;

        v_course_found := TRUE;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            v_course_found := FALSE;
    END;

    -- R3: only Active students may be enrolled.
    IF v_student_found
       AND NVL(UPPER(v_status), 'X') <>
           UPPER(reg_constants_pkg.c_status_active)
    THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_student_not_active,
            'Student ' || :NEW.student_id || ' has status ' ||
            NVL(v_status, 'NULL'));
    END IF;

    -- R11: 500-level courses require GPA >= 3.0. A missing GPA cannot
    -- prove the requirement, so it is rejected as well.
    IF v_student_found
       AND v_course_found
       AND REGEXP_SUBSTR(v_course_code, '[0-9]') =
           reg_constants_pkg.c_advanced_level
    THEN
        IF v_gpa IS NULL OR v_gpa < reg_constants_pkg.c_advanced_gpa_min THEN
            trg_support_pkg.raise_error(
                trg_support_pkg.c_err_gpa_too_low,
                'Student ' || :NEW.student_id || ' has GPA ' ||
                NVL(TO_CHAR(v_gpa), 'NULL') || '; ' || v_course_code ||
                ' requires at least ' ||
                TO_CHAR(reg_constants_pkg.c_advanced_gpa_min));
        END IF;
    END IF;
END;
/


-- ===========================================
-- TRIGGER : trg_enrollments_score
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE OF score, grade
-- Rules   : R5, R6
-- Author  : GIRUMUGISHA UWURUKUNDO Leonce | ID: 20251SEN473
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_score
BEFORE INSERT OR UPDATE OF score, grade ON enrollments
FOR EACH ROW
BEGIN
    -- R6: a grade-only change is forbidden. Both columns may be
    -- supplied; the score is then re-rounded and the grade re-derived.
    IF UPDATING
       AND UPDATING('GRADE')
       AND NOT UPDATING('SCORE')
    THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_grade_change,
            'Enrollment ' || :NEW.enrollment_id ||
            ': change the score, not the grade');
    END IF;

    -- R5: score range. NULL is allowed and produces a NULL grade.
    IF :NEW.score IS NOT NULL
       AND (:NEW.score < reg_constants_pkg.c_score_min
            OR :NEW.score > reg_constants_pkg.c_score_max)
    THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_invalid_score,
            'Enrollment ' || :NEW.enrollment_id || ': score ' ||
            :NEW.score || ' is outside ' ||
            reg_constants_pkg.c_score_min || '-' ||
            reg_constants_pkg.c_score_max);
    END IF;

    -- R5: always store the half-point score and the derived letter.
    IF :NEW.score IS NULL THEN
        :NEW.grade := NULL;
    ELSE
        :NEW.score := reg_util_pkg.round_score(:NEW.score);
        :NEW.grade := reg_util_pkg.letter_grade(:NEW.score);
    END IF;
END;
/


-- ===========================================
-- TRIGGER : trg_courses_protect
-- Table   : COURSES
-- Timing  : BEFORE | Level: ROW
-- Events  : DELETE OR UPDATE OF max_students
-- Rules   : R9
-- Author  : GIRUMUGISHA UWURUKUNDO Leonce | ID: 20251SEN473
-- ===========================================
CREATE OR REPLACE TRIGGER trg_courses_protect
BEFORE DELETE OR UPDATE OF max_students ON courses
FOR EACH ROW
DECLARE
    v_enrollments NUMBER;
    v_active      NUMBER;
BEGIN
    IF DELETING THEN
        -- R9: a course with any enrollments cannot be deleted.
        SELECT COUNT(*)
        INTO   v_enrollments
        FROM   enrollments
        WHERE  course_id = :OLD.course_id;

        IF v_enrollments > 0 THEN
            trg_support_pkg.raise_error(
                trg_support_pkg.c_err_course_in_use,
                'Course ' || :OLD.course_code || ' still has ' ||
                v_enrollments || ' enrollment(s)');
        END IF;
    ELSE
        -- R9: max_students may not fall below the Active count.
        IF :NEW.max_students IS NULL THEN
            trg_support_pkg.raise_error(
                trg_support_pkg.c_err_capacity_too_low,
                'Course ' || :OLD.course_code ||
                ': max_students cannot be NULL');
        END IF;

        SELECT COUNT(*)
        INTO   v_active
        FROM   enrollments
        WHERE  course_id = :OLD.course_id
        AND    UPPER(status) = UPPER(reg_constants_pkg.c_status_active);

        IF :NEW.max_students < v_active THEN
            trg_support_pkg.raise_error(
                trg_support_pkg.c_err_capacity_too_low,
                'Course ' || :OLD.course_code || ' has ' || v_active ||
                ' Active enrollment(s); max_students cannot be ' ||
                :NEW.max_students);
        END IF;
    END IF;
END;
/


-- All four triggers must compile and be ENABLED.
ALTER TRIGGER trg_students_validate ENABLE;
ALTER TRIGGER trg_enrollments_before_insert ENABLE;
ALTER TRIGGER trg_enrollments_score ENABLE;
ALTER TRIGGER trg_courses_protect ENABLE;

SELECT trigger_name, trigger_type, triggering_event, status
FROM   user_triggers
WHERE  trigger_name IN ('TRG_STUDENTS_VALIDATE',
                        'TRG_ENROLLMENTS_BEFORE_INSERT',
                        'TRG_ENROLLMENTS_SCORE',
                        'TRG_COURSES_PROTECT')
ORDER  BY trigger_name;

SELECT COUNT(*) AS compile_errors
FROM   user_errors
WHERE  type = 'TRIGGER'
AND    name IN ('TRG_STUDENTS_VALIDATE',
                'TRG_ENROLLMENTS_BEFORE_INSERT',
                'TRG_ENROLLMENTS_SCORE',
                'TRG_COURSES_PROTECT');