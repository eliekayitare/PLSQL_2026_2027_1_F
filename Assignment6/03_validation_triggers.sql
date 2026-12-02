-- ===========================================
-- TRIGGER : trg_students_validate
-- Purpose : Clean names/e-mail, default and validate status
-- Table   : STUDENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE
-- Rules   : R1
-- Author  : NIYOYITA Larissa Daniella | ID: 29556
-- ===========================================
CREATE OR REPLACE TRIGGER trg_students_validate
BEFORE INSERT OR UPDATE ON students
FOR EACH ROW
DECLARE
    v_email  students.email%TYPE;
    v_status students.status%TYPE;
BEGIN
    -- Clean names
    :NEW.first_name := INITCAP(TRIM(:NEW.first_name));
    :NEW.last_name  := INITCAP(TRIM(:NEW.last_name));

    -- Clean email
    v_email    := LOWER(TRIM(:NEW.email));
    :NEW.email := v_email;

    -- Email must contain '@' and a '.' after it
    IF v_email IS NULL
       OR INSTR(v_email, '@') = 0
       OR INSTR(v_email, '.', INSTR(v_email, '@')) = 0 THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,
            'invalid email ' || NVL(v_email, '(null)'));
    END IF;

    -- Status default and validation
    v_status := NVL(:NEW.status, 'Active');
    :NEW.status := v_status;

    IF v_status NOT IN ('Active','Inactive','Suspended','Graduated') THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,
            'invalid status ' || v_status);
    END IF;
END;
/

-- ===========================================
-- TRIGGER : trg_enrollments_before_insert
-- Purpose : Default date/status; student must be Active;
--           500-level courses need GPA >= 3.0
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT
-- Rules   : R2, R3, R11
-- Author  : NIYOYITA Larissa Daniella | ID: 29556
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_before_insert
BEFORE INSERT ON enrollments
FOR EACH ROW
DECLARE
    c_min_gpa_500    CONSTANT NUMBER := 3.0;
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

    -- Look up student and course in one query. If either is unknown, leave
    -- it to the foreign keys (they fire after this trigger).
    BEGIN
        SELECT s.status, s.gpa, c.course_code
          INTO v_student_status, v_gpa, v_course_code
          FROM students s, courses c
         WHERE s.student_id = :NEW.student_id
           AND c.course_id  = :NEW.course_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN;
    END;

    -- R3: student must be Active
    IF v_student_status <> 'Active' THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_student_not_active,
            'student ' || :NEW.student_id || ' is ' || v_student_status);
    END IF;

    -- R11: 500-level courses require GPA >= 3.0
    IF TO_NUMBER(REGEXP_SUBSTR(v_course_code, '[0-9]+')) BETWEEN 500 AND 599
       AND v_gpa < c_min_gpa_500 THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_gpa_too_low,
            'student ' || :NEW.student_id || ' GPA ' || v_gpa ||
            ' for ' || v_course_code);
    END IF;
END;
/

-- ===========================================
-- TRIGGER : trg_enrollments_score
-- Purpose : Validate and round score; derive grade; block
--           grade-only changes
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE OF score, grade
-- Rules   : R5, R6
-- Author  : NIYOYITA Larissa Daniella | ID: 29556
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_score
BEFORE INSERT OR UPDATE OF score, grade ON enrollments
FOR EACH ROW
BEGIN
    -- R6: grade changed without the score
    IF UPDATING('GRADE') AND NOT UPDATING('SCORE') THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_grade_change,
            'enrollment ' || :NEW.enrollment_id);
    END IF;

    IF :NEW.score IS NOT NULL THEN
        -- R5: range check
        IF :NEW.score < 0 OR :NEW.score > 100 THEN
            trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_score,
                'score ' || :NEW.score);
        END IF;
        -- R5: round, then derive grade
        :NEW.score := reg_util_pkg.round_score(:NEW.score);
        :NEW.grade := reg_util_pkg.letter_grade(:NEW.score);
    ELSE
        :NEW.grade := NULL;
    END IF;
END;
/

-- ===========================================
-- TRIGGER : trg_courses_protect
-- Purpose : Block deleting a course with enrollments; block
--           max_students below current Active enrollments
-- Table   : COURSES
-- Timing  : BEFORE | Level: ROW
-- Events  : DELETE OR UPDATE OF max_students
-- Rules   : R9
-- Author  : NIYOYITA Larissa Daniella | ID: 29556
-- ===========================================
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