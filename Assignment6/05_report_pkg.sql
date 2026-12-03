SET SERVEROUTPUT ON SIZE UNLIMITED;

-- ===========================================
-- PACKAGE : report_pkg
-- Purpose : tuition, student transcript, course report and (new) audit report
-- Public  : tuition_for_student, tuition_for_credits, student_transcript, course_report, audit_report
-- Author  : Mugisha Uwase Talia | ID: 29211
-- ===========================================
CREATE OR REPLACE PACKAGE report_pkg AS
FUNCTION  tuition_for_student (p_student_id IN NUMBER) RETURN NUMBER;
FUNCTION  tuition_for_credits (p_credits IN NUMBER) RETURN NUMBER;
PROCEDURE student_transcript  (p_student_id IN NUMBER);
PROCEDURE course_report   (p_department IN VARCHAR2 DEFAULT NULL);
PROCEDURE audit_report  (p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP));
END report_pkg;
/

CREATE OR REPLACE PACKAGE BODY report_pkg AS
-- tuition_for_credits | Purpose: credits times the tuition rate | Params: p_credits IN | Returns: NUMBER | Rules: R10
FUNCTION tuition_for_credits (p_credits IN NUMBER) RETURN NUMBER IS
BEGIN
RETURN p_credits * reg_constants_pkg.c_tuition_per_credit;
END tuition_for_credits;

-- tuition_for_student | Purpose: tuition over Active enrollments | Params: p_student_id IN | Returns: NUMBER | Rules: R10
FUNCTION tuition_for_student (p_student_id IN NUMBER) RETURN NUMBER IS
v_credits NUMBER;
 BEGIN
SELECT NVL(SUM(c.credits), 0) INTO v_credits
FROM  enrollments e
JOIN courses c ON c.course_id = e.course_id
WHERE e.student_id = p_student_id
AND e.status = reg_constants_pkg.c_enrollment_active;
RETURN tuition_for_credits(v_credits);
END tuition_for_student;

-- student_transcript | Purpose: one line per course, then GPA, Active credits and tuition
-- Params : p_student_id IN | Rules: R7, R10
PROCEDURE student_transcript (p_student_id IN NUMBER) IS
v_gpa  students.gpa%TYPE;
 v_credits NUMBER := 0;
BEGIN
DBMS_OUTPUT.PUT_LINE('===== Transcript: ' || reg_util_pkg.student_name(p_student_id) || ' =====');
FOR r IN (SELECT c.course_code, c.course_name, c.credits, e.score, e.grade, e.status
FROM  enrollments e
JOIN  courses c ON c.course_id = e.course_id
WHERE  e.student_id = p_student_id
ORDER  BY c.course_code)
LOOP
DBMS_OUTPUT.PUT_LINE(r.course_code || ' | ' || r.course_name || ' | Credits: ' || r.credits
|| ' | Score: ' || NVL(TO_CHAR(r.score), 'Not graded')
|| ' | Grade: ' || NVL(r.grade, '-'));
IF r.status = reg_constants_pkg.c_enrollment_active THEN
v_credits := v_credits + r.credits;
END IF;
END LOOP;
BEGIN
SELECT gpa INTO v_gpa FROM students WHERE student_id = p_student_id;
EXCEPTION
WHEN NO_DATA_FOUND THEN v_gpa := NULL;
END;
DBMS_OUTPUT.PUT_LINE('GPA: ' || NVL(TO_CHAR(v_gpa, 'FM0.00'), 'n/a')
|| ' | Total credits (Active): ' || v_credits
|| ' | Tuition: ' || reg_util_pkg.format_rwf(tuition_for_student(p_student_id)));
END student_transcript;

-- course_report | Purpose: seats left and grade distribution per course | Params: p_department IN DEFAULT NULL
-- Rules  : R3, R6
PROCEDURE course_report (p_department IN VARCHAR2 DEFAULT NULL) IS
CURSOR c_courses IS
SELECT course_id, course_code, course_name, instructor
FROM courses
WHERE  p_department IS NULL OR department = p_department
ORDER  BY course_code;
CURSOR c_enroll (p_course_id courses.course_id%TYPE) IS
SELECT score FROM enrollments WHERE course_id = p_course_id;
v_course c_courses%ROWTYPE;
v_enr c_enroll%ROWTYPE;
v_graded NUMBER;  v_ungraded NUMBER;  v_sum NUMBER;
v_a NUMBER; v_b NUMBER; v_c NUMBER; v_d NUMBER; v_f NUMBER;
v_t_courses NUMBER := 0;  v_t_graded NUMBER := 0;  v_t_sum NUMBER := 0;
BEGIN
DBMS_OUTPUT.PUT_LINE('===== Course Report: ' || NVL(p_department, 'All departments') || ' =====');
OPEN c_courses;
LOOP
FETCH c_courses INTO v_course;
EXIT WHEN c_courses%NOTFOUND;
v_graded := 0; v_ungraded := 0; v_sum := 0;
v_a := 0; v_b := 0; v_c := 0; v_d := 0; v_f := 0;
OPEN c_enroll(v_course.course_id);
LOOP
FETCH c_enroll INTO v_enr;
EXIT WHEN c_enroll%NOTFOUND;
IF v_enr.score IS NULL THEN
v_ungraded := v_ungraded + 1;
ELSE
v_graded := v_graded + 1;
v_sum := v_sum + v_enr.score;
CASE reg_util_pkg.letter_grade(v_enr.score)
 WHEN 'A' THEN v_a := v_a + 1;
 WHEN 'B' THEN v_b := v_b + 1;
 WHEN 'C' THEN v_c := v_c + 1;
 WHEN 'D' THEN v_d := v_d + 1;
 ELSE  
 v_f := v_f + 1;
END CASE;
END IF;
END LOOP;
CLOSE c_enroll;
DBMS_OUTPUT.PUT_LINE(v_course.course_code || ' - ' || v_course.course_name
|| ' | Instructor: ' || v_course.instructor);
DBMS_OUTPUT.PUT_LINE('  Seats left: ' || reg_util_pkg.seats_left(v_course.course_id)
|| ' | Graded: ' || v_graded || ' | Ungraded: ' || v_ungraded
|| ' | Average: ' || CASE WHEN v_graded = 0 THEN 'n/a'
ELSE TO_CHAR(ROUND(v_sum / v_graded, 2), 'FM990.00') END);
DBMS_OUTPUT.PUT_LINE('  Grades: A=' || v_a || ' B=' || v_b || ' C=' || v_c || ' D=' || v_d || ' F=' || v_f);
v_t_courses := v_t_courses + 1;
v_t_graded := v_t_graded + v_graded;
v_t_sum := v_t_sum + v_sum;
END LOOP;
CLOSE c_courses;
DBMS_OUTPUT.PUT_LINE('TOTAL: ' || v_t_courses || ' courses | ' || v_t_graded || ' graded | Average: '
|| CASE WHEN v_t_graded = 0 THEN 'n/a'
ELSE TO_CHAR(ROUND(v_t_sum / v_t_graded, 2), 'FM990.00') END);
END course_report;

-- audit_report | Purpose: prints the audit rows since p_since, per enrollment, with totals
 -- Params : p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP) | Rules: R7
PROCEDURE audit_report (p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)) IS
 -- outer explicit cursor: the distinct enrollments that have audit rows since p_since
CURSOR c_enr IS
SELECT DISTINCT enrollment_id, student_id, course_id
FROM  enrollment_audit
WHERE  changed_at >= p_since
ORDER  BY enrollment_id;
-- inner cursor with a parameter: the audit rows of one enrollment, in the order they happened
CURSOR c_aud (p_enrollment_id enrollment_audit.enrollment_id%TYPE) IS
SELECT action, old_status, new_status, old_score, new_score, old_grade, new_grade,
changed_by, changed_at
FROM  enrollment_audit
WHERE  enrollment_id = p_enrollment_id
AND  changed_at >= p_since
ORDER  BY changed_at, audit_id;
v_enr  c_enr%ROWTYPE;
v_code courses.course_code%TYPE;
v_i NUMBER := 0;  v_u NUMBER := 0;  v_d NUMBER := 0;
BEGIN
 DBMS_OUTPUT.PUT_LINE('===== Audit Report since ' || TO_CHAR(p_since, 'DD-MON-YYYY HH24:MI:SS') || ' =====');
OPEN c_enr;
LOOP
FETCH c_enr INTO v_enr;
EXIT WHEN c_enr%NOTFOUND;

SELECT MAX(course_code) INTO v_code FROM courses WHERE course_id = v_enr.course_id;
DBMS_OUTPUT.PUT_LINE('Enrollment ' || v_enr.enrollment_id || ' | '
|| reg_util_pkg.student_name(v_enr.student_id) || ' | ' || NVL(v_code, '?'));

FOR a IN c_aud(v_enr.enrollment_id) LOOP
-- CASE inside the loop counts the inserts, updates and deletes
CASE a.action
WHEN 'I' THEN v_i := v_i + 1;
WHEN 'U' THEN v_u := v_u + 1;
ELSE 
v_d := v_d + 1;
END CASE;
DBMS_OUTPUT.PUT_LINE('  ' || a.action
|| ' | score '  || NVL(TO_CHAR(a.old_score), '-') || ' -> ' || NVL(TO_CHAR(a.new_score), '-')
|| ' | grade '  || NVL(a.old_grade, '-')          || ' -> ' || NVL(a.new_grade, '-')
|| CASE WHEN NVL(a.old_status, '-') <> NVL(a.new_status, '-')
THEN ' | status ' || NVL(a.old_status, '-') || ' -> ' || NVL(a.new_status, '-') END
|| ' | by ' || a.changed_by || ' at ' || TO_CHAR(a.changed_at, 'HH24:MI:SS'));
END LOOP;
END LOOP;
CLOSE c_enr;
DBMS_OUTPUT.PUT_LINE('Inserts: ' || v_i || ' | Updates: ' || v_u || ' | Deletes: ' || v_d);
END audit_report;

END report_pkg;
/

-- ===========================================
-- PHASE 4 TEST: audit_report on two real updates (rolled back afterwards)
-- ===========================================
BEGIN
    UPDATE enrollments SET score = score WHERE enrollment_id IN (1, 2);
    report_pkg.audit_report;
    ROLLBACK;
END;
/
