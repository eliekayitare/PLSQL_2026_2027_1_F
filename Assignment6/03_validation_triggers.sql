-- ============================================================================
-- File: 03_validation_triggers.sql
-- Phase 2: Row-Level Validation Triggers (BEFORE)
-- ============================================================================

-- 2.1 trg_students_validate (Rule R1)
/*
TRIGGER: trg_students_validate
Table  : STUDENTS
Timing : BEFORE   Level: ROW
Events : INSERT OR UPDATE
Rules  : R1
Author : Iribagiza Benitha Laura  ID: 29594
*/
CREATE OR REPLACE TRIGGER trg_students_validate
BEFORE INSERT OR UPDATE ON students
FOR EACH ROW
DECLARE
    v_email_clean VARCHAR2(200);
    v_at_pos      PLS_INTEGER;
    v_dot_after   PLS_INTEGER;
BEGIN
    :NEW.first_name := INITCAP(TRIM(:NEW.first_name));
    :NEW.last_name  := INITCAP(TRIM(:NEW.last_name));

    IF :NEW.status IS NULL THEN
        :NEW.status := 'Active';
    END IF;

    IF :NEW.status NOT IN ('Active', 'Inactive', 'Suspended', 'Graduated') THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_invalid_student,
            'Invalid student status "' || :NEW.status || '"'
        );
    END IF;

    v_email_clean := LOWER(TRIM(:NEW.email));
    :NEW.email    := v_email_clean;

    v_at_pos    := INSTR(v_email_clean, '@');
    v_dot_after := CASE
                       WHEN v_at_pos > 0 THEN INSTR(v_email_clean, '.', v_at_pos + 1)
                       ELSE 0
                   END;

    IF v_email_clean IS NULL OR v_at_pos = 0 OR v_dot_after = 0 THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_invalid_student,
            'Invalid email address "' || NVL(v_email_clean, 'NULL') || '"'
        );
    END IF;
END trg_students_validate;
/


-- 2.2 trg_enrollments_before_insert (Rules R2, R3, R11)
/*
TRIGGER: trg_enrollments_before_insert
Table  : ENROLLMENTS
Timing : BEFORE   Level: ROW
Events : INSERT
Rules  : R2, R3, R11
Author : Iribagiza Benitha Laura  ID: 29594
*/
CREATE OR REPLACE TRIGGER trg_enrollments_before_insert
BEFORE INSERT ON enrollments
FOR EACH ROW
DECLARE
    v_status      students.status%TYPE;
    v_gpa         students.gpa%TYPE;
    v_course_code courses.course_code%TYPE;
BEGIN
    IF :NEW.enrollment_date IS NULL THEN
        :NEW.enrollment_date := SYSDATE;
    END IF;

    IF :NEW.status IS NULL THEN
        :NEW.status := 'Active';
    END IF;

    BEGIN
        SELECT status, gpa
        INTO v_status, v_gpa
        FROM students
        WHERE student_id = :NEW.student_id;

        SELECT course_code
        INTO v_course_code
        FROM courses
        WHERE course_id = :NEW.course_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN;
    END;

    IF v_status <> 'Active' THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_student_not_active,
            'Student ' || :NEW.student_id || ' has status "' || v_status || '"'
        );
    END IF;

    IF REGEXP_LIKE(v_course_code, '5[0-9]{2}$') AND NVL(v_gpa, 0) < 3.0 THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_gpa_too_low,
            'Course ' || v_course_code || ' requires GPA >= 3.0 (student GPA: ' || NVL(TO_CHAR(v_gpa), 'NULL') || ')'
        );
    END IF;
END trg_enrollments_before_insert;
/


-- 2.3 trg_enrollments_score (Rules R5, R6)
/*
TRIGGER: trg_enrollments_score
Table  : ENROLLMENTS
Timing : BEFORE   Level: ROW
Events : INSERT OR UPDATE OF score, grade
Rules  : R5, R6
Author : Iribagiza Benitha Laura  ID: 29594
*/
CREATE OR REPLACE TRIGGER trg_enrollments_score
BEFORE INSERT OR UPDATE OF score, grade ON enrollments
FOR EACH ROW
DECLARE
    v_rounded_score enrollments.score%TYPE;
BEGIN
    IF UPDATING AND UPDATING('GRADE') AND NOT UPDATING('SCORE') THEN
        IF NVL(:NEW.grade, '#NULL#') <> NVL(:OLD.grade, '#NULL#') THEN
            trg_support_pkg.raise_error(
                trg_support_pkg.c_err_grade_change,
                'Cannot change grade directly without updating score (enrollment_id=' || :NEW.enrollment_id || ')'
            );
        END IF;
    END IF;

    IF :NEW.score IS NOT NULL THEN
        IF :NEW.score < 0 OR :NEW.score > 100 THEN
            trg_support_pkg.raise_error(
                trg_support_pkg.c_err_invalid_score,
                'Score ' || :NEW.score || ' must be between 0 and 100'
            );
        END IF;

        v_rounded_score := reg_util_pkg.round_score(:NEW.score);
        :NEW.score      := v_rounded_score;
        :NEW.grade      := reg_util_pkg.letter_grade(v_rounded_score);
    ELSE
        :NEW.grade := NULL;
    END IF;
END trg_enrollments_score;
/

-- 2.4 trg_courses_protect (Rule R9)
/*
TRIGGER: trg_courses_protect
Table  : COURSES
Timing : BEFORE   Level: ROW
Events : DELETE OR UPDATE OF max_students
Rules  : R9
Author : Iribagiza Benitha Laura  ID: 29594
*/
CREATE OR REPLACE TRIGGER trg_courses_protect
BEFORE DELETE OR UPDATE OF max_students ON courses
FOR EACH ROW
DECLARE
    v_total_enrollments  NUMBER;
    v_active_enrollments NUMBER;
BEGIN
    IF DELETING THEN
        SELECT COUNT(*)
        INTO v_total_enrollments
        FROM enrollments
        WHERE course_id = :OLD.course_id;

        IF v_total_enrollments > 0 THEN
            trg_support_pkg.raise_error(
                trg_support_pkg.c_err_course_in_use,
                'Course ' || :OLD.course_id || ' has ' || v_total_enrollments || ' enrollment(s)'
            );
        END IF;
    END IF;

    IF UPDATING AND UPDATING('MAX_STUDENTS') THEN
        SELECT COUNT(*)
        INTO v_active_enrollments
        FROM enrollments
        WHERE course_id = :NEW.course_id
          AND status = 'Active';

        IF :NEW.max_students < v_active_enrollments THEN
            trg_support_pkg.raise_error(
                trg_support_pkg.c_err_capacity_too_low,
                'New max_students (' || :NEW.max_students || ') is below ' ||
                v_active_enrollments || ' Active enrollment(s) for course ' || :NEW.course_id
            );
        END IF;
    END IF;
END trg_courses_protect;
/


SELECT trigger_name, table_name, trigger_type, triggering_event, status
FROM user_triggers
WHERE trigger_name IN (
    'TRG_STUDENTS_VALIDATE',
    'TRG_ENROLLMENTS_BEFORE_INSERT',
    'TRG_ENROLLMENTS_SCORE',
    'TRG_COURSES_PROTECT'
)
ORDER BY trigger_name;

SELECT name, type, line, position, text
FROM user_errors
WHERE name IN (
    'TRG_STUDENTS_VALIDATE',
    'TRG_ENROLLMENTS_BEFORE_INSERT',
    'TRG_ENROLLMENTS_SCORE',
    'TRG_COURSES_PROTECT'
)
ORDER BY name, line, position;