
-- TRIGGER : trg_students_validate
-- Table : STUDENTS
-- Timing : BEFORE | Level: ROW
-- Events : INSERT OR UPDATE
-- Rules : R1
-- Author : Uwase Quesie | ID: 29208

CREATE OR REPLACE TRIGGER trg_students_validate
BEFORE INSERT OR UPDATE ON students
FOR EACH ROW
BEGIN
  :NEW.first_name := INITCAP(TRIM(:NEW.first_name));
  :NEW.last_name  := INITCAP(TRIM(:NEW.last_name));
  IF :NEW.email IS NOT NULL THEN
    :NEW.email := LOWER(TRIM(:NEW.email));
    IF INSTR(:NEW.email, '@') = 0 OR INSTR(:NEW.email, '.', INSTR(:NEW.email, '@')) = 0 THEN
      trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student, 'Invalid email format: ' || :NEW.email);
    END IF;
  END IF;
  IF :NEW.status IS NULL THEN
    :NEW.status := 'Active';
  END IF;
  IF :NEW.status NOT IN ('Active', 'Inactive', 'Suspended', 'Graduated') THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student, 'Invalid status: ' || :NEW.status);
  END IF;
END;
/

-- ===========================================
-- TRIGGER : trg_enrollments_before_insert
-- Table : ENROLLMENTS
-- Timing : BEFORE | Level: ROW
-- Events : INSERT
-- Rules : R2, R3, R11
-- Author : Uwase Quesie | ID: 29208
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_before_insert
BEFORE INSERT ON enrollments
FOR EACH ROW
DECLARE
  v_status students.status%TYPE;
  v_gpa    students.gpa%TYPE;
  v_code   courses.course_code%TYPE;
BEGIN
  IF :NEW.status IS NULL THEN
    :NEW.status := 'Active';
  END IF;
  IF :NEW.enrollment_date IS NULL THEN
    :NEW.enrollment_date := SYSDATE;
  END IF;
  BEGIN
    SELECT s.status, s.gpa, c.course_code
      INTO v_status, v_gpa, v_code
      FROM students s, courses c
     WHERE s.student_id = :NEW.student_id
       AND c.course_id = :NEW.course_id;
  EXCEPTION WHEN NO_DATA_FOUND THEN NULL;
  END;
  IF v_status != 'Active' THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_student_not_active, 'Student ' || :NEW.student_id);
  END IF;
  IF v_code LIKE '___5%' AND NVL(v_gpa, 0) < 3.0 THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_gpa_too_low, 'GPA ' || v_gpa || ' for ' || v_code);
  END IF;
END;
/

-- ===========================================
-- TRIGGER : trg_enrollments_score
-- Table : ENROLLMENTS
-- Timing : BEFORE | Level: ROW
-- Events : INSERT OR UPDATE OF score, grade
-- Rules : R5, R6
-- Author : Uwase Quesie | ID: 29208
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_score
BEFORE INSERT OR UPDATE OF score, grade ON enrollments
FOR EACH ROW
BEGIN
  IF UPDATING('grade') AND NOT UPDATING('score') THEN
    IF (:OLD.grade != :NEW.grade OR (:OLD.grade IS NULL AND :NEW.grade IS NOT NULL)) THEN
       trg_support_pkg.raise_error(trg_support_pkg.c_err_grade_change);
    END IF;
  END IF;
  IF :NEW.score IS NOT NULL THEN
    IF :NEW.score < 0 OR :NEW.score > 100 THEN
      trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_score, 'Score ' || :NEW.score);
    END IF;
    :NEW.score := reg_util_pkg.round_score(:NEW.score);
    :NEW.grade := reg_util_pkg.letter_grade(:NEW.score);
  ELSE
    :NEW.grade := NULL;
  END IF;
END;
/

-- ===========================================
-- TRIGGER : trg_courses_protect
-- Table : COURSES
-- Timing : BEFORE | Level: ROW
-- Events : DELETE OR UPDATE OF max_students
-- Rules : R9
-- Author : Uwase Quesie | ID: 29208
-- ===========================================
CREATE OR REPLACE TRIGGER trg_courses_protect
BEFORE DELETE OR UPDATE OF max_students ON courses
FOR EACH ROW
DECLARE
  v_enrollments NUMBER;
  v_active_enrollments NUMBER;
BEGIN
  IF DELETING THEN
    SELECT COUNT(*) INTO v_enrollments FROM enrollments WHERE course_id = :OLD.course_id;
    IF v_enrollments > 0 THEN
      trg_support_pkg.raise_error(trg_support_pkg.c_err_course_in_use, 'Course ' || :OLD.course_code);
    END IF;
  ELSIF UPDATING('max_students') THEN
    SELECT COUNT(*) INTO v_active_enrollments FROM enrollments WHERE course_id = :OLD.course_id AND status = 'Active';
    IF :NEW.max_students < v_active_enrollments THEN
      trg_support_pkg.raise_error(trg_support_pkg.c_err_capacity_too_low, 'Course ' || :OLD.course_code || ' has ' || v_active_enrollments || ' active enrollments');
    END IF;
  END IF;
END;
/