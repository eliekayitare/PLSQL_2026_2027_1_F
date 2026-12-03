-- ===========================================
-- FILE    : 03_validation_triggers.sql   (Phase 2)
-- Purpose : row-level BEFORE triggers that clean and validate data
-- Run as  : lecturer, F5 (after 02)
-- Author  : Rwigamba Irakoze Corban 20251sen254
-- ===========================================
SET SERVEROUTPUT ON

-- ===========================================
-- TRIGGER : trg_students_validate
-- Table   : STUDENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE
-- Rules   : R1
-- Author  : Rwigamba Irakoze Corban 20251sen254
-- ===========================================
CREATE OR REPLACE TRIGGER trg_students_validate
BEFORE INSERT OR UPDATE ON students
FOR EACH ROW
DECLARE
  v_at PLS_INTEGER;
BEGIN
  -- clean the data
  :NEW.first_name := INITCAP(TRIM(:NEW.first_name));
  :NEW.last_name  := INITCAP(TRIM(:NEW.last_name));
  :NEW.email      := LOWER(TRIM(:NEW.email));
  :NEW.status     := NVL(:NEW.status, reg_constants_pkg.c_student_active);

  -- e-mail must contain '@' and a '.' after it
  IF :NEW.email IS NOT NULL THEN
    v_at := INSTR(:NEW.email, '@');
    IF v_at = 0 OR INSTR(:NEW.email, '.', v_at + 1) = 0 THEN
      trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,
                                  'e-mail ''' || :NEW.email || ''' is not valid');
    END IF;
  END IF;

  -- status must be one of the four allowed values
  IF :NEW.status NOT IN (reg_constants_pkg.c_student_active,
                         trg_support_pkg.c_status_inactive,
                         trg_support_pkg.c_status_suspended,
                         trg_support_pkg.c_status_graduated) THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,
                                'status ''' || :NEW.status || ''' is not allowed');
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
-- Author  :  Rwigamba Irakoze Corban 20251sen254
-- ===========================================
-- Reads STUDENTS and COURSES only (never ENROLLMENTS), so there is no
-- mutating-table error. Unknown students/courses are left to the foreign keys.
CREATE OR REPLACE TRIGGER trg_enrollments_before_insert
BEFORE INSERT ON enrollments
FOR EACH ROW
DECLARE
  v_status students.status%TYPE;
  v_gpa    students.gpa%TYPE;
  v_code   courses.course_code%TYPE;
BEGIN
  -- R2: defaults
  :NEW.enrollment_date := NVL(:NEW.enrollment_date, TRUNC(SYSDATE));
  :NEW.status          := NVL(:NEW.status, reg_constants_pkg.c_enroll_active);

  SELECT status, gpa INTO v_status, v_gpa
  FROM   students WHERE student_id = :NEW.student_id;

  SELECT course_code INTO v_code
  FROM   courses WHERE course_id = :NEW.course_id;

  -- R3: only Active students
  IF v_status <> reg_constants_pkg.c_student_active THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_student_not_active,
        'student ' || :NEW.student_id || ' is ' || v_status);
  END IF;

  -- R11: 500-level courses need GPA 3.0 (level = number in the code / 100)
  IF TRUNC(TO_NUMBER(REGEXP_SUBSTR(v_code, '[0-9]+')) / 100) * 100 = reg_constants_pkg.c_level_500
     AND NVL(v_gpa, 0) < reg_constants_pkg.c_min_gpa_500 THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_gpa_too_low,
        'student ' || :NEW.student_id || ' has GPA ' || TO_CHAR(v_gpa, 'FM0.00')
        || ', ' || v_code || ' needs ' || TO_CHAR(reg_constants_pkg.c_min_gpa_500, 'FM0.0'));
  END IF;
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    NULL;   -- unknown student or course: the foreign key rejects the row
END trg_enrollments_before_insert;
/
SHOW ERRORS TRIGGER trg_enrollments_before_insert

-- ===========================================
-- TRIGGER : trg_enrollments_score
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE OF score, grade
-- Rules   : R5, R6
-- Author  : Rwigamba Irakoze Corban 20251sen254
-- ===========================================
-- FOLLOWS makes it fire after trg_enrollments_before_insert on an INSERT,
-- so the firing order is fixed instead of left to Oracle.
CREATE OR REPLACE TRIGGER trg_enrollments_score
BEFORE INSERT OR UPDATE OF score, grade ON enrollments
FOR EACH ROW
FOLLOWS trg_enrollments_before_insert
BEGIN
  -- R6: the grade may not be changed on its own
  IF UPDATING('GRADE') AND NOT UPDATING('SCORE') THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_grade_change,
        'enrollment ' || :OLD.enrollment_id || ': change the score instead');
  END IF;

  -- R5: score range
  IF :NEW.score < reg_constants_pkg.c_score_min
     OR :NEW.score > reg_constants_pkg.c_score_max THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_score,
        'score ' || :NEW.score || ' is outside '
        || reg_constants_pkg.c_score_min || '-' || reg_constants_pkg.c_score_max);
  END IF;

  -- R5: round the score, derive the grade (NULL score -> NULL grade).
  -- Reached only on INSERTING or UPDATING('SCORE'), so the grade the
  -- user typed is always replaced by the correct one.
  :NEW.score := reg_util_pkg.round_score(:NEW.score);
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
-- Author  : Rwigamba Irakoze Corban 20251sen254
-- ===========================================
-- Reads ENROLLMENTS (another table), so no mutating-table error.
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
          :OLD.course_code || ' still has ' || v_count || ' enrollments');
    END IF;

  ELSIF UPDATING THEN
    SELECT COUNT(*) INTO v_count
    FROM   enrollments
    WHERE  course_id = :OLD.course_id
    AND    status    = reg_constants_pkg.c_enroll_active;

    IF :NEW.max_students < v_count THEN
      trg_support_pkg.raise_error(trg_support_pkg.c_err_capacity_too_low,
          :OLD.course_code || ' has ' || v_count || ' Active enrollments, '
          || :NEW.max_students || ' seats is not enough');
    END IF;
  END IF;
END trg_courses_protect;
/
SHOW ERRORS TRIGGER trg_courses_protect

SELECT trigger_name, table_name, trigger_type, triggering_event, status
FROM   user_triggers
WHERE  trigger_name IN ('TRG_STUDENTS_VALIDATE', 'TRG_ENROLLMENTS_BEFORE_INSERT',
                        'TRG_ENROLLMENTS_SCORE', 'TRG_COURSES_PROTECT')
ORDER  BY table_name, trigger_name;
