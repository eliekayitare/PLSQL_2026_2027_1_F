-- ============================================================
-- Assignment 6 | Phase 2 : Row-level validation triggers (BEFORE)
-- Author   : Uwera Justine | ID: 28866
-- ============================================================

-- ============================================================
-- TRIGGER : trg_students_validate
-- Purpose : Normalize student names/email and validate status/email format
-- Table   : STUDENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE
-- Rules   : R1
-- Author  : Uwera Justine | ID: 28866
-- ============================================================
CREATE OR REPLACE TRIGGER trg_students_validate
BEFORE INSERT OR UPDATE ON students
FOR EACH ROW
DECLARE
  v_at PLS_INTEGER;
BEGIN
  -- Clean and normalize text values
  :NEW.first_name := INITCAP(TRIM(:NEW.first_name));
  :NEW.last_name  := INITCAP(TRIM(:NEW.last_name));
  :NEW.email      := LOWER(TRIM(:NEW.email));

  -- Default status when omitted
  IF :NEW.status IS NULL THEN
    :NEW.status := 'Active';
  END IF;

  -- Status must be one of the four allowed values
  IF :NEW.status NOT IN ('Active', 'Inactive', 'Suspended', 'Graduated') THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,
                                'status ''' || :NEW.status || ''' is not allowed');
  END IF;

  -- E-mail (when provided) must contain '@' and a '.' after '@'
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

-- ============================================================
-- TRIGGER : trg_enrollments_before_insert
-- Purpose : Apply enrollment defaults and enforce Active status and 500-level GPA rules
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT
-- Rules   : R2, R3, R11
-- Author  : Uwera Justine | ID: 28866
-- ============================================================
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
  -- R2: Default enrollment_date and status
  IF :NEW.enrollment_date IS NULL THEN
    :NEW.enrollment_date := TRUNC(SYSDATE);
  END IF;
  IF :NEW.status IS NULL THEN
    :NEW.status := 'Active';
  END IF;

  -- Look up the student (unknown IDs are left to the foreign key constraint)
  BEGIN
    SELECT status, gpa INTO v_status, v_gpa
    FROM   students
    WHERE  student_id = :NEW.student_id;
  EXCEPTION WHEN NO_DATA_FOUND THEN
    v_found := FALSE;
  END;

  IF v_found THEN
    -- R3: Only Active students may enroll
    IF v_status IS NULL OR v_status <> 'Active' THEN
      trg_support_pkg.raise_error(trg_support_pkg.c_err_student_not_active,
        'student ' || :NEW.student_id || ' has status ' || NVL(v_status, 'NULL'));
    END IF;

    -- R11: 500-level courses require GPA >= 3.0
    BEGIN
      SELECT course_code INTO v_code
      FROM   courses
      WHERE  course_id = :NEW.course_id;
    EXCEPTION WHEN NO_DATA_FOUND THEN
      v_code := NULL; -- Unknown course: the foreign key will reject it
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

-- ============================================================
-- TRIGGER : trg_enrollments_score
-- Purpose : Block direct grade edits, validate score bounds, round score & derive grade
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE OF score, grade
-- Rules   : R5, R6
-- Author  : Uwera Justine | ID: 28866
-- ============================================================
CREATE OR REPLACE TRIGGER trg_enrollments_score
BEFORE INSERT OR UPDATE OF score, grade ON enrollments
FOR EACH ROW
BEGIN
  -- R6: Reject direct grade update when score is not updated
  IF UPDATING('GRADE') AND NOT UPDATING('SCORE') THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_grade_change,
                                'enrollment ' || :OLD.enrollment_id);
  END IF;

  -- R5: Range check on score (0 to 100)
  IF :NEW.score IS NOT NULL AND (:NEW.score < 0 OR :NEW.score > 100) THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_score,
                                'score ' || :NEW.score || ' is outside 0 to 100');
  END IF;

  -- R5: Round to nearest 0.5, then derive letter grade (NULL score -> NULL grade)
  IF :NEW.score IS NULL THEN
    :NEW.grade := NULL;
  ELSE
    :NEW.score := reg_util_pkg.round_score(:NEW.score);
    :NEW.grade := reg_util_pkg.letter_grade(:NEW.score);
  END IF;
END trg_enrollments_score;
/
SHOW ERRORS

-- ============================================================
-- TRIGGER : trg_courses_protect
-- Purpose : Prevent deletion of courses with enrollments or shrinking max_students below active count
-- Table   : COURSES
-- Timing  : BEFORE | Level: ROW
-- Events  : DELETE OR UPDATE OF max_students
-- Rules   : R9
-- Author  : Uwera Justine | ID: 28866
-- ============================================================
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
