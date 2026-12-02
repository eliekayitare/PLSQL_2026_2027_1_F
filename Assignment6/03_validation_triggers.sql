-- ===========================================
-- Phase 2: Row-Level Validation Triggers (BEFORE)
-- Author: [Your Name] | ID: [Your ID]
-- ===========================================

SET SERVEROUTPUT ON;

PROMPT ============================================
PROMPT Creating Validation Triggers
PROMPT ============================================
PROMPT

-- ===========================================
-- TRIGGER: trg_students_validate
-- Table: STUDENTS
-- Timing: BEFORE | Level: ROW
-- Events: INSERT OR UPDATE
-- Rules: R1
-- Author: [Your Name] | ID: [Your ID]
-- ===========================================
CREATE OR REPLACE TRIGGER trg_students_validate
BEFORE INSERT OR UPDATE ON STUDENTS
FOR EACH ROW
DECLARE
    v_valid_statuses VARCHAR2(100) := 'Active,Inactive,Suspended,Graduated';
BEGIN
    -- Clean names and email
    :NEW.first_name := TRIM(INITCAP(:NEW.first_name));
    :NEW.last_name := TRIM(INITCAP(:NEW.last_name));
    :NEW.email := LOWER(:NEW.email);
    
    -- Set default status if missing
    IF :NEW.status IS NULL THEN
        :NEW.status := 'Active';
    END IF;
    
    -- Validate email format
    IF :NEW.email NOT LIKE '%@%.%' OR 
       INSTR(:NEW.email, '@') = 0 OR
       INSTR(:NEW.email, '.', INSTR(:NEW.email, '@')) = 0 THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_invalid_student,
            'Invalid email format: ' || :NEW.email
        );
    END IF;
    
    -- Validate status
    IF INSTR(',' || v_valid_statuses || ',', ',' || :NEW.status || ',') = 0 THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_invalid_student,
            'Invalid status: ' || :NEW.status
        );
    END IF;
END;
/

PROMPT trg_students_validate created.
PROMPT

-- ===========================================
-- TRIGGER: trg_enrollments_before_insert
-- Table: ENROLLMENTS
-- Timing: BEFORE | Level: ROW
-- Events: INSERT
-- Rules: R2, R3, R11
-- Author: [Your Name] | ID: [Your ID]
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_before_insert
BEFORE INSERT ON ENROLLMENTS
FOR EACH ROW
DECLARE
    v_student_status VARCHAR2(20);
    v_student_gpa NUMBER;
    v_course_code VARCHAR2(20);
BEGIN
    -- Fill in missing enrollment_date and status (R2)
    IF :NEW.enrollment_date IS NULL THEN
        :NEW.enrollment_date := SYSDATE;
    END IF;
    
    IF :NEW.status IS NULL THEN
        :NEW.status := 'Active';
    END IF;
    
    -- Get student status and GPA
    SELECT status, gpa 
    INTO v_student_status, v_student_gpa
    FROM STUDENTS
    WHERE student_id = :NEW.student_id;
    
    -- Check if student is active (R3)
    IF v_student_status != 'Active' THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_student_not_active,
            'Student ' || :NEW.student_id || ' has status: ' || v_student_status
        );
    END IF;
    
    -- Get course code
    SELECT course_code
    INTO v_course_code
    FROM COURSES
    WHERE course_id = :NEW.course_id;
    
    -- Check GPA requirement for 500-level courses (R11)
    IF SUBSTR(v_course_code, -3) >= '500' THEN
        IF v_student_gpa < 3.0 THEN
            trg_support_pkg.raise_error(
                trg_support_pkg.c_err_gpa_too_low,
                'Student ' || :NEW.student_id || ' has GPA ' || v_student_gpa || 
                ', required: 3.0 for ' || v_course_code
            );
        END IF;
    END IF;
END;
/

PROMPT trg_enrollments_before_insert created.
PROMPT

-- ===========================================
-- TRIGGER: trg_enrollments_score
-- Table: ENROLLMENTS
-- Timing: BEFORE | Level: ROW
-- Events: INSERT OR UPDATE OF score, grade
-- Rules: R5, R6
-- Author: [Your Name] | ID: [Your ID]
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_score
BEFORE INSERT OR UPDATE OF score, grade ON ENROLLMENTS
FOR EACH ROW
BEGIN
    -- Check if grade is being changed without score change (R6)
    IF UPDATING('grade') AND NOT UPDATING('score') THEN
        IF :OLD.grade IS NOT NULL AND :NEW.grade != :OLD.grade THEN
            trg_support_pkg.raise_error(
                trg_support_pkg.c_err_grade_change,
                'Grade cannot be changed from ' || :OLD.grade || ' to ' || :NEW.grade
            );
        END IF;
    END IF;
    
    -- Process score if provided
    IF :NEW.score IS NOT NULL THEN
        -- Validate score range (R5)
        IF :NEW.score < 0 OR :NEW.score > 100 THEN
            trg_support_pkg.raise_error(
                trg_support_pkg.c_err_invalid_score,
                'Score must be between 0 and 100, got: ' || :NEW.score
            );
        END IF;
        
        -- Round score (R5)
        :NEW.score := reg_util_pkg.round_score(:NEW.score);
        
        -- Calculate grade from score (R5)
        :NEW.grade := reg_util_pkg.letter_grade(:NEW.score);
    ELSE
        -- If score is NULL, grade must be NULL
        :NEW.grade := NULL;
    END IF;
END;
/

PROMPT trg_enrollments_score created.
PROMPT

-- ===========================================
-- TRIGGER: trg_courses_protect
-- Table: COURSES
-- Timing: BEFORE | Level: ROW
-- Events: DELETE OR UPDATE OF max_students
-- Rules: R9
-- Author: [Your Name] | ID: [Your ID]
-- ===========================================
CREATE OR REPLACE TRIGGER trg_courses_protect
BEFORE DELETE OR UPDATE OF max_students ON COURSES
FOR EACH ROW
DECLARE
    v_enrollment_count NUMBER;
    v_active_count NUMBER;
BEGIN
    IF DELETING THEN
        -- Check if course has any enrollments
        SELECT COUNT(*)
        INTO v_enrollment_count
        FROM ENROLLMENTS
        WHERE course_id = :OLD.course_id;
        
        IF v_enrollment_count > 0 THEN
            trg_support_pkg.raise_error(
                trg_support_pkg.c_err_course_in_use,
                'Course ' || :OLD.course_code || ' has ' || v_enrollment_count || ' enrollment(s)'
            );
        END IF;
    ELSIF UPDATING('max_students') THEN
        -- Check if new capacity is below current active enrollments
        SELECT COUNT(*)
        INTO v_active_count
        FROM ENROLLMENTS
        WHERE course_id = :OLD.course_id
        AND status = 'Active';
        
        IF :NEW.max_students < v_active_count THEN
            trg_support_pkg.raise_error(
                trg_support_pkg.c_err_capacity_too_low,
                'Course ' || :OLD.course_code || ' has ' || v_active_count || 
                ' active enrollments, cannot reduce to ' || :NEW.max_students
            );
        END IF;
    END IF;
END;
/

PROMPT trg_courses_protect created.
PROMPT

SHOW ERRORS;

PROMPT ============================================
PROMPT All validation triggers created successfully
PROMPT ============================================
