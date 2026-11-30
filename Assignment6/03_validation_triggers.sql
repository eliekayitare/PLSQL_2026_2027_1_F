-- =============================================================================
-- SCRIPT  : 03_validation_triggers.sql
-- PURPOSE : Phase 2 - Row-Level BEFORE Validation Triggers
-- RULES   : R1, R2, R3, R5, R6, R9, R11
-- AUTHOR  : Mico Shingiro Abou Nasaire | ID: 20251SEN235
-- =============================================================================

-- =============================================================================
-- TRIGGER : trg_students_validate
-- Table   : STUDENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE
-- Rules   : R1
-- Author  : Mico Shingiro Abou Nasaire | ID: 20251SEN235
-- =============================================================================
CREATE OR REPLACE TRIGGER trg_students_validate
BEFORE INSERT OR UPDATE ON STUDENTS
FOR EACH ROW
DECLARE
    v_at_pos  PLS_INTEGER;
    v_dot_pos PLS_INTEGER;
BEGIN
    -- Clean names and email
    :NEW.first_name := INITCAP(TRIM(:NEW.first_name));
    :NEW.last_name  := INITCAP(TRIM(:NEW.last_name));
    :NEW.email      := LOWER(TRIM(:NEW.email));

    -- Default status to 'Active' when NULL
    IF :NEW.status IS NULL THEN
        :NEW.status := reg_constants_pkg.c_status_active;
    END IF;

    -- Validate email contains '@' and a '.' after '@'
    v_at_pos  := INSTR(:NEW.email, '@');
    v_dot_pos := INSTR(:NEW.email, '.', v_at_pos + 1);

    IF :NEW.email IS NULL OR v_at_pos <= 1 OR v_dot_pos <= v_at_pos + 1 OR v_dot_pos = LENGTH(:NEW.email) THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_invalid_student,
            'Malformed email address "' || NVL(:NEW.email, 'NULL') || '"'
        );
    END IF;

    -- Validate status is one of the 4 allowed values
    IF :NEW.status NOT IN ('Active', 'Inactive', 'Suspended', 'Graduated') THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_invalid_student,
            'Invalid student status "' || :NEW.status || '"'
        );
    END IF;
END;
/

-- =============================================================================
-- TRIGGER : trg_enrollments_before_insert
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT
-- Rules   : R2, R3, R11
-- Author  : Mico Shingiro Abou Nasaire | ID: 20251SEN235
-- =============================================================================
CREATE OR REPLACE TRIGGER trg_enrollments_before_insert
BEFORE INSERT ON ENROLLMENTS
FOR EACH ROW
DECLARE
    v_status      STUDENTS.status%TYPE;
    v_gpa         STUDENTS.gpa%TYPE;
    v_course_code COURSES.course_code%TYPE;
BEGIN
    -- R2: Default enrollment_date and status when omitted
    IF :NEW.enrollment_date IS NULL THEN
        :NEW.enrollment_date := SYSDATE;
    END IF;

    IF :NEW.status IS NULL THEN
        :NEW.status := reg_constants_pkg.c_status_active;
    END IF;

    -- Look up student status and GPA (FK handles non-existent student_id)
    BEGIN
        SELECT status, gpa
        INTO v_status, v_gpa
        FROM STUDENTS
        WHERE student_id = :NEW.student_id;

        -- R3: Only 'Active' students may be enrolled
        IF v_status <> reg_constants_pkg.c_status_active THEN
            trg_support_pkg.raise_error(
                trg_support_pkg.c_err_student_not_active,
                'Student ' || :NEW.student_id || ' has status ' || v_status
            );
        END IF;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            NULL; -- Let parent foreign key constraint raise ORA-02291
    END;

    -- Look up course_code for 500-level prerequisite check (FK handles non-existent course_id)
    BEGIN
        SELECT course_code
        INTO v_course_code
        FROM COURSES
        WHERE course_id = :NEW.course_id;

        -- R11: 500-level courses require GPA >= 3.0
        IF REGEXP_LIKE(v_course_code, '5[0-9]{2}$') THEN
            IF v_gpa IS NULL OR v_gpa < reg_constants_pkg.c_min_gpa_500 THEN
                trg_support_pkg.raise_error(
                    trg_support_pkg.c_err_gpa_too_low,
                    'Course ' || v_course_code || ' requires GPA >= ' ||
                    TO_CHAR(reg_constants_pkg.c_min_gpa_500, '0.00') ||
                    ' (student GPA is ' || NVL(TO_CHAR(v_gpa, '0.00'), 'NULL') || ')'
                );
            END IF;
        END IF;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            NULL; -- Let parent foreign key constraint raise ORA-02291
    END;
END;
/

-- =============================================================================
-- TRIGGER : trg_enrollments_score
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE OF score, grade
-- Rules   : R5, R6
-- Author  : Mico Shingiro Abou Nasaire | ID: 20251SEN235
-- =============================================================================
CREATE OR REPLACE TRIGGER trg_enrollments_score
BEFORE INSERT OR UPDATE OF score, grade ON ENROLLMENTS
FOR EACH ROW
BEGIN
    -- R6: Reject direct grade modification when score itself was not part of the UPDATE
    IF UPDATING('GRADE') AND NOT UPDATING('SCORE') THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_grade_change,
            'Attempted to update grade directly on enrollment ' || :OLD.enrollment_id
        );
    END IF;

    -- R5: Validate score range [0, 100], round to 0.5, and always derive grade from score
    IF INSERTING OR UPDATING('SCORE') THEN
        IF :NEW.score IS NULL THEN
            :NEW.grade := NULL;
        ELSE
            IF :NEW.score < reg_constants_pkg.c_score_min
               OR :NEW.score > reg_constants_pkg.c_score_max THEN
                trg_support_pkg.raise_error(
                    trg_support_pkg.c_err_invalid_score,
                    'Score ' || :NEW.score || ' is outside valid range 0 to 100'
                );
            END IF;

            :NEW.score := reg_util_pkg.round_score(:NEW.score);
            :NEW.grade := reg_util_pkg.letter_grade(:NEW.score);
        END IF;
    END IF;
END;
/

-- =============================================================================
-- TRIGGER : trg_courses_protect
-- Table   : COURSES
-- Timing  : BEFORE | Level: ROW
-- Events  : DELETE OR UPDATE OF max_students
-- Rules   : R9
-- Author  : Mico Shingiro Abou Nasaire | ID: 20251SEN235
-- =============================================================================
CREATE OR REPLACE TRIGGER trg_courses_protect
BEFORE DELETE OR UPDATE OF max_students ON COURSES
FOR EACH ROW
DECLARE
    v_total_enr  NUMBER;
    v_active_enr NUMBER;
BEGIN
    IF DELETING THEN
        SELECT COUNT(*)
        INTO v_total_enr
        FROM ENROLLMENTS
        WHERE course_id = :OLD.course_id;

        IF v_total_enr > 0 THEN
            trg_support_pkg.raise_error(
                trg_support_pkg.c_err_course_in_use,
                :OLD.course_code || ' still has ' || v_total_enr || ' enrollment(s)'
            );
        END IF;
    ELSIF UPDATING('MAX_STUDENTS') THEN
        SELECT COUNT(*)
        INTO v_active_enr
        FROM ENROLLMENTS
        WHERE course_id = :OLD.course_id
          AND status = reg_constants_pkg.c_status_active;

        IF :NEW.max_students < v_active_enr THEN
            trg_support_pkg.raise_error(
                trg_support_pkg.c_err_capacity_too_low,
                :OLD.course_code || ' currently has ' || v_active_enr ||
                ' Active enrollment(s); cannot reduce max_students to ' || :NEW.max_students
            );
        END IF;
    END IF;
END;
/