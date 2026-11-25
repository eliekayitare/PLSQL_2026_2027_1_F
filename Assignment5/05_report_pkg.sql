SET SERVEROUTPUT ON

-- ===========================================
-- PACKAGE : report_pkg
-- Purpose : tuition (R10), student transcript and course report
-- Public  : tuition_for_student, tuition_for_credits,
--           student_transcript, course_report
-- Author  : Kalisa Jedidia | ID: 29565
-- ===========================================
CREATE OR REPLACE PACKAGE report_pkg IS

FUNCTION tuition_for_student (p_student_id IN NUMBER) RETURN NUMBER;

FUNCTION tuition_for_credits (p_credits IN NUMBER) RETURN NUMBER;

PROCEDURE student_transcript (p_student_id IN NUMBER);

PROCEDURE course_report (p_department IN VARCHAR2 DEFAULT NULL);

END report_pkg;
/

CREATE OR REPLACE PACKAGE BODY report_pkg IS

-- -------------------------------------------
-- FUNCTION: tuition_for_credits
-- Purpose : tuition for a number of credits (credits * rate)
-- Params  : p_credits IN NUMBER
-- Returns : NUMBER (RWF)
-- Rules   : R10
-- -------------------------------------------
FUNCTION tuition_for_credits (p_credits IN NUMBER) RETURN NUMBER
IS
BEGIN
RETURN NVL(p_credits, 0) * reg_constants_pkg.c_tuition_per_credit;
END tuition_for_credits;

-- -------------------------------------------
-- FUNCTION: tuition_for_student
-- Purpose : tuition of a student, counted over the Active enrollments;
--           calls tuition_for_credits
-- Params  : p_student_id IN NUMBER
-- Returns : NUMBER (RWF), 0 when there are no Active enrollments
-- Rules   : R10
-- -------------------------------------------
FUNCTION tuition_for_student (p_student_id IN NUMBER) RETURN NUMBER
IS
v_credits NUMBER;
BEGIN
SELECT NVL(SUM(c.credits), 0)
INTO v_credits
FROM enrollments e
JOIN courses c
ON c.course_id = e.course_id
WHERE e.student_id = p_student_id
AND e.status     = reg_constants_pkg.c_enrollment_active;

RETURN tuition_for_credits(v_credits);
END tuition_for_student;

-- -------------------------------------------
-- PROCEDURE: student_transcript
-- Purpose : prints one line per course of a student, then the GPA,
--           the total credits and the tuition
-- Params  : p_student_id IN NUMBER
-- Rules   : R6, R10
-- -------------------------------------------
PROCEDURE student_transcript (p_student_id IN NUMBER)
IS
v_gpa     students.gpa%TYPE;
v_credits NUMBER := 0;
v_lines   NUMBER := 0;
BEGIN
BEGIN
SELECT gpa
INTO v_gpa
FROM students
WHERE student_id = p_student_id;
EXCEPTION
WHEN NO_DATA_FOUND THEN
DBMS_OUTPUT.PUT_LINE('Unknown student: ' || p_student_id);
RETURN;
END;

DBMS_OUTPUT.PUT_LINE('TRANSCRIPT - ' || reg_util_pkg.student_name(p_student_id)
|| ' (ID ' || p_student_id || ')');
DBMS_OUTPUT.PUT_LINE('==========================================');

FOR r IN (SELECT c.course_code, c.course_name, c.credits, e.score, e.status
FROM enrollments e
JOIN courses c
ON c.course_id = e.course_id
WHERE e.student_id = p_student_id
ORDER BY c.course_code)
LOOP
v_lines := v_lines + 1;
DBMS_OUTPUT.PUT_LINE(RPAD(r.course_code, 9)
|| RPAD(r.course_name, 30)
|| LPAD(r.credits, 2) || ' cr  '
|| RPAD(CASE WHEN r.score IS NULL THEN 'Not graded'
ELSE RTRIM(TO_CHAR(r.score, 'FM990.9'), '.') END, 12)
|| NVL(reg_util_pkg.letter_grade(r.score), '-'));

IF r.status = reg_constants_pkg.c_enrollment_active THEN
v_credits := v_credits + r.credits;
END IF;
END LOOP;

IF v_lines = 0 THEN
DBMS_OUTPUT.PUT_LINE('No enrollments');
END IF;

DBMS_OUTPUT.PUT_LINE('------------------------------------------');
DBMS_OUTPUT.PUT_LINE('GPA           : ' || NVL(TO_CHAR(v_gpa, 'FM0.00'), 'n/a'));
DBMS_OUTPUT.PUT_LINE('Total credits : ' || v_credits);
DBMS_OUTPUT.PUT_LINE('Tuition       : '
|| reg_util_pkg.format_rwf(tuition_for_student(p_student_id)));
END student_transcript;

-- -------------------------------------------
-- PROCEDURE: course_report
-- Purpose : prints a report for the courses of a department (all
--           departments when NULL): instructor, seats left, graded,
--           ungraded, average and grade distribution, then a total line
-- Params  : p_department IN VARCHAR2 DEFAULT NULL
-- Rules   : R3, R6
-- -------------------------------------------
PROCEDURE course_report (p_department IN VARCHAR2 DEFAULT NULL)
IS
-- outer cursor: the courses of the department
CURSOR c_courses IS
SELECT course_id,
course_code,
course_name,
instructor
FROM courses
WHERE p_department IS NULL
OR department = p_department
ORDER BY course_code;

-- inner cursor with a parameter: the enrollments of one course
CURSOR c_enrollments (p_course_id courses.course_id%TYPE) IS
SELECT score
FROM enrollments
WHERE course_id = p_course_id;

v_course   c_courses%ROWTYPE;

-- counters of one course
v_graded   NUMBER;
v_ungraded NUMBER;
v_sum      NUMBER;
v_a        NUMBER;
v_b        NUMBER;
v_c        NUMBER;
v_d        NUMBER;
v_f        NUMBER;

-- counters of the whole department
t_courses  NUMBER := 0;
t_graded   NUMBER := 0;
t_ungraded NUMBER := 0;
t_sum      NUMBER := 0;
t_a        NUMBER := 0;
t_b        NUMBER := 0;
t_c        NUMBER := 0;
t_d        NUMBER := 0;
t_f        NUMBER := 0;
BEGIN
DBMS_OUTPUT.PUT_LINE('COURSE REPORT - ' || NVL(p_department, 'All departments'));
DBMS_OUTPUT.PUT_LINE('==========================================');

OPEN c_courses;
LOOP
FETCH c_courses INTO v_course;
EXIT WHEN c_courses%NOTFOUND;

v_graded := 0;  v_ungraded := 0;  v_sum := 0;
v_a := 0;  v_b := 0;  v_c := 0;  v_d := 0;  v_f := 0;

FOR r IN c_enrollments(v_course.course_id) LOOP
IF r.score IS NULL THEN
v_ungraded := v_ungraded + 1;
ELSE
v_graded := v_graded + 1;
v_sum    := v_sum + r.score;

CASE reg_util_pkg.letter_grade(r.score)
WHEN 'A' THEN v_a := v_a + 1;
WHEN 'B' THEN v_b := v_b + 1;
WHEN 'C' THEN v_c := v_c + 1;
WHEN 'D' THEN v_d := v_d + 1;
ELSE          v_f := v_f + 1;
END CASE;
END IF;
END LOOP;

DBMS_OUTPUT.PUT_LINE(v_course.course_code || ' - ' || v_course.course_name);
DBMS_OUTPUT.PUT_LINE('  Instructor : ' || NVL(v_course.instructor, 'Not assigned'));
DBMS_OUTPUT.PUT_LINE('  Seats left : ' || reg_util_pkg.seats_left(v_course.course_id));
DBMS_OUTPUT.PUT_LINE('  Graded     : ' || v_graded || '   Ungraded: ' || v_ungraded
|| '   Average: '
|| CASE WHEN v_graded = 0 THEN 'n/a'
ELSE TO_CHAR(ROUND(v_sum / v_graded, 2), 'FM990.00') END);
DBMS_OUTPUT.PUT_LINE('  Grades     : A=' || v_a || ' B=' || v_b || ' C=' || v_c
|| ' D=' || v_d || ' F=' || v_f);

t_courses  := t_courses + 1;
t_graded   := t_graded + v_graded;
t_ungraded := t_ungraded + v_ungraded;
t_sum      := t_sum + v_sum;
t_a := t_a + v_a;  t_b := t_b + v_b;  t_c := t_c + v_c;
t_d := t_d + v_d;  t_f := t_f + v_f;
END LOOP;
CLOSE c_courses;

DBMS_OUTPUT.PUT_LINE('------------------------------------------');
DBMS_OUTPUT.PUT_LINE('TOTAL (' || NVL(p_department, 'All departments') || '): '
|| t_courses || ' courses, ' || t_graded || ' graded, '
|| t_ungraded || ' ungraded, average '
|| CASE WHEN t_graded = 0 THEN 'n/a'
ELSE TO_CHAR(ROUND(t_sum / t_graded, 2), 'FM990.00') END
|| ', A=' || t_a || ' B=' || t_b || ' C=' || t_c
|| ' D=' || t_d || ' F=' || t_f);
END course_report;

END report_pkg;
/

-- ===========================================
-- TESTS for report_pkg
-- ===========================================

-- Test 1: tuition_for_student in a SELECT for students 1001 to 1010
-- (compare with the tuition baseline of 01_setup_and_baseline.sql)
SELECT s.student_id,
reg_util_pkg.student_name(s.student_id)                          AS full_name,
report_pkg.tuition_for_student(s.student_id)                     AS tuition,
reg_util_pkg.format_rwf(report_pkg.tuition_for_student(s.student_id)) AS tuition_text
FROM students s
WHERE s.student_id BETWEEN 1001 AND 1010
ORDER BY s.student_id;

-- Test 2: tuition_for_credits
SELECT report_pkg.tuition_for_credits(3) AS three_credits,
report_pkg.tuition_for_credits(14) AS fourteen_credits
FROM dual;

-- Test 3: student transcripts
BEGIN
report_pkg.student_transcript(1001);
END;
/

BEGIN
report_pkg.student_transcript(1010);
END;
/

-- Test 4: course report (Computer Science must agree with the
-- grade distribution query of 01_setup_and_baseline.sql)
BEGIN
report_pkg.course_report('Computer Science');
END;
/

BEGIN
report_pkg.course_report(p_department => 'English');
END;
/

BEGIN
report_pkg.course_report;
END;
/

-- Check that the package compiled
SELECT object_name, object_type, status
FROM user_objects
WHERE object_name = 'REPORT_PKG'
ORDER BY object_type;