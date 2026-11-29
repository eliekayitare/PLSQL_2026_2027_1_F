-- =====================================================
-- 03_validation_triggers.sql  |  Phase 2
-- BEFORE row-level validation triggers
-- Author: Sharangabo Marvin Joseph | ID: 29729
-- =====================================================
SET SERVEROUTPUT ON

-- ===========================================
-- TRIGGER : trg_students_validate
-- Table   : STUDENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE
-- Rules   : R1
-- Author  : Sharangabo Marvin Joseph | ID: 29729
-- ===========================================
CREATE OR REPLACE TRIGGER trg_students_validate
BEFORE INSERT OR UPDATE ON students
FOR EACH ROW
BEGIN
  -- Clean the names and the e-mail
  :NEW.first_name := INITCAP(TRIM(:NEW.first_name));
  :NEW.last_name  := INITCAP(TRIM(:NEW.last_name));
  :NEW.email      := LOWER(TRIM(:NEW.email));

  -- No status given -> Active
  IF :NEW.status IS NULL THEN
    :NEW.status := 'Active';
  END IF;

  -- E-mail must have '@' and then a '.' after it
  IF :NEW.email IS NULL OR :NEW.email NOT LIKE '%@%.%' THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,
                                'bad e-mail "' || :NEW.email || '"');
  END IF;

  -- Status must be one of the 4 allowed values
  IF :NEW.status NOT IN ('Active', 'Inactive', 'Suspended', 'Graduated') THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,
                                'bad status "' || :NEW.status || '"');
  END IF;
END;
/

-- ===========================================
-- TRIGGER : trg_enrollments_before_insert
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT
-- Rules   : R2, R3, R11
-- Author  : Sharangabo Marvin Joseph | ID: 29729
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_before_insert
BEFORE INSERT ON enrollments
FOR EACH ROW
DECLARE
  v_status   students.status%TYPE;
  v_gpa      students.gpa%TYPE;
  v_code     courses.course_code%TYPE;
  v_level    NUMBER;
  c_min_gpa  CONSTANT NUMBER := 3.0;   -- GPA needed for 500-level
BEGIN
  -- R2: fill in missing date and status
  IF :NEW.enrollment_date IS NULL THEN
    :NEW.enrollment_date := TRUNC(SYSDATE);
  END IF;

  IF :NEW.status IS NULL THEN
    :NEW.status := 'Active';
  END IF;

  -- Look up the student and the course (other tables, so no mutating error)
  SELECT status, gpa INTO v_status, v_gpa
  FROM   students
  WHERE  student_id = :NEW.student_id;

  SELECT course_code INTO v_code
  FROM   courses
  WHERE  course_id = :NEW.course_id;

  -- R3: only Active students can enroll
  IF v_status <> 'Active' THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_student_not_active,
                                'student ' || :NEW.student_id || ' is ' || v_status);
  END IF;

  -- R11: course level from the number in the code (CS501 -> 501 -> level 5)
  v_level := TRUNC(TO_NUMBER(REGEXP_SUBSTR(v_code, '[0-9]+')) / 100);

  IF v_level = 5 AND NVL(v_gpa, 0) < c_min_gpa THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_gpa_too_low,
                                'student ' || :NEW.student_id || ' has GPA ' || v_gpa ||
                                ', ' || v_code || ' needs ' || c_min_gpa);
  END IF;

EXCEPTION
  -- Unknown student or course: do nothing, the foreign key will reject it
  WHEN NO_DATA_FOUND THEN
    NULL;
END;
/

-- ===========================================
-- TRIGGER : trg_enrollments_score
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE OF score, grade
-- Rules   : R5, R6
-- Author  : Sharangabo Marvin Joseph | ID: 29729
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_score
BEFORE INSERT OR UPDATE OF score, grade ON enrollments
FOR EACH ROW
BEGIN
  -- R6: grade changed but score not changed -> not allowed
  IF UPDATING('GRADE') AND NOT UPDATING('SCORE') THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_grade_change,
                                'enrollment ' || :OLD.enrollment_id);
  END IF;

  -- R5: score must be between 0 and 100
  IF :NEW.score < 0 OR :NEW.score > 100 THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_score,
                                :NEW.score || ' is not between 0 and 100');
  END IF;

  -- R5: round the score and always set the grade from it
  IF :NEW.score IS NULL THEN
    :NEW.grade := NULL;
  ELSE
    :NEW.score := reg_util_pkg.round_score(:NEW.score);
    :NEW.grade := reg_util_pkg.letter_grade(:NEW.score);
  END IF;
END;
/

-- ===========================================
-- TRIGGER : trg_courses_protect
-- Table   : COURSES
-- Timing  : BEFORE | Level: ROW
-- Events  : DELETE OR UPDATE OF max_students
-- Rules   : R9
-- Author  : Sharangabo Marvin Joseph | ID: 29729
-- ===========================================
CREATE OR REPLACE TRIGGER trg_courses_protect
BEFORE DELETE OR UPDATE OF max_students ON courses
FOR EACH ROW
DECLARE
  v_count NUMBER;
BEGIN
  IF DELETING THEN
    -- Any enrollments at all? Then the course cannot be deleted
    SELECT COUNT(*) INTO v_count
    FROM   enrollments
    WHERE  course_id = :OLD.course_id;

    IF v_count > 0 THEN
      trg_support_pkg.raise_error(trg_support_pkg.c_err_course_in_use,
                                  :OLD.course_code || ' has ' || v_count || ' enrollments');
    END IF;

  ELSIF UPDATING THEN
    -- New capacity cannot be below the current Active enrollments
    SELECT COUNT(*) INTO v_count
    FROM   enrollments
    WHERE  course_id = :OLD.course_id
    AND    status = 'Active';

    IF :NEW.max_students < v_count THEN
      trg_support_pkg.raise_error(trg_support_pkg.c_err_capacity_too_low,
                                  :OLD.course_code || ' has ' || v_count ||
                                  ' Active enrollments, max_students ' ||
                                  :NEW.max_students || ' is too low');
    END IF;
  END IF;
END;
/

-- ---------- Check that all 4 triggers compiled ----------
SELECT trigger_name, table_name, status
FROM   user_triggers
WHERE  trigger_name IN ('TRG_STUDENTS_VALIDATE', 'TRG_ENROLLMENTS_BEFORE_INSERT',
                        'TRG_ENROLLMENTS_SCORE', 'TRG_COURSES_PROTECT')
ORDER  BY trigger_name;

SELECT name, line, text
FROM   user_errors
WHERE  type = 'TRIGGER';

SELECT (SELECT COUNT(*) FROM enrollments)      AS enrollments,
       (SELECT COUNT(*) FROM students)         AS students,
       (SELECT COUNT(*) FROM enrollment_audit) AS audit_rows
FROM   dual;