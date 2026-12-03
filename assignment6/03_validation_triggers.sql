-- ============================================================
-- Assignment 6 | Phase 2 : Row-level validation triggers (BEFORE)
-- Author   : Uwera Justine| ID: 28866
-- ============================================================

-- ===========================================
-- TRIGGER : trg_students_validate
-- Table   : STUDENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE
-- Rules   : R1
-- Author  :Uwera  Justine | ID:288866
-- ===========================================
CREATE OR REPLACE TRIGGER trg_students_validate
BEFORE INSERT OR UPDATE ON students
FOR EACH ROW
DECLARE
  v_at PLS_INTEGER;
BEGIN
  -- clean the values
  :NEW.first_name := INITCAP(TRIM(:NEW.first_name));
  :NEW.last_name  := INITCAP(TRIM(:NEW.last_name));
  :NEW.email      := LOWER(TRIM(:NEW.email));

  -- default status
  IF :NEW.status IS NULL THEN
    :NEW.status := 'Active';
  END IF;

  -- status must be one of the four allowed values
  IF :NEW.status NOT IN ('Active', 'Inactive', 'Suspended', 'Graduated') THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,
                                'status ''' || :NEW.status || ''' is not allowed');
  END IF;

  -- e-mail (when given) needs a '@' and a '.' after it
  IF :NEW.email IS NOT NULL THEN
    v_at := INSTR(:NEW.email, '@');
    IF v_at < 2 OR INSTR(:NEW.email, '.', v_at + 1) = 0 THEN
      trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,
                                  'e-mail ''' || :NEW.email || ''' is not valid');
    END IF;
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
-- Author  :Uwera  Justine | ID:288866
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_before_insert
BEFORE INSERT ON enrollments
FOR EACH ROW
DECLARE
  c_min_gpa_500 CONSTANT NUMBER := 3.0;
  v_found       BOOLEAN := TRUE;
  v_status      students.status%TYPE;
  v_gpa         students.gpa%TYPE;
  v_code        courses.course_code%TYPE;
BEGIN
  -- R2: defaults
  IF :NEW.enrollment_date IS NULL THEN
    :NEW.enrollment_date := TRUNC(SYSDATE);
  END IF;
  IF :NEW.status IS NULL THEN
    :NEW.status := 'Active';
  END IF;

  -- look up the student (unknown ids are left to the foreign key)
  BEGIN
    SELECT status, gpa INTO v_status, v_gpa
    FROM   students
    WHERE  student_id = :NEW.student_id;
  EXCEPTION WHEN NO_DATA_FOUND THEN
    v_found := FALSE;
  END;

  IF v_found THEN
    -- R3: only Active students
    IF v_status IS NULL OR v_status <> 'Active' THEN
      trg_support_pkg.raise_error(trg_support_pkg.c_err_student_not_active,
        'student ' || :NEW.student_id || ' has status ' || NVL(v_status, 'NULL'));
    END IF;

    -- R11: 500-level courses need GPA >= 3.0
    BEGIN
      SELECT course_code INTO v_code
      FROM   courses
      WHERE  course_id = :NEW.course_id;
    EXCEPTION WHEN NO_DATA_FOUND THEN
      v_code := NULL;   -- unknown course: the foreign key will reject it
    END;

    IF v_code IS NOT NULL
       AND REGEXP_LIKE(v_code, '^[A-Za-z]+5[0-9]{2}$')
       AND NVL(v_gpa, 0) < c_min_gpa_500 THEN
      trg_support_pkg.raise_error(trg_support_pkg.c_err_gpa_too_low,
        v_code || ' needs GPA ' || c_min_gpa_500 || ', student has ' || NVL(TO_CHAR(v_gpa), 'no GPA'));
    END IF;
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
-- Author  :Uwera  Justine | ID:288866
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_score
BEFORE INSERT OR UPDATE OF score, grade ON enrollments
FOR EACH ROW
BEGIN
  -- R6: grade named in the SET clause but score not named
  IF UPDATING('GRADE') AND NOT UPDATING('SCORE') THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_grade_change,
                                'enrollment ' || :OLD.enrollment_id);
  END IF;

  -- R5: range check on the value supplied
  IF :NEW.score IS NOT NULL AND (:NEW.score < 0 OR :NEW.score > 100) THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_score,
                                'score ' || :NEW.score || ' is outside 0 to 100');
  END IF;

  -- R5: round, then derive the grade (NULL score -> NULL grade)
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
-- Author  :Uwera  Justine | ID:288866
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
        :OLD.course_code || ' has ' || v_count || ' enrollment(s)');
    END IF;

  ELSIF UPDATING THEN
    SELECT COUNT(*) INTO v_count
    FROM   enrollments
    WHERE  course_id = :OLD.course_id
    AND    status    = 'Active';

    IF :NEW.max_students < v_count THEN
      trg_support_pkg.raise_error(trg_support_pkg.c_err_capacity_too_low,
        :OLD.course_code || ' has ' || v_count || ' active enrollment(s), new limit is ' || :NEW.max_students);
    END IF;
  END IF;
END trg_courses_protect;
/
SHOW ERRORS
