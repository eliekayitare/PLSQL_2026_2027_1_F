-- ===========================================
--SCRIPT : 03_validation_triggers.sql (Phase 2) 
--Author  : Nadia Niyompano | ID: 29124
-- ===========================================
--
-- ===========================================
-- TRIGGER : trg_students_validate
-- Table   : STUDENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE
-- Rules   : R1
-- Author  : Nadia Niyompano | ID: 29124
-- ===========================================
--2.1:trg_students_validate
CREATE OR REPLACE TRIGGER trg_students_validate
BEFORE INSERT OR UPDATE ON students
FOR EACH ROW
BEGIN
:NEW.first_name := INITCAP(TRIM(:NEW.first_name));
:NEW.last_name := INITCAP(TRIM(:NEW.last_name));
:NEW.email := LOWER(TRIM(:NEW.email));

IF :NEW.status IS NULL THEN
:NEW.status := reg_constants_pkg.c_student_active;
END IF;

--   e-mail (when given) needs an '@' and a '.' after it
IF :NEW.email IS NOT NULL
AND (INSTR(:NEW.email, '@') = 0
OR INSTR(:NEW.email, '.', INSTR(:NEW.email, '@') + 1) = 0) THEN
trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,
 'invalid e-mail ' || :NEW.email);
END IF;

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
-- Author  : Nadia Niyompano | ID: 29124
-- ===========================================
--2.2:trg_enrollments_before_insert
CREATE OR REPLACE TRIGGER trg_enrollments_before_insert
BEFORE INSERT ON enrollments
FOR EACH ROW
DECLARE
v_status students.status%TYPE;
v_gpa students.gpa%TYPE;
v_code courses.course_code%TYPE;
BEGIN
--   R2 defaults
:NEW.enrollment_date := NVL(:NEW.enrollment_date, SYSDATE);
:NEW.status  := NVL(:NEW.status, reg_constants_pkg.c_enroll_active);

--   Unknown student/course: the foreign keys report it, so just stop here.
BEGIN
SELECT status, gpa INTO v_status, v_gpa FROM students WHERE student_id = :NEW.student_id;
SELECT course_code INTO v_code FROM courses WHERE course_id = :NEW.course_id;
EXCEPTION WHEN NO_DATA_FOUND THEN
RETURN;
END;

--   R3
IF v_status <> reg_constants_pkg.c_student_active THEN
trg_support_pkg.raise_error(trg_support_pkg.c_err_student_not_active,
'student ' || :NEW.student_id || ' is ' || v_status);
END IF;

--   R11 (level = first digit of the code's number part, e.g. CS501 -> 5)
IF REGEXP_SUBSTR(v_code, '[0-9]') = reg_constants_pkg.c_advanced_level
AND NVL(v_gpa, 0) < reg_constants_pkg.c_min_gpa_500 THEN
trg_support_pkg.raise_error(trg_support_pkg.c_err_gpa_too_low,
v_code || ' needs GPA ' || reg_constants_pkg.c_min_gpa_500
|| ', student has ' || NVL(TO_CHAR(v_gpa), 'none'));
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
-- Author  : Nadia Niyompano | ID: 29124
-- ===========================================
--2.3:trg_enrollments_score
CREATE OR REPLACE TRIGGER trg_enrollments_score
BEFORE INSERT OR UPDATE OF score, grade ON enrollments
FOR EACH ROW
FOLLOWS trg_enrollments_before_insert
BEGIN
--   R6: a grade may only change together with a changed score
IF UPDATING('GRADE')
AND (NOT UPDATING('SCORE')
OR (NVL(:NEW.score, -1) = NVL(:OLD.score, -1)
AND NVL(:NEW.grade, '~') <> NVL(:OLD.grade, '~'))) THEN
trg_support_pkg.raise_error(trg_support_pkg.c_err_grade_change,
'enrollment ' || :OLD.enrollment_id);
END IF;

--   R5: validate, round, derive the grade
IF INSERTING OR UPDATING('SCORE') OR UPDATING('GRADE') THEN
IF :NEW.score IS NOT NULL
AND (:NEW.score < reg_constants_pkg.c_score_min
OR :NEW.score > reg_constants_pkg.c_score_max) THEN
trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_score,
'score ' || :NEW.score || ' is outside '|| reg_constants_pkg.c_score_min || '-'
|| reg_constants_pkg.c_score_max);
END IF;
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
-- Author  : Nadia Niyompano | ID: 29124
-- ===========================================
--2.4:trg_courses_protect
CREATE OR REPLACE TRIGGER trg_courses_protect
BEFORE DELETE OR UPDATE OF max_students ON courses
FOR EACH ROW
DECLARE
v_n NUMBER;
BEGIN
IF DELETING THEN
SELECT COUNT(*) INTO v_n FROM enrollments WHERE course_id = :OLD.course_id;
IF v_n > 0 THEN
trg_support_pkg.raise_error(trg_support_pkg.c_err_course_in_use,
:OLD.course_code || ' has ' || v_n || ' enrollment(s)');
END IF;
ELSIF UPDATING THEN
SELECT COUNT(*) INTO v_n FROM enrollments
WHERE  course_id = :OLD.course_id
AND status  = reg_constants_pkg.c_enroll_active;
IF :NEW.max_students < v_n THEN
trg_support_pkg.raise_error(trg_support_pkg.c_err_capacity_too_low,
:OLD.course_code || ' has ' || v_n || ' Active enrollments, new limit ' || :NEW.max_students);
END IF;
END IF;
END trg_courses_protect;
/
SHOW ERRORS
