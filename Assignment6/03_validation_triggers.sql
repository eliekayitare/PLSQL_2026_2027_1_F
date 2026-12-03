-- ============================================================
-- INSY 8311 - Assignment 6 : Guarding the Registrar Data
-- File    : 03_validation_triggers.sql   (Phase 2)
-- Author  : Munezero Sandra | ID: 28759
-- Purpose : the four BEFORE row-level validation triggers
-- Note    : no COMMIT / ROLLBACK and no typed error numbers in any trigger;
--           every error goes through trg_support_pkg.raise_error
-- ============================================================
SET SERVEROUTPUT ON SIZE UNLIMITED

-- ===========================================
-- TRIGGER : trg_students_validate
-- Table   : STUDENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE
-- Rules   : R1
-- Author  : [Your Name] | ID: [Your ID]
-- ===========================================
-- Purpose : clean names and e-mail by assigning to :NEW, give a missing
--           status the value 'Active', reject an invalid e-mail or status.
CREATE OR REPLACE TRIGGER trg_students_validate
BEFORE INSERT OR UPDATE ON students
FOR EACH ROW
DECLARE
  v_at PLS_INTEGER;   
BEGIN
  :NEW.first_name := INITCAP(TRIM(:NEW.first_name));
  :NEW.last_name  := INITCAP(TRIM(:NEW.last_name));
  :NEW.email      := LOWER(TRIM(:NEW.email));
  :NEW.status     := TRIM(:NEW.status);

  IF :NEW.status IS NULL THEN
    :NEW.status := 'Active';
  END IF;

  -- E-mail must contain '@' and a '.' somewhere after it
  v_at := INSTR(:NEW.email, '@');
  IF :NEW.email IS NULL
     OR v_at = 0
     OR INSTR(:NEW.email, '.', v_at + 1) = 0 THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,
                                'invalid e-mail address ''' || :NEW.email || '''');
  END IF;

  -- Status must be one of the four allowed values
  IF :NEW.status NOT IN ('Active', 'Inactive', 'Suspended', 'Graduated') THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,
                                'invalid status ''' || :NEW.status || '''');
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
-- Author  : Munezero Sandra | ID: 28759
-- ===========================================
-- Purpose : default date and status (R2); only Active students (R3);
--           500-level courses need GPA >= 3.0 (R11).
-- Note    : it reads STUDENTS and COURSES (other tables) so there is no
--           mutating-table problem. The capacity rule (R4) is NOT here:
--           it would have to read ENROLLMENTS itself (see README question 1).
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
    :NEW.status := 'Active';
  END IF;

  -- Look up the student and the course. MAX() returns NULL instead of raising
  -- NO_DATA_FOUND when the id does not exist, so an unknown student/course is
  -- left to the foreign keys (which give the normal ORA-02291 error).
  SELECT MAX(status), MAX(gpa)
    INTO v_status, v_gpa
    FROM students
   WHERE student_id = :NEW.student_id;

  SELECT MAX(course_code)
    INTO v_code
    FROM courses
   WHERE course_id = :NEW.course_id;

  -- R3: only Active students may be enrolled
  IF v_status IS NOT NULL AND v_status <> 'Active' THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_student_not_active,
                                'student ' || :NEW.student_id || ' has status ' || v_status);
  END IF;

  -- R11: 500-level course (code ends in 5xx, e.g. CS501) needs GPA >= 3.0
  IF v_code IS NOT NULL
     AND REGEXP_LIKE(v_code, '5[0-9]{2}$')
     AND v_gpa < trg_support_pkg.c_min_gpa_500_level THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_gpa_too_low,
                                v_code || ' requires a GPA of at least '
                                || trg_support_pkg.c_min_gpa_500_level
                                || ' (student ' || :NEW.student_id || ' has ' || v_gpa || ')');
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
-- Author  : Munezero Sandra | ID: 28759
-- ===========================================
-- Purpose : the grade is always derived from the score; a grade can never be
--           changed on its own.
-- Note    : FOLLOWS makes the firing order for an INSERT certain:
--           trg_enrollments_before_insert first, then this trigger.
CREATE OR REPLACE TRIGGER trg_enrollments_score
BEFORE INSERT OR UPDATE OF score, grade ON enrollments
FOR EACH ROW
FOLLOWS trg_enrollments_before_insert
BEGIN
  -- R6: UPDATE that touches GRADE but not SCORE
  IF UPDATING('GRADE') AND NOT UPDATING('SCORE') THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_grade_change,
                                'enrollment ' || :OLD.enrollment_id
                                || ': change the score, the grade follows automatically');
  END IF;

  -- R5: on every INSERT, and on every UPDATE of the score, derive the grade.
  -- (A grade typed by the user on an INSERT is simply replaced.)
  IF INSERTING OR UPDATING('SCORE') THEN
    IF :NEW.score IS NULL THEN
      :NEW.grade := NULL;
    ELSE
      IF :NEW.score < 0 OR :NEW.score > 100 THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_score,
                                    'score ' || :NEW.score || ' is not between 0 and 100');
      END IF;
      :NEW.score := reg_util_pkg.round_score(:NEW.score);
      :NEW.grade := reg_util_pkg.letter_grade(:NEW.score);
    END IF;
  END IF;
END trg_enrollments_score;
/
SHOW ERRORS TRIGGER trg_enrollments_score

-- ===========================================
-- TRIGGER : trg_courses_protect
-- Table   : COURSES
-- Timing  : BEFORE | Level: ROW
-- Events  : DELETE OR UPDATE OF max_students
-- Rules   : R9
-- Author  : Munezero Sandra | ID: 28759
-- ===========================================
-- Purpose : a course that still has enrollments cannot be deleted (clear
--           message instead of ORA-02292), and max_students cannot go below
--           the current number of Active enrollments.
CREATE OR REPLACE TRIGGER trg_courses_protect
BEFORE DELETE OR UPDATE OF max_students ON courses
FOR EACH ROW
DECLARE
  v_count NUMBER;
BEGIN
  IF DELETING THEN
    SELECT COUNT(*)
      INTO v_count
      FROM enrollments
     WHERE course_id = :OLD.course_id;

    IF v_count > 0 THEN
      trg_support_pkg.raise_error(trg_support_pkg.c_err_course_in_use,
                                  :OLD.course_code || ' still has ' || v_count
                                  || ' enrollment(s)');
    END IF;

  ELSIF UPDATING THEN
    SELECT COUNT(*)
      INTO v_count
      FROM enrollments
     WHERE course_id = :OLD.course_id
       AND status = 'Active';

    IF :NEW.max_students < v_count THEN
      trg_support_pkg.raise_error(trg_support_pkg.c_err_capacity_too_low,
                                  :OLD.course_code || ': new capacity ' || :NEW.max_students
                                  || ' is below the ' || v_count || ' active enrollment(s)');
    END IF;
  END IF;
END trg_courses_protect;
/
SHOW ERRORS TRIGGER trg_courses_protect
