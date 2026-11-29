-- =====================================================================
-- Assignment 6 - Phase 2 : BEFORE row validation triggers
-- Author : Qketzia Mpole | ID: 29027
-- Branch : 29027_qketzia_mpole_assignment6
-- =====================================================================
SET SERVEROUTPUT ON;

-- ===========================================
-- TRIGGER : trg_students_validate
-- Table   : STUDENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE
-- Rules   : R1
-- Author  : Qketzia Mpole | ID: 29027
-- ===========================================
CREATE OR REPLACE TRIGGER trg_students_validate
BEFORE INSERT OR UPDATE ON students
FOR EACH ROW
DECLARE
  v_at  NUMBER;
  v_dot NUMBER;
BEGIN
  -- Clean and normalise values assigned by any SQL statement.
  :NEW.first_name := INITCAP(TRIM(:NEW.first_name));
  :NEW.last_name  := INITCAP(TRIM(:NEW.last_name));
  :NEW.email      := LOWER(TRIM(:NEW.email));

  IF :NEW.status IS NULL THEN
    :NEW.status := 'Active';
  ELSE
    :NEW.status := INITCAP(TRIM(:NEW.status));
  END IF;

  -- E-mail must contain '@' and a '.' after it.
  v_at  := INSTR(:NEW.email, '@');
  v_dot := CASE WHEN v_at > 0 THEN INSTR(:NEW.email, '.', v_at) ELSE 0 END;

  IF v_at = 0 OR v_dot = 0 THEN
    trg_support_pkg.raise_error(
      trg_support_pkg.c_err_invalid_student,
      'E-mail must contain @ and a dot after it: ' || NVL(:NEW.email, 'NULL'));
  END IF;

  IF :NEW.status NOT IN ('Active', 'Inactive', 'Suspended', 'Graduated') THEN
    trg_support_pkg.raise_error(
      trg_support_pkg.c_err_invalid_student,
      'Invalid student status: ' || :NEW.status);
  END IF;
END;
/

-- ===========================================
-- TRIGGER : trg_enrollments_before_insert
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT
-- Rules   : R2, R3, R11
-- Author  : Qketzia Mpole | ID: 29027
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_before_insert
BEFORE INSERT ON enrollments
FOR EACH ROW
DECLARE
  v_status students.status%TYPE;
  v_gpa    students.gpa%TYPE;
  v_code   courses.course_code%TYPE;
BEGIN
  -- R2 : defaults
  IF :NEW.enrollment_date IS NULL THEN
    :NEW.enrollment_date := TRUNC(SYSDATE);
  END IF;
  IF :NEW.status IS NULL THEN
    :NEW.status := 'Active';
  END IF;

  -- Foreign keys already reject unknown ids; do not repeat that check.
  BEGIN
    SELECT s.status, s.gpa, c.course_code
    INTO   v_status, v_gpa, v_code
    FROM   students s, courses c
    WHERE  s.student_id = :NEW.student_id
    AND    c.course_id  = :NEW.course_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      v_status := NULL;
      v_gpa    := NULL;
      v_code   := NULL;
  END;

  -- R3 : only Active students
  IF v_status IS NOT NULL AND v_status <> 'Active' THEN
    trg_support_pkg.raise_error(
      trg_support_pkg.c_err_student_not_active,
      'Student ' || :NEW.student_id || ' has status ' || v_status);
  END IF;

  -- R11 : 500-level courses need GPA >= 3.0
  IF v_code IS NOT NULL
     AND SUBSTR(v_code, -3, 1) = '5'
     AND NVL(v_gpa, 0) < 3.0 THEN
    trg_support_pkg.raise_error(
      trg_support_pkg.c_err_gpa_too_low,
      'Student ' || :NEW.student_id || ' GPA ' || NVL(TO_CHAR(v_gpa), 'NULL') ||
      ' is below 3.0 for ' || v_code);
  END IF;
END;
/

-- ===========================================
-- TRIGGER : trg_enrollments_score
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE OF score, grade
-- Rules   : R5, R6
-- Author  : Qketzia Mpole | ID: 29027
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_score
BEFORE INSERT OR UPDATE OF score, grade ON enrollments
FOR EACH ROW
BEGIN
  -- R6 : a grade-only change is forbidden.
  IF NOT INSERTING
     AND UPDATING('GRADE')
     AND NOT UPDATING('SCORE') THEN
    trg_support_pkg.raise_error(
      trg_support_pkg.c_err_grade_change,
      'Enrollment ' || NVL(:NEW.enrollment_id, :OLD.enrollment_id) ||
      ': grade may only change when score changes');
  END IF;

  IF :NEW.score IS NOT NULL THEN
    -- R5 : range check.
    IF :NEW.score < 0 OR :NEW.score > 100 THEN
      trg_support_pkg.raise_error(
        trg_support_pkg.c_err_invalid_score,
        'Score ' || :NEW.score || ' is outside 0..100');
    END IF;

    -- R5 : round and always derive the grade from the A5 utility package.
    :NEW.score := reg_util_pkg.round_score(:NEW.score);
    :NEW.grade := reg_util_pkg.letter_grade(:NEW.score);
  ELSE
    :NEW.grade := NULL;
  END IF;
END;
/

-- ===========================================
-- TRIGGER : trg_courses_protect
-- Table   : COURSES
-- Timing  : BEFORE | Level: ROW
-- Events  : DELETE OR UPDATE OF max_students
-- Rules   : R9
-- Author  : Qketzia Mpole | ID: 29027
-- ===========================================
CREATE OR REPLACE TRIGGER trg_courses_protect
BEFORE DELETE OR UPDATE OF max_students ON courses
FOR EACH ROW
DECLARE
  v_count NUMBER;
  v_code  VARCHAR2(10) := NVL(:NEW.course_code, :OLD.course_code);
BEGIN
  IF DELETING THEN
    SELECT COUNT(*)
    INTO   v_count
    FROM   enrollments
    WHERE  course_id = :OLD.course_id;

    IF v_count > 0 THEN
      trg_support_pkg.raise_error(
        trg_support_pkg.c_err_course_in_use,
        'Course ' || v_code || ' has ' || v_count || ' enrollment(s)');
    END IF;

  ELSIF UPDATING('MAX_STUDENTS') THEN
    SELECT COUNT(*)
    INTO   v_count
    FROM   enrollments
    WHERE  course_id = :NEW.course_id
    AND    status    = 'Active';

    IF NVL(:NEW.max_students, 0) < v_count THEN
      trg_support_pkg.raise_error(
        trg_support_pkg.c_err_capacity_too_low,
        'Course ' || v_code || ' has ' || v_count ||
        ' Active enrollments; max_students = ' || :NEW.max_students);
    END IF;
  END IF;
END;
/
