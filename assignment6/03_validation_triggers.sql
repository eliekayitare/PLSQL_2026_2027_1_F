-- ===========================================
-- Assignment 6 - Phase 2 : Row-level validation triggers (BEFORE)
-- Author : Ingabire Alicia | ID: 20251SEN126
-- ===========================================
SET SERVEROUTPUT ON SIZE UNLIMITED

-- ===========================================
-- TRIGGER : trg_students_validate
-- Table   : STUDENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE
-- Rules   : R1
-- Author  : Ingabire Alicia | ID: 20251SEN126
-- ===========================================
CREATE OR REPLACE TRIGGER trg_students_validate
BEFORE INSERT OR UPDATE ON students
FOR EACH ROW
DECLARE
  v_at PLS_INTEGER;
BEGIN
  -- clean the values (assigning to :NEW changes what is stored)
  :NEW.first_name := INITCAP(TRIM(:NEW.first_name));
  :NEW.last_name := INITCAP(TRIM(:NEW.last_name));
  :NEW.email := LOWER(TRIM(:NEW.email));

  IF :NEW.status IS NULL THEN
    :NEW.status := reg_constants_pkg.c_student_active;
  END IF;

  -- e-mail needs an '@' and a '.' after it (a missing e-mail is allowed)
  IF :NEW.email IS NOT NULL THEN
    v_at := INSTR(:NEW.email, '@');
    IF v_at = 0 OR INSTR(:NEW.email, '.', v_at + 1) = 0 THEN
      trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,
                                  'Invalid e-mail: ' || :NEW.email);
    END IF;
  END IF;

  IF :NEW.status NOT IN (reg_constants_pkg.c_student_active,
                         'Inactive', 'Suspended', 'Graduated') THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,
                                'Invalid status: ' || :NEW.status);
  END IF;
END trg_students_validate;
/
SHOW ERRORS TRIGGER trg_students_validate

-- ===========================================
-- TRIGGER : trg_enrollments_before_insert
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT
-- Rules   : R2, R3, R11
-- Author  : Ingabire Alicia | ID: 20251SEN126
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_before_insert
BEFORE INSERT ON enrollments
FOR EACH ROW
DECLARE
  v_status students.status%TYPE;
  v_gpa    students.gpa%TYPE;
  v_code   courses.course_code%TYPE;
BEGIN
  -- R2: defaults
  IF :NEW.enrollment_date IS NULL THEN
    :NEW.enrollment_date := SYSDATE;
  END IF;
  IF :NEW.status IS NULL THEN
    :NEW.status := reg_constants_pkg.c_enroll_active;
  END IF;

  BEGIN
    SELECT status, gpa INTO v_status, v_gpa
    FROM   students
    WHERE  student_id = :NEW.student_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RETURN;
  END;

  -- R3: only Active students
  IF v_status IS NULL OR v_status <> reg_constants_pkg.c_student_active THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_student_not_active,
                                'Student ' || :NEW.student_id || ' is ' || NVL(v_status, 'without status'));
  END IF;

  BEGIN
    SELECT course_code INTO v_code
    FROM   courses
    WHERE  course_id = :NEW.course_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RETURN;
  END;

  -- R11: 500-level courses need a minimum GPA
  IF TO_NUMBER(REGEXP_SUBSTR(v_code, '[0-9]+')) >= reg_constants_pkg.c_advanced_level
     AND NVL(v_gpa, 0) < reg_constants_pkg.c_min_gpa_500 THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_gpa_too_low,
                                v_code || ' needs a GPA of ' || TO_CHAR(reg_constants_pkg.c_min_gpa_500, 'FM0.0')
                                || ', student has ' || NVL(TO_CHAR(v_gpa, 'FM0.00'), 'none'));
  END IF;
END trg_enrollments_before_insert;
/
SHOW ERRORS TRIGGER trg_enrollments_before_insert

-- ===========================================
-- TRIGGER : trg_enrollments_score
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE OF score, grade
-- Rules   : R5, R6
-- Author  : Ingabire Alicia | ID: 20251SEN126
-- Note    : FOLLOWS the trigger above so the order is always the same
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_score
BEFORE INSERT OR UPDATE OF score, grade ON enrollments
FOR EACH ROW
FOLLOWS trg_enrollments_before_insert
BEGIN
  -- R6: grade named in the UPDATE without the score
  IF UPDATING('GRADE') AND NOT UPDATING('SCORE') THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_grade_change,
                                'Change the score, not the grade (enrollment ' || :NEW.enrollment_id || ')');
  END IF;

  IF :NEW.score IS NOT NULL THEN
    -- R5: range check, then rounding
    IF :NEW.score < reg_constants_pkg.c_score_min
       OR :NEW.score > reg_constants_pkg.c_score_max THEN
      trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_score,
                                  'Score ' || :NEW.score || ' must be between '
                                  || reg_constants_pkg.c_score_min || ' and '
                                  || reg_constants_pkg.c_score_max);
    END IF;
    :NEW.score := reg_util_pkg.round_score(:NEW.score);
  END IF;

  -- R5: the grade is always derived from the score 
  :NEW.grade := reg_util_pkg.letter_grade(:NEW.score);
END trg_enrollments_score;
/
SHOW ERRORS TRIGGER trg_enrollments_score

-- ===========================================
-- TRIGGER : trg_courses_protect
-- Table   : COURSES
-- Timing  : BEFORE | Level: ROW
-- Events  : DELETE OR UPDATE OF max_students
-- Rules   : R9
-- Author  : Ingabire Alicia | ID: 20251SEN126
-- ===========================================
CREATE OR REPLACE TRIGGER trg_courses_protect
BEFORE DELETE OR UPDATE OF max_students ON courses
FOR EACH ROW
DECLARE
  v_count NUMBER;
BEGIN
  IF DELETING THEN
    SELECT COUNT(*) INTO v_count
    FROM   enrollments
    WHERE  course_id = :OLD.course_id;

    IF v_count > 0 THEN
      trg_support_pkg.raise_error(trg_support_pkg.c_err_course_in_use,
                                  :OLD.course_code || ' still has ' || v_count || ' enrollment(s)');
    END IF;

  ELSIF UPDATING THEN
    SELECT COUNT(*) INTO v_count
    FROM   enrollments
    WHERE  course_id = :OLD.course_id
    AND    status = reg_constants_pkg.c_enroll_active;

    IF :NEW.max_students < v_count THEN
      trg_support_pkg.raise_error(trg_support_pkg.c_err_capacity_too_low,
                                  :OLD.course_code || ': new maximum ' || :NEW.max_students
                                  || ' is below ' || v_count || ' Active enrollments');
    END IF;
  END IF;
END trg_courses_protect;
/
SHOW ERRORS TRIGGER trg_courses_protect