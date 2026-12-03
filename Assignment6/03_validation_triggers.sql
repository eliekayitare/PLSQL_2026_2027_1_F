-- ===========================================
-- TRIGGER : trg_students_validate
-- Table   : STUDENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE
-- Rules   : R1
-- Author  : Carmel Niyokwizigirwa | ID: 29559
-- ===========================================
CREATE OR REPLACE TRIGGER trg_students_validate
BEFORE INSERT OR UPDATE ON students
FOR EACH ROW
BEGIN
  :NEW.first_name := INITCAP(TRIM(:NEW.first_name));
  :NEW.last_name  := INITCAP(TRIM(:NEW.last_name));
  :NEW.email      := LOWER(TRIM(:NEW.email));
  IF :NEW.status IS NULL THEN
    :NEW.status := reg_constants_pkg.c_student_active;
  END IF;
  IF :NEW.status NOT IN ('Active', 'Inactive', 'Suspended', 'Graduated') THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,'invalid status ' || :NEW.status);
  END IF;
  -- a NULL e-mail is left alone; a given e-mail needs '@' and a '.' after it
  IF :NEW.email IS NOT NULL THEN
    IF INSTR(:NEW.email, '@') = 0
       OR INSTR(:NEW.email, '.', INSTR(:NEW.email, '@') + 1) = 0 THEN
      trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,'invalid e-mail ' || :NEW.email);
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
-- Author  : Carmel Niyokwizigirwa | ID: 29559
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_before_insert
BEFORE INSERT ON enrollments
FOR EACH ROW
DECLARE
  v_status students.status%TYPE;
  v_gpa    students.gpa%TYPE;
  v_code   courses.course_code%TYPE;
  v_level  NUMBER;
BEGIN
  -- R2: defaults
  IF :NEW.enrollment_date IS NULL THEN
    :NEW.enrollment_date := SYSDATE;
  END IF;
  IF :NEW.status IS NULL THEN
    :NEW.status := reg_constants_pkg.c_enroll_active;
  END IF;

  -- MAX() returns NULL instead of NO_DATA_FOUND; the foreign keys reject
  -- unknown students and courses, so that check is not repeated here
  SELECT MAX(status), MAX(gpa) INTO v_status, v_gpa
  FROM   students WHERE student_id = :NEW.student_id;
  SELECT MAX(course_code) INTO v_code
  FROM   courses WHERE course_id = :NEW.course_id;

  -- R3
  IF v_status IS NOT NULL
     AND v_status <> reg_constants_pkg.c_student_active THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_student_not_active,'student ' || :NEW.student_id || ' is ' || v_status);
  END IF;
  -- R11
  IF v_code IS NOT NULL THEN
    v_level := TO_NUMBER(REGEXP_SUBSTR(v_code, '[0-9]+'));
    IF v_level >= reg_constants_pkg.c_advanced_level
       AND NVL(v_gpa, 0) < reg_constants_pkg.c_min_gpa_advanced THEN
      trg_support_pkg.raise_error(trg_support_pkg.c_err_gpa_too_low,v_code || ' needs a GPA of at least '|| reg_constants_pkg.c_min_gpa_advanced);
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
-- Author  : Carmel Niyokwizigirwa | ID: 29559
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_score
BEFORE INSERT OR UPDATE OF score, grade ON enrollments
FOR EACH ROW
FOLLOWS trg_enrollments_before_insert
BEGIN
  -- R6: grade in the SET clause without score in the SET clause
  IF UPDATING('GRADE') AND NOT UPDATING('SCORE') THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_grade_change,'change the score instead');
  END IF;
  -- R5
  IF :NEW.score IS NOT NULL THEN
    IF :NEW.score < reg_constants_pkg.c_score_min
       OR :NEW.score > reg_constants_pkg.c_score_max THEN
      trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_score,'score ' || :NEW.score || ' is outside '
 || reg_constants_pkg.c_score_min || ' to ' || reg_constants_pkg.c_score_max);
    END IF;
    :NEW.score := reg_util_pkg.round_score(:NEW.score);
  END IF;
  -- grade always derived (NULL when the score is NULL)
  :NEW.grade := reg_util_pkg.letter_grade(:NEW.score);
END trg_enrollments_score;
/
SHOW ERRORS
-- ===========================================
-- TRIGGER : trg_courses_protect
-- Table   : COURSES
-- Timing  : BEFORE | Level: ROW
-- Events  : DELETE OR UPDATE OF max_students
-- Rules   : R9
-- Author  : Carmel Niyokwizigirwa | ID: 29559
-- ===========================================
CREATE OR REPLACE TRIGGER trg_courses_protect
BEFORE DELETE OR UPDATE OF max_students ON courses
FOR EACH ROW
DECLARE
  v_cnt NUMBER;
BEGIN
  IF DELETING THEN
    SELECT COUNT(*) INTO v_cnt
    FROM   enrollments WHERE course_id = :OLD.course_id;
    IF v_cnt > 0 THEN
      trg_support_pkg.raise_error(trg_support_pkg.c_err_course_in_use, :OLD.course_code || ' has ' || v_cnt || ' enrollment(s)');
    END IF;
  ELSIF UPDATING THEN
    SELECT COUNT(*) INTO v_cnt
    FROM   enrollments
    WHERE  course_id = :OLD.course_id
    AND    status    = reg_constants_pkg.c_enroll_active;
    IF :NEW.max_students < v_cnt THEN
      trg_support_pkg.raise_error(trg_support_pkg.c_err_capacity_too_low, :OLD.course_code || ' has ' || v_cnt
     || ' Active enrollments, new capacity ' || :NEW.max_students);
    END IF;
  END IF;
END trg_courses_protect;
/
SHOW ERRORS