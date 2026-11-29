-- ===========================================
-- Assignment 6 - Phase 2: BEFORE row-level validation triggers
-- Author : Kamikazi Carmen Mignonne | ID: 28848
-- ===========================================

-- ===========================================
-- TRIGGER : trg_students_validate
-- Table   : STUDENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE
-- Rules   : R1
-- Author  : Kamikazi Carmen Mignonne | ID: 28848
-- ===========================================
CREATE OR REPLACE TRIGGER trg_students_validate
BEFORE INSERT OR UPDATE ON students
FOR EACH ROW
BEGIN

  -- R1: clean names and e-mail
  :NEW.first_name := INITCAP(TRIM(:NEW.first_name));
  :NEW.last_name  := INITCAP(TRIM(:NEW.last_name));
  :NEW.email      := LOWER(TRIM(:NEW.email));

  IF :NEW.status IS NULL THEN
    :NEW.status := 'Active';
  END IF;

  -- R1: e-mail needs '@' and a '.' after it
  IF :NEW.email IS NOT NULL THEN
    IF INSTR(:NEW.email, '@') = 0
       OR INSTR(:NEW.email, '.', INSTR(:NEW.email, '@') + 1) = 0 THEN
      trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,
                                  'invalid e-mail ' || :NEW.email);
    END IF;
  END IF;

  -- R1: only the four allowed statuses
  IF :NEW.status NOT IN ('Active', 'Inactive', 'Suspended', 'Graduated') THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,
                                'invalid status ' || :NEW.status);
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
-- Author  : Kamikazi Carmen Mignonne | ID: 28848
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_before_insert
BEFORE INSERT ON enrollments
FOR EACH ROW
DECLARE
  v_status      students.status%TYPE;
  v_gpa         students.gpa%TYPE;
  v_course_code courses.course_code%TYPE;
BEGIN

  -- R2: default date and status
  IF :NEW.enrollment_date IS NULL THEN
    :NEW.enrollment_date := TRUNC(SYSDATE);
  END IF;
  IF :NEW.status IS NULL THEN
    :NEW.status := 'Active';
  END IF;

  -- Student status and GPA (foreign keys already reject unknown ids)
  BEGIN
    SELECT status, gpa INTO v_status, v_gpa
    FROM   students
    WHERE  student_id = :NEW.student_id;
  EXCEPTION WHEN NO_DATA_FOUND THEN
    RETURN;
  END;

  -- Course code, to recognise 500-level courses
  BEGIN
    SELECT course_code INTO v_course_code
    FROM   courses
    WHERE  course_id = :NEW.course_id;
  EXCEPTION WHEN NO_DATA_FOUND THEN
    RETURN;
  END;

  -- R3: only Active students may enroll
  IF NVL(v_status, 'x') <> 'Active' THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_student_not_active,
      'student ' || :NEW.student_id || ' has status ' || NVL(v_status, 'NULL'));
  END IF;

  -- R11: 500-level course (number starts with 5) needs GPA >= 3.0
  IF REGEXP_LIKE(v_course_code, '^[A-Za-z]+5[0-9]{2}$')
     AND NVL(v_gpa, 0) < 3.0 THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_gpa_too_low,
      'student ' || :NEW.student_id || ' has GPA ' || NVL(TO_CHAR(v_gpa), 'NULL') ||
      ', course ' || v_course_code || ' needs 3.0');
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
-- Author  : Kamikazi Carmen Mignonne | ID: 28848
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_score
BEFORE INSERT OR UPDATE OF score, grade ON enrollments
FOR EACH ROW
FOLLOWS trg_enrollments_before_insert
BEGIN

  -- R6: the grade cannot change on its own
  IF UPDATING('GRADE')
     AND NVL(:NEW.grade, '~') <> NVL(:OLD.grade, '~')
     AND NVL(:NEW.score, -1)  =  NVL(:OLD.score, -1) THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_grade_change,
      'enrollment ' || :OLD.enrollment_id || ': change the score instead');
  END IF;

  -- R5: validate, round to 0.5 and derive the grade from the score
  IF INSERTING OR UPDATING('SCORE') OR UPDATING('GRADE') THEN
    IF :NEW.score IS NULL THEN
      :NEW.grade := NULL;
    ELSE
      IF :NEW.score < 0 OR :NEW.score > 100 THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_score,
          'score ' || :NEW.score || ' is outside 0 to 100');
      END IF;
      :NEW.score := reg_util_pkg.round_score(:NEW.score);
      :NEW.grade := reg_util_pkg.letter_grade(:NEW.score);
    END IF;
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
-- Author  : Kamikazi Carmen Mignonne | ID: 28848
-- ===========================================
CREATE OR REPLACE TRIGGER trg_courses_protect
BEFORE DELETE OR UPDATE OF max_students ON courses
FOR EACH ROW
DECLARE
  v_count PLS_INTEGER;
BEGIN
  -- R9: a course with enrollments cannot be deleted
  IF DELETING THEN
    SELECT COUNT(*) INTO v_count
    FROM   enrollments
    WHERE  course_id = :OLD.course_id;

    IF v_count > 0 THEN
      trg_support_pkg.raise_error(trg_support_pkg.c_err_course_in_use,
        :OLD.course_code || ' has ' || v_count || ' enrollment(s)');
    END IF;

  -- R9: max_students cannot go below the Active enrollments
  ELSIF UPDATING THEN
    SELECT COUNT(*) INTO v_count
    FROM   enrollments
    WHERE  course_id = :NEW.course_id
    AND    status = 'Active';

    IF :NEW.max_students < v_count THEN
      trg_support_pkg.raise_error(trg_support_pkg.c_err_capacity_too_low,
        :OLD.course_code || ' has ' || v_count || ' Active enrollments, new limit is '
        || :NEW.max_students);
    END IF;
  END IF;
END trg_courses_protect;
/
SHOW ERRORS
