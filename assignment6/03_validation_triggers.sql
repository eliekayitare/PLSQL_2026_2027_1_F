--Phase 2 – 03_validation_triggers.sql--
-- ===========================================
-- TRIGGER : trg_students_validate
-- Table   : STUDENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE
-- Rules   : R1
-- Author  : [Your Name] | ID: [Your ID]
-- ===========================================
CREATE OR REPLACE TRIGGER trg_students_validate
BEFORE INSERT OR UPDATE ON students
FOR EACH ROW
BEGIN
  :NEW.first_name := INITCAP(TRIM(:NEW.first_name));
  :NEW.last_name  := INITCAP(TRIM(:NEW.last_name));
  :NEW.email      := LOWER(TRIM(:NEW.email));
  :NEW.status     := NVL(TRIM(:NEW.status), 'Active');

  IF :NEW.email IS NULL
     OR INSTR(:NEW.email, '@') < 2
     OR INSTR(:NEW.email, '.', INSTR(:NEW.email, '@') + 1) = 0 THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,
                                'invalid e-mail ' || :NEW.email);
  END IF;
  IF :NEW.status NOT IN ('Active','Inactive','Suspended','Graduated') THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,
                                'invalid status ' || :NEW.status);
  END IF;
END;
/
-- TRIGGER : trg_enrollments_before_insert | ENROLLMENTS | BEFORE | ROW | INSERT | R2, R3, R11
CREATE OR REPLACE TRIGGER trg_enrollments_before_insert
BEFORE INSERT ON enrollments
FOR EACH ROW
DECLARE
  c_min_gpa_500 CONSTANT NUMBER := 3.0;
  v_status students.status%TYPE;
  v_gpa    students.gpa%TYPE;
  v_code   courses.course_code%TYPE;
BEGIN
  :NEW.enrollment_date := NVL(:NEW.enrollment_date, TRUNC(SYSDATE));
  :NEW.status          := NVL(:NEW.status, 'Active');

  BEGIN
    SELECT status, gpa INTO v_status, v_gpa FROM students WHERE student_id = :NEW.student_id;
    SELECT course_code INTO v_code FROM courses WHERE course_id = :NEW.course_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN RETURN;   -- let the foreign keys report unknown IDs
  END;

  IF v_status <> 'Active' THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_student_not_active,
                                'student ' || :NEW.student_id || ' is ' || v_status);
  END IF;
  IF REGEXP_LIKE(v_code, '5[0-9]{2}$') AND NVL(v_gpa, 0) < c_min_gpa_500 THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_gpa_too_low,
                                v_code || ' needs GPA ' || c_min_gpa_500 || ', student has ' || v_gpa);
  END IF;
END;
/
-- TRIGGER : trg_enrollments_score | ENROLLMENTS | BEFORE | ROW | INSERT OR UPDATE OF score, grade | R5, R6
CREATE OR REPLACE TRIGGER trg_enrollments_score
BEFORE INSERT OR UPDATE OF score, grade ON enrollments
FOR EACH ROW
BEGIN
  -- R6: grade changed while score did not
  IF UPDATING('GRADE')
     AND DECODE(:NEW.grade, :OLD.grade, 0, 1) = 1
     AND DECODE(:NEW.score, :OLD.score, 0, 1) = 0 THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_grade_change,
                                'change the score, not the grade');
  END IF;

  -- R5
  IF :NEW.score IS NULL THEN
    :NEW.grade := NULL;
  ELSE
    IF :NEW.score NOT BETWEEN 0 AND 100 THEN
      trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_score,
                                  'score ' || :NEW.score || ' is outside 0-100');
    END IF;
    :NEW.score := reg_util_pkg.round_score(:NEW.score);
    :NEW.grade := reg_util_pkg.letter_grade(:NEW.score);
  END IF;
END;
/
-- TRIGGER : trg_courses_protect | COURSES | BEFORE | ROW | DELETE OR UPDATE OF max_students | R9
CREATE OR REPLACE TRIGGER trg_courses_protect
BEFORE DELETE OR UPDATE OF max_students ON courses
FOR EACH ROW
DECLARE
  v_total  PLS_INTEGER;
  v_active PLS_INTEGER;
BEGIN
  IF DELETING THEN
    SELECT COUNT(*) INTO v_total FROM enrollments WHERE course_id = :OLD.course_id;
    IF v_total > 0 THEN
      trg_support_pkg.raise_error(trg_support_pkg.c_err_course_in_use,
                                  :OLD.course_code || ' has ' || v_total || ' enrollments');
    END IF;
  ELSIF UPDATING THEN
    SELECT COUNT(*) INTO v_active FROM enrollments
    WHERE course_id = :OLD.course_id AND status = 'Active';
    IF :NEW.max_students < v_active THEN
      trg_support_pkg.raise_error(trg_support_pkg.c_err_capacity_too_low,
        :OLD.course_code || ': ' || v_active || ' active enrollments, new max ' || :NEW.max_students);
    END IF;
  END IF;
END;
/