-- PHASE   : Phase 2 - Row-Level Validation
-- Table   : STUDENTS, ENROLLMENTS, COURSES
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT, UPDATE, DELETE
-- Rules   : R1, R2, R3, R5, R6, R9, R11

SET SERVEROUTPUT ON;

-- TRIGGER : trg_students_validate
-- Table   : STUDENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE
-- Rules   : R1
--author: atete simbi aliyah samuella|29538
CREATE OR REPLACE TRIGGER trg_students_validate
BEFORE INSERT OR UPDATE OF first_name, last_name, email, status ON STUDENTS
FOR EACH ROW
BEGIN
IF :NEW.student_id IS NULL THEN
    :NEW.student_id := student_seq.NEXTVAL;
END IF;
-- Clean student names
:NEW.first_name := INITCAP(TRIM(:NEW.first_name));
:NEW.last_name  := INITCAP(TRIM(:NEW.last_name));

-- Convert email to lowercase and remove spaces
:NEW.email := LOWER(TRIM(:NEW.email));
-- Set default status
IF :NEW.status IS NULL THEN
:NEW.status := 'Active';
END IF;
-- Validate email

IF :NEW.email IS NULL
OR INSTR(:NEW.email, '@') = 0
OR INSTR( :NEW.email, '.', INSTR(:NEW.email, '@') + 1 ) = 0
THEN
trg_support_pkg.raise_error( trg_support_pkg.c_err_invalid_student, 'Invalid email address');
END IF;
-- Validate student status
IF :NEW.status NOT IN ( 'Active', 'Inactive', 'Suspended','Graduated') THEN
trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student, 'Invalid student status');
END IF;
END;
/

-- TRIGGER : trg_enrollments_before_insert
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT
-- Rules   : R2, R3, R11
--author: atete simbi aliyah samuella|29538
CREATE OR REPLACE TRIGGER trg_enrollments_before_insert
BEFORE INSERT ON ENROLLMENTS
FOR EACH ROW
DECLARE

v_student_status STUDENTS.status%TYPE;
v_student_gpa    STUDENTS.gpa%TYPE;
v_course_code    COURSES.course_code%TYPE;

BEGIN
IF :NEW.enrollment_id IS NULL THEN
    :NEW.enrollment_id := enrollment_seq.NEXTVAL;
END IF;

-- Set default enrollment date and status

IF :NEW.enrollment_date IS NULL THEN
:NEW.enrollment_date := TRUNC(SYSDATE);
END IF;

IF :NEW.status IS NULL THEN
:NEW.status := 'Active';
END IF;

-- Get student status, GPA and course code

BEGIN

SELECT s.status,s.gpa,c.course_code INTO v_student_status,v_student_gpa,v_course_code
FROM STUDENTS s
CROSS JOIN COURSES c WHERE s.student_id = :NEW.student_id AND c.course_id = :NEW.course_id;

EXCEPTION
WHEN NO_DATA_FOUND THEN
-- Let the existing foreign keys reject
-- unknown student or course IDs.
RETURN;
END;

-- Only Active students can be enrolled

IF v_student_status <> 'Active' THEN
trg_support_pkg.raise_error( trg_support_pkg.c_err_student_not_active, 'Student ID ' || :NEW.student_id ||' is not Active');
END IF;
-- 500-level courses require GPA >= 3.0

IF REGEXP_LIKE(v_course_code, '^CS5[0-9]{2}$') AND NVL(v_student_gpa, 0) < 3.0
THEN
trg_support_pkg.raise_error( trg_support_pkg.c_err_gpa_too_low, 'Course ' || v_course_code || ' requires GPA of at least 3.0' );
END IF;
END;
/

-- TRIGGER : trg_enrollments_score
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE OF score, grade
-- Rules   : R5, R62
--author: atete simbi aliyah samuella|29538

CREATE OR REPLACE TRIGGER trg_enrollments_score
BEFORE INSERT OR UPDATE OF score, grade
ON ENROLLMENTS
FOR EACH ROW
BEGIN
-- Reject grade changes without score changes
IF UPDATING('GRADE') AND NOT UPDATING('SCORE') THEN
trg_support_pkg.raise_error( trg_support_pkg.c_err_grade_change, 'Change the score instead of changing the grade');
END IF;
-- Validate score range
IF :NEW.score IS NOT NULL
AND (:NEW.score < 0 OR :NEW.score > 100)
THEN
trg_support_pkg.raise_error( trg_support_pkg.c_err_invalid_score, 'Score must be between 0 and 100');
END IF;
-- Round score to nearest 0.5
IF :NEW.score IS NOT NULL THEN 
:NEW.score := reg_util_pkg.round_score(:NEW.score);
END IF;
-- Automatically derive grade from score
:NEW.grade := reg_util_pkg.letter_grade(:NEW.score);

END;
/

-- TRIGGER : trg_courses_protect
-- Table   : COURSES
-- Timing  : BEFORE | Level: ROW
-- Events  : DELETE OR UPDATE OF max_students
-- Rules   : R9
--author: atete simbi aliyah samuella|29538


CREATE OR REPLACE TRIGGER trg_courses_protect
BEFORE DELETE OR UPDATE OF max_students
ON COURSES
FOR EACH ROW
DECLARE
v_enrollment_count NUMBER;
BEGIN
-- Prevent deleting a course with enrollments
IF DELETING THEN
SELECT COUNT(*)INTO v_enrollment_count FROM ENROLLMENTS WHERE course_id = :OLD.course_id;
IF v_enrollment_count > 0 THEN
trg_support_pkg.raise_error( trg_support_pkg.c_err_course_in_use, 'Course ' || :OLD.course_code || ' still has enrollments');
END IF;
END IF;
-- Prevent capacity below Active enrollments
IF UPDATING('MAX_STUDENTS') THEN
SELECT COUNT(*)
INTO v_enrollment_count
FROM ENROLLMENTS WHERE course_id = :OLD.course_id AND status = 'Active';
IF :NEW.max_students < v_enrollment_count THEN
trg_support_pkg.raise_error( trg_support_pkg.c_err_capacity_too_low, 'Course ' || :OLD.course_code || ' has ' || v_enrollment_count || ' Active enrollments');
END IF;
END IF;
END;
/

-- FINAL VERIFICATION

SELECT trigger_name, table_name, triggering_event, trigger_type, status
FROM USER_TRIGGERS
WHERE trigger_name IN ( 'TRG_STUDENTS_VALIDATE', 'TRG_ENROLLMENTS_BEFORE_INSERT', 'TRG_ENROLLMENTS_SCORE', 'TRG_COURSES_PROTECT')
ORDER BY trigger_name;
-- Check compilation errors

SHOW ERRORS TRIGGER trg_students_validate;
SHOW ERRORS TRIGGER trg_enrollments_before_insert;
SHOW ERRORS TRIGGER trg_enrollments_score;
SHOW ERRORS TRIGGER trg_courses_protect;
