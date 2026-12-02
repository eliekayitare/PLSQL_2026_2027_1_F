-- ===========================================
-- TRIGGER : trg_students_validate
-- Table   : STUDENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE
-- Rules   : R1
-- Author  : Henriette Uwamariya | ID: 29585
-- ===========================================
CREATE OR REPLACE TRIGGER trg_students_validate
BEFORE INSERT OR UPDATE ON students
FOR EACH ROW
BEGIN
    :NEW.first_name := INITCAP(TRIM(:NEW.first_name));
    :NEW.last_name  := INITCAP(TRIM(:NEW.last_name));
    :NEW.email      := LOWER(TRIM(:NEW.email));

    IF :NEW.status IS NULL THEN
        :NEW.status := 'Active';
    END IF;

    IF :NEW.email IS NOT NULL
       AND (INSTR(:NEW.email, '@') < 2
            OR INSTR(:NEW.email, '.', INSTR(:NEW.email, '@')) = 0) THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,
                                    'Invalid e-mail: ' || :NEW.email);
    END IF;

    IF :NEW.status NOT IN ('Active', 'Inactive', 'Suspended', 'Graduated') THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,
                                    'Invalid status: ' || :NEW.status);
    END IF;
END trg_students_validate;
/
SHOW ERRORS

-- ===========================================
-- TRIGGER : trg_enrollments_before_insert
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT
-- Rules   : R2, R3, R11
-- Author  : Henriette Uwamariya | ID: 29585
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_before_insert
BEFORE INSERT ON enrollments
FOR EACH ROW
DECLARE
    c_min_gpa_500 CONSTANT NUMBER := 3.0;
    v_status  students.status%TYPE;
    v_gpa     students.gpa%TYPE;
    v_code    courses.course_code%TYPE;
BEGIN
    -- R2: defaults
    :NEW.enrollment_date := NVL(:NEW.enrollment_date, TRUNC(SYSDATE));
    :NEW.status          := NVL(:NEW.status, 'Active');

    -- Look up other tables (allowed: they are not the mutating table)
    BEGIN
        SELECT status, gpa INTO v_status, v_gpa
        FROM   students WHERE student_id = :NEW.student_id;
        SELECT course_code INTO v_code
        FROM   courses  WHERE course_id  = :NEW.course_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN NULL;  -- foreign keys report unknown student/course
    END;

    -- R3: only Active students
    IF v_status IS NOT NULL AND v_status <> 'Active' THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_student_not_active,
            'Student ' || :NEW.student_id || ' has status ' || v_status);
    END IF;

    -- R11: 500-level course needs GPA >= 3.0
    IF v_code IS NOT NULL
       AND REGEXP_LIKE(v_code, '[A-Za-z]5[0-9]{2}$')
       AND NVL(v_gpa, 0) < c_min_gpa_500 THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_gpa_too_low,
            'Student ' || :NEW.student_id || ' has GPA ' || v_gpa
            || ', ' || v_code || ' needs ' || c_min_gpa_500);
    END IF;
END trg_enrollments_before_insert;
/
SHOW ERRORS

-- ===========================================
-- TRIGGER : trg_enrollments_score
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE OF score, grade
-- Rules   : R5, R6
-- Author  : Henriette Uwamariya | ID: 29585
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_score
BEFORE INSERT OR UPDATE OF score, grade ON enrollments
FOR EACH ROW
FOLLOWS trg_enrollments_before_insert
BEGIN
    -- R6: grade changed on its own (score not in the SET clause)
    IF UPDATING('GRADE') AND NOT UPDATING('SCORE')
       AND (   :NEW.grade <> :OLD.grade
            OR (:NEW.grade IS NULL     AND :OLD.grade IS NOT NULL)
            OR (:NEW.grade IS NOT NULL AND :OLD.grade IS NULL)) THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_grade_change,
            'Enrollment ' || :OLD.enrollment_id
            || ': change the score, not the grade');
    END IF;

    -- R5: range check
    IF :NEW.score IS NOT NULL AND (:NEW.score < 0 OR :NEW.score > 100) THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_score,
            'Score ' || :NEW.score || ' is outside 0 to 100');
    END IF;

    -- R5: round the score and derive the grade
    IF :NEW.score IS NULL THEN
        :NEW.grade := NULL;
    ELSE
        :NEW.score := reg_util_pkg.round_score(:NEW.score);
        :NEW.grade := reg_util_pkg.letter_grade(:NEW.score);
    END IF;
END trg_enrollments_score;
/
SHOW ERRORS

-- ===========================================
-- TRIGGER : trg_courses_protect
-- Table   : COURSES
-- Timing  : BEFORE | Level: ROW
-- Events  : DELETE OR UPDATE OF max_students
-- Rules   : R9
-- Author  : Henriette Uwamariya | ID: 29585
-- ===========================================
CREATE OR REPLACE TRIGGER trg_courses_protect
BEFORE DELETE OR UPDATE OF max_students ON courses
FOR EACH ROW
DECLARE
    v_count NUMBER;
BEGIN
    IF DELETING THEN
        SELECT COUNT(*) INTO v_count
        FROM   enrollments WHERE course_id = :OLD.course_id;
        IF v_count > 0 THEN
            trg_support_pkg.raise_error(trg_support_pkg.c_err_course_in_use,
                :OLD.course_code || ' still has ' || v_count || ' enrollment(s)');
        END IF;
    ELSIF UPDATING THEN
        SELECT COUNT(*) INTO v_count
        FROM   enrollments
        WHERE  course_id = :OLD.course_id AND status = 'Active';
        IF :NEW.max_students < v_count THEN
            trg_support_pkg.raise_error(trg_support_pkg.c_err_capacity_too_low,
                :OLD.course_code || ' has ' || v_count
                || ' Active enrollments, new limit is ' || :NEW.max_students);
        END IF;
    END IF;
END trg_courses_protect;
/
SHOW ERRORS