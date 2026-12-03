-- ===========================================================
-- Author : HABYARIMANA NSHUTI Remy | ID: 20252SEN075
-- Course : INSY 8311 - Database Development with PL/SQL
-- Project: Assignment 6 - Guarding the Registrar Data (Triggers)
-- ===========================================================

-- PHASE 2: BEFORE ROW VALIDATION TRIGGERS

-- TRIGGER: trg_students_validate | Table: STUDENTS
-- Timing: BEFORE | Level: ROW | Events: INSERT OR UPDATE | Rules: R1
-- Author: HABYARIMANA NSHUTI Remy | ID: 20252SEN075
CREATE OR REPLACE TRIGGER trg_students_validate
BEFORE INSERT OR UPDATE ON students FOR EACH ROW
DECLARE l_status VARCHAR2(20);
BEGIN
  :NEW.first_name := INITCAP(TRIM(:NEW.first_name));
  :NEW.last_name := INITCAP(TRIM(:NEW.last_name));
  :NEW.email := LOWER(TRIM(:NEW.email));
  l_status := NVL(TRIM(:NEW.status),'Active');
  IF :NEW.first_name IS NULL OR :NEW.last_name IS NULL OR :NEW.email IS NULL
     OR INSTR(:NEW.email,'@')=0
     OR INSTR(:NEW.email,'.',INSTR(:NEW.email,'@')+1)=0
     OR l_status NOT IN ('Active','Inactive','Suspended','Graduated') THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,'Check names, email and status');
  END IF;
  :NEW.status := l_status;
END;
/

-- TRIGGER: trg_enrollments_before_insert | Table: ENROLLMENTS
-- Timing: BEFORE | Level: ROW | Events: INSERT | Rules: R2, R3, R11
-- Author: HABYARIMANA NSHUTI Remy | ID: 20252SEN075
CREATE OR REPLACE TRIGGER trg_enrollments_before_insert
BEFORE INSERT ON enrollments FOR EACH ROW
DECLARE
  l_status students.status%TYPE;
  l_gpa students.gpa%TYPE;
  l_code courses.course_code%TYPE;
BEGIN
  :NEW.enrollment_date := NVL(:NEW.enrollment_date,SYSDATE);
  :NEW.status := NVL(:NEW.status,'Active');
  SELECT status,gpa INTO l_status,l_gpa FROM students WHERE student_id=:NEW.student_id;
  SELECT course_code INTO l_code FROM courses WHERE course_id=:NEW.course_id;
  IF l_status <> 'Active' THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_student_not_active,'Student '||:NEW.student_id);
  END IF;
  IF REGEXP_LIKE(l_code,'^[[:alpha:]]*5[0-9]{2}$') AND NVL(l_gpa,0)<3 THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_gpa_too_low,'Student '||:NEW.student_id||', course '||l_code);
  END IF;
END;
/

-- TRIGGER: trg_enrollments_score | Table: ENROLLMENTS
-- Timing: BEFORE | Level: ROW | Events: INSERT OR UPDATE OF score, grade | Rules: R5, R6
-- Author: HABYARIMANA NSHUTI Remy | ID: 20252SEN075
CREATE OR REPLACE TRIGGER trg_enrollments_score
BEFORE INSERT OR UPDATE OF score,grade ON enrollments FOR EACH ROW
BEGIN
  IF UPDATING('GRADE') AND NOT UPDATING('SCORE')
     AND NVL(:NEW.grade,'#') <> NVL(:OLD.grade,'#') THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_grade_change,'Update SCORE, not GRADE');
  END IF;
  IF :NEW.score IS NOT NULL THEN
    IF :NEW.score<0 OR :NEW.score>100 THEN
      trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_score,'Score='||:NEW.score);
    END IF;
    :NEW.score := reg_util_pkg.round_score(:NEW.score);
    :NEW.grade := reg_util_pkg.letter_grade(:NEW.score);
  ELSE
    :NEW.grade := NULL;
  END IF;
END;
/

-- TRIGGER: trg_courses_protect | Table: COURSES
-- Timing: BEFORE | Level: ROW | Events: DELETE OR UPDATE OF max_students | Rules: R9
-- Author: HABYARIMANA NSHUTI Remy | ID: 20252SEN075
CREATE OR REPLACE TRIGGER trg_courses_protect
BEFORE DELETE OR UPDATE OF max_students ON courses FOR EACH ROW
DECLARE l_count NUMBER;
BEGIN
  IF DELETING THEN
    SELECT COUNT(*) INTO l_count FROM enrollments WHERE course_id=:OLD.course_id;
    IF l_count>0 THEN
      trg_support_pkg.raise_error(trg_support_pkg.c_err_course_in_use,'Course '||:OLD.course_code);
    END IF;
  ELSIF UPDATING('MAX_STUDENTS') THEN
    SELECT COUNT(*) INTO l_count FROM enrollments
     WHERE course_id=:OLD.course_id AND status='Active';
    IF :NEW.max_students<l_count THEN
      trg_support_pkg.raise_error(trg_support_pkg.c_err_capacity_too_low,'Active count='||l_count);
    END IF;
  END IF;
END;
/
