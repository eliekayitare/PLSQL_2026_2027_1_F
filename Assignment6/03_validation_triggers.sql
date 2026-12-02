SET SERVEROUTPUT ON;

PROMPT ============================================
PROMPT Creating Validation Triggers
PROMPT ============================================
PROMPT

CREATE OR REPLACE TRIGGER trg_students_validate
BEFORE INSERT OR UPDATE ON STUDENTS
FOR EACH ROW
DECLARE
    v_valid_statuses VARCHAR2(100) := 'Active,Inactive,Suspended,Graduated';
BEGIN
    :NEW.first_name := TRIM(INITCAP(:NEW.first_name));
    :NEW.last_name := TRIM(INITCAP(:NEW.last_name));
    :NEW.email := LOWER(:NEW.email);
    
    IF :NEW.status IS NULL THEN
        :NEW.status := 'Active';
    END IF;
    
    IF :NEW.email NOT LIKE '%@%.%' OR 
       INSTR(:NEW.email, '@') = 0 OR
       INSTR(:NEW.email, '.', INSTR(:NEW.email, '@')) = 0 THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_invalid_student,
            'Invalid email format: ' || :NEW.email
        );
    END IF;
    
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

CREATE OR REPLACE TRIGGER trg_enrollments_before_insert
BEFORE INSERT ON ENROLLMENTS
FOR EACH ROW
DECLARE
    v_student_status VARCHAR2(20);
    v_student_gpa NUMBER;
    v_course_code VARCHAR2(20);
BEGIN
    IF :NEW.enrollment_date IS NULL THEN
        :NEW.enrollment_date := SYSDATE;
    END IF;
    
    IF :NEW.status IS NULL THEN
        :NEW.status := 'Active';
    END IF;
    
    SELECT status, gpa 
    INTO v_student_status, v_student_gpa
    FROM STUDENTS
    WHERE student_id = :NEW.student_id;
    
    IF v_student_status != 'Active' THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_student_not_active,
            'Student ' || :NEW.student_id || ' has status: ' || v_student_status
        );
    END IF;
    
    SELECT course_code
    INTO v_course_code
    FROM COURSES
    WHERE course_id = :NEW.course_id;
    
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

CREATE OR REPLACE TRIGGER trg_enrollments_score
BEFORE INSERT OR UPDATE OF score, grade ON ENROLLMENTS
FOR EACH ROW
BEGIN
    IF UPDATING('grade') AND NOT UPDATING('score') THEN
        IF :OLD.grade IS NOT NULL AND :NEW.grade != :OLD.grade THEN
            trg_support_pkg.raise_error(
                trg_support_pkg.c_err_grade_change,
                'Grade cannot be changed from ' || :OLD.grade || ' to ' || :NEW.grade
            );
        END IF;
    END IF;
    
    IF :NEW.score IS NOT NULL THEN
        IF :NEW.score < 0 OR :NEW.score > 100 THEN
            trg_support_pkg.raise_error(
                trg_support_pkg.c_err_invalid_score,
                'Score must be between 0 and 100, got: ' || :NEW.score
            );
        END IF;
        
        :NEW.score := reg_util_pkg.round_score(:NEW.score);
        
        :NEW.grade := reg_util_pkg.letter_grade(:NEW.score);
    ELSE
        :NEW.grade := NULL;
    END IF;
END;
/

PROMPT trg_enrollments_score created.
PROMPT

CREATE OR REPLACE TRIGGER trg_courses_protect
BEFORE DELETE OR UPDATE OF max_students ON COURSES
FOR EACH ROW
DECLARE
    v_enrollment_count NUMBER;
    v_active_count NUMBER;
BEGIN
    IF DELETING THEN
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
