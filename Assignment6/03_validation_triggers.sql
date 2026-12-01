-- Phase 2: row-level validation triggers (BEFORE)

-- ===========================================
-- TRIGGER : trg_students_validate
-- Table   : STUDENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE
-- Rules   : R1
-- Author  : [Inema Laure] | ID: 28954
-- ===========================================
CREATE OR REPLACE TRIGGER trg_students_validate
BEFORE INSERT OR UPDATE ON students
FOR EACH ROW
BEGIN
  
  :NEW.first_name := INITCAP(TRIM(:NEW.first_name));
  :NEW.last_name  := INITCAP(TRIM(:NEW.last_name));
  :NEW.email      := LOWER(TRIM(:NEW.email));


     AND (INSTR(:NEW.email, '@') = 0
          OR INSTR(:NEW.email, '.', INSTR(:NEW.email, '@')) = 0) THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,
                                'Invalid e-mail: ' || :NEW.email);
  END IF;

 
  IF :NEW.status IS NULL THEN
    :NEW.status := reg_constants_pkg.c_student_active;
  ELSIF :NEW.status NOT IN (reg_constants_pkg.c_student_active,
                            'Inactive', 'Suspended', 'Graduated') THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,
                                'Invalid status: ' || :NEW.status);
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
-- Author  : [Inema Laure] | ID: 28954
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_before_insert
BEFORE INSERT ON enrollments
FOR EACH ROW
DECLARE
  v_status students.status%TYPE;
  v_gpa    students.gpa%TYPE;
  v_code   courses.course_code%TYPE;
  v_found  BOOLEAN := TRUE;
BEGIN
  -- R2: defaults
  IF :NEW.enrollment_date IS NULL THEN
    :NEW.enrollment_date := SYSDATE;
  END IF;
  IF :NEW.status IS NULL THEN
    :NEW.status := reg_constants_pkg.c_enrollment_active;
  END IF;

  
  BEGIN
    SELECT s.status, s.gpa, c.course_code
    INTO   v_status, v_gpa, v_code
    FROM   students s, courses c
    WHERE  s.student_id = :NEW.student_id
    AND    c.course_id  = :NEW.course_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      v_found := FALSE;       
  END;

  IF v_found THEN
    -- R3
    IF NVL(v_status, ' ') <> reg_constants_pkg.c_student_active THEN
      trg_support_pkg.raise_error(trg_support_pkg.c_err_student_not_active,
        'Student ' || :NEW.student_id || ' is ' || NVL(v_status, 'unknown'));
    END IF;

    
    IF TO_NUMBER(REGEXP_SUBSTR(v_code, '[0-9]+')) >= reg_constants_pkg.c_level_graduate
       AND NVL(v_gpa, 0) < reg_constants_pkg.c_min_gpa_500 THEN
      trg_support_pkg.raise_error(trg_support_pkg.c_err_gpa_too_low,
        v_code || ' needs a GPA of at least ' || reg_constants_pkg.c_min_gpa_500 ||
        ', student has ' || NVL(TO_CHAR(v_gpa), 'none'));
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
-- Author  : [laure Inema] | ID: 28954

-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_score
BEFORE INSERT OR UPDATE OF score, grade ON enrollments
FOR EACH ROW
FOLLOWS trg_enrollments_before_insert
BEGIN
  
  IF UPDATING('GRADE') AND NOT UPDATING('SCORE') THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_grade_change,
      'Enrollment ' || :OLD.enrollment_id || ': change the score, not the grade');
  END IF;
  IF INSERTING AND :NEW.score IS NULL AND :NEW.grade IS NOT NULL THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_grade_change,
      'A grade cannot be supplied without a score');
  END IF;

  
  IF :NEW.score IS NULL THEN
    :NEW.grade := NULL;
  ELSIF :NEW.score < reg_constants_pkg.c_min_score
     OR :NEW.score > reg_constants_pkg.c_max_score THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_score,
      'Score ' || :NEW.score || ' must be between ' || reg_constants_pkg.c_min_score ||
      ' and ' || reg_constants_pkg.c_max_score);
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
-- Author  : Inema Sentama Laure | ID: 28954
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
    AND    status = reg_constants_pkg.c_enrollment_active;
    IF :NEW.max_students < v_count THEN
      trg_support_pkg.raise_error(trg_support_pkg.c_err_capacity_too_low,
        :OLD.course_code || ' has ' || v_count || ' Active enrollments, new maximum is ' ||
        :NEW.max_students);
    END IF;
  END IF;
END trg_courses_protect;
/
SHOW ERRORS
