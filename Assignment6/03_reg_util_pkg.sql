-- ===========================================
-- TRIGGER : trg_students_validate
-- Table   : STUDENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE
-- Rules   : R1
-- Author  : Mugisha Uwase Talia | ID: 29211
-- ===========================================
CREATE OR REPLACE TRIGGER trg_students_validate
BEFORE INSERT OR UPDATE ON students
FOR EACH ROW
BEGIN
-- R1: clean the text values by assigning to :NEW
:NEW.first_name:= INITCAP(TRIM(:NEW.first_name));
:NEW.last_name := INITCAP(TRIM(:NEW.last_name));
:NEW.email := LOWER(TRIM(:NEW.email));

-- R1: a missing status becomes 'Active'
IF :NEW.status IS NULL THEN
:NEW.status := reg_constants_pkg.c_student_active;
END IF;

-- R1: the e-mail needs an '@' and a '.' after it
IF :NEW.email IS NOT NULL
AND (INSTR(:NEW.email, '@') = 0 OR INSTR(:NEW.email, '.', INSTR(:NEW.email, '@')) = 0) THEN
trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student, 'Invalid e-mail: ' || :NEW.email);
END IF;

-- R1: the status must be one of the four allowed values
IF :NEW.status NOT IN (reg_constants_pkg.c_student_active, 'Inactive', 'Suspended', 'Graduated') THEN
trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student, 'Invalid status: ' || :NEW.status);
END IF;
END trg_students_validate;
/

-- ===========================================
-- TRIGGER : trg_enrollments_before_insert
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT
-- Rules   : R2, R3, R11
-- Author  : Mugisha Uwase Talia | ID: 29211
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_before_insert
BEFORE INSERT ON enrollments
FOR EACH ROW
DECLARE
v_status students.status%TYPE;
v_gpa  students.gpa%TYPE;
v_code  courses.course_code%TYPE;
v_level  NUMBER;
BEGIN
-- R2: fill in a missing date and status
:NEW.enrollment_date := NVL(:NEW.enrollment_date, TRUNC(SYSDATE));
:NEW.status  := NVL(:NEW.status, reg_constants_pkg.c_enrollment_active);

SELECT MAX(status), MAX(gpa) INTO v_status, v_gpa FROM students WHERE student_id = :NEW.student_id;
SELECT MAX(course_code)INTO v_code FROM courses  WHERE course_id  = :NEW.course_id;

-- R3: only Active students may enroll
IF v_status IS NOT NULL AND v_status <> reg_constants_pkg.c_student_active THEN
trg_support_pkg.raise_error(trg_support_pkg.c_err_student_not_active,
'Student ' || :NEW.student_id || ' is ' || v_status);
END IF;

-- R11: the first digit of the number in the course code is the level (CS501 -> 5)
v_level := TO_NUMBER(SUBSTR(REGEXP_SUBSTR(v_code, '[0-9]+'), 1, 1));
IF v_level = reg_constants_pkg.c_advanced_level
AND NVL(v_gpa, 0) < reg_constants_pkg.c_min_gpa_500 THEN
trg_support_pkg.raise_error(trg_support_pkg.c_err_gpa_too_low,
'Student ' || :NEW.student_id || ' has GPA ' || NVL(TO_CHAR(v_gpa), 'NULL')
|| ' for ' || v_code);
END IF;
END trg_enrollments_before_insert;
/

-- ===========================================
-- TRIGGER : trg_enrollments_score
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE OF score, grade
-- Rules   : R5, R6
-- Author  : Mugisha Uwase Talia | ID: 29211
-- ===========================================
-- FOLLOWS makes the firing order certain: the date/status/eligibility trigger runs first
CREATE OR REPLACE TRIGGER trg_enrollments_score
BEFORE INSERT OR UPDATE OF score, grade ON enrollments
FOR EACH ROW
FOLLOWS trg_enrollments_before_insert
BEGIN
-- R6: a grade can only change together with the score
IF UPDATING('GRADE') AND NOT UPDATING('SCORE') THEN
trg_support_pkg.raise_error(trg_support_pkg.c_err_grade_change,
'Enrollment ' || :OLD.enrollment_id);
END IF;

-- R5: validate and round the score
IF INSERTING OR UPDATING('SCORE') THEN
IF :NEW.score IS NOT NULL THEN
IF :NEW.score < reg_constants_pkg.c_score_min OR :NEW.score > reg_constants_pkg.c_score_max THEN
trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_score,
'Score ' || :NEW.score || ' is outside '
|| reg_constants_pkg.c_score_min || ' to ' || reg_constants_pkg.c_score_max);
END IF;
:NEW.score := reg_util_pkg.round_score(:NEW.score);
END IF;
-- R5: the grade is always derived from the score (NULL when the score is NULL)
:NEW.grade := reg_util_pkg.letter_grade(:NEW.score);
END IF;
END trg_enrollments_score;
/

-- ===========================================
-- TRIGGER : trg_courses_protect
-- Table   : COURSES
-- Timing  : BEFORE | Level: ROW
-- Events  : DELETE OR UPDATE OF max_students
-- Rules   : R9
-- Author  : Mugisha Uwase Talia | ID: 29211
-- ===========================================
CREATE OR REPLACE TRIGGER trg_courses_protect
BEFORE DELETE OR UPDATE OF max_students ON courses
FOR EACH ROW
DECLARE
v_count NUMBER;
BEGIN
IF DELETING THEN
-- R9: a course with any enrollment cannot be deleted (clear message instead of ORA-02292)
SELECT COUNT(*) INTO v_count FROM enrollments WHERE course_id = :OLD.course_id;
IF v_count > 0 THEN
trg_support_pkg.raise_error(trg_support_pkg.c_err_course_in_use,
:OLD.course_code || ' still has ' || v_count || ' enrollment(s)');
END IF;
ELSIF UPDATING THEN
-- R9: max_students cannot be set below the current number of Active enrollments
SELECT COUNT(*) INTO v_count
FROM  enrollments
WHERE course_id = :OLD.course_id
AND status = reg_constants_pkg.c_enrollment_active;
IF :NEW.max_students < v_count THEN
trg_support_pkg.raise_error(trg_support_pkg.c_err_capacity_too_low,
:OLD.course_code || ' has ' || v_count || ' Active enrollments, new limit is '
|| :NEW.max_students);
END IF;
END IF;
END trg_courses_protect;
/