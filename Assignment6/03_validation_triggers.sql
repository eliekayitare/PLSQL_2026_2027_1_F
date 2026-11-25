-- ===========================================
-- Assignment 6 - Phase 2: Row-Level Validation Triggers
-- ===========================================

-- 2.1 STUDENTS validation (R1)
CREATE OR REPLACE TRIGGER trg_students_validate
BEFORE INSERT OR UPDATE ON students
FOR EACH ROW
DECLARE
    v_email VARCHAR2(100);
    v_status VARCHAR2(20);
BEGIN
    -- Clean names
    :NEW.first_name := INITCAP(TRIM(:NEW.first_name));
    :NEW.last_name  := INITCAP(TRIM(:NEW.last_name));

    -- Clean email
    v_email := LOWER(TRIM(:NEW.email));
    :NEW.email := v_email;

    -- Validate email: must contain '@' and a '.' after it
    IF INSTR(v_email, '@') = 0
       OR INSTR(v_email, '.', INSTR(v_email, '@')) = 0 THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,
            'invalid email ' || v_email);
    END IF;

    -- Status default
    v_status := :NEW.status;
    IF v_status IS NULL THEN
        v_status := 'Active';
        :NEW.status := v_status;
    END IF;

    IF v_status NOT IN ('Active','Inactive','Suspended','Graduated') THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,
            'invalid status ' || v_status);
    END IF;
END;
/

-- 2.2 ENROLLMENTS before insert (R2, R3, R11)
CREATE OR REPLACE TRIGGER trg_enrollments_before_insert
BEFORE INSERT ON enrollments
FOR EACH ROW
DECLARE
    v_student_status students.status%TYPE;
    v_gpa            students.gpa%TYPE;
    v_course_code    courses.course_code%TYPE;
BEGIN
    -- R2: defaults
    IF :NEW.enrollment_date IS NULL THEN
        :NEW.enrollment_date := TRUNC(SYSDATE);
    END IF;
    IF :NEW.status IS NULL THEN
        :NEW.status := 'Active';
    END IF;

    -- Look up student info
    SELECT s.status, s.gpa
      INTO v_student_status, v_gpa
      FROM students s
     WHERE s.student_id = :NEW.student_id;

    -- R3: must be Active
    IF v_student_status <> 'Active' THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_student_not_active,
            'student ' || :NEW.student_id || ' is ' || v_student_status);
    END IF;

    -- Look up course code
    SELECT c.course_code INTO v_course_code
      FROM courses c
     WHERE c.course_id = :NEW.course_id;

    -- R11: 500-level courses require GPA >= 3.0
    IF SUBSTR(v_course_code, 3, 1) = '5' AND v_gpa < 3.0 THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_gpa_too_low,
            'student ' || :NEW.student_id || ' GPA ' || v_gpa ||
            ' for ' || v_course_code);
    END IF;
END;
/

-- 2.3 ENROLLMENTS score/grade (R5, R6)
CREATE OR REPLACE TRIGGER trg_enrollments_score
BEFORE INSERT OR UPDATE OF score, grade ON enrollments
FOR EACH ROW
BEGIN
    IF UPDATING AND UPDATING('GRADE') AND NOT UPDATING('SCORE') THEN
        -- R6: grade changed alone
        trg_support_pkg.raise_error(trg_support_pkg.c_err_grade_change,
            'enrollment ' || :NEW.enrollment_id);
    END IF;

    IF :NEW.score IS NOT NULL THEN
        -- R5: range check
        IF :NEW.score < 0 OR :NEW.score > 100 THEN
            trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_score,
                'score ' || :NEW.score);
        END IF;
        -- R5: round & derive grade
        :NEW.score := reg_util_pkg.round_score(:NEW.score);
        :NEW.grade := reg_util_pkg.letter_grade(:NEW.score);
    ELSE
        :NEW.grade := NULL;
    END IF;
END;
/

-- 2.4 COURSES protect (R9)
CREATE OR REPLACE TRIGGER trg_courses_protect
BEFORE DELETE OR UPDATE OF max_students ON courses
FOR EACH ROW
DECLARE
    v_enroll_count NUMBER;
    v_active_count NUMBER;
BEGIN
    IF DELETING THEN
        SELECT COUNT(*) INTO v_enroll_count
          FROM enrollments e
         WHERE e.course_id = :OLD.course_id;
        IF v_enroll_count > 0 THEN
            trg_support_pkg.raise_error(trg_support_pkg.c_err_course_in_use,
                'course ' || :OLD.course_code || ' has ' || v_enroll_count || ' enrollments');
        END IF;
    ELSIF UPDATING('MAX_STUDENTS') THEN
        SELECT COUNT(*) INTO v_active_count
          FROM enrollments e
         WHERE e.course_id = :OLD.course_id
           AND e.status = 'Active';
        IF :NEW.max_students < v_active_count THEN
            trg_support_pkg.raise_error(trg_support_pkg.c_err_capacity_too_low,
                'course ' || :OLD.course_code || ' has ' || v_active_count || ' active');
        END IF;
    END IF;
END;
/