/* NAMES: SEZERANO PACIFIC
   ID: 29732
   PL/SQL ASSIGNMENT 6
   */

-- Phase 4: Audit Report

CREATE OR REPLACE PACKAGE report_pkg AS
FUNCTION tuition_for_student(p_student_id IN NUMBER) RETURN NUMBER;
FUNCTION tuition_for_credits(p_credits IN NUMBER) RETURN NUMBER;
PROCEDURE student_transcript(p_student_id IN NUMBER);
PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL);
PROCEDURE audit_report(p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP));
END report_pkg;
/

CREATE OR REPLACE PACKAGE BODY report_pkg AS

FUNCTION tuition_for_credits(p_credits IN NUMBER) RETURN NUMBER IS
BEGIN
IF p_credits IS NULL THEN
RETURN NULL;
END IF;
RETURN p_credits * reg_constants_pkg.c_tuition_per_credit;
END tuition_for_credits;

FUNCTION tuition_for_student(p_student_id IN NUMBER) RETURN NUMBER IS
v_total_credits NUMBER;
BEGIN
SELECT NVL(SUM(c.credits), 0)
INTO v_total_credits
FROM ENROLLMENTS e
JOIN COURSES c ON e.course_id = c.course_id
WHERE e.student_id = p_student_id
AND e.status = reg_constants_pkg.c_enrollment_active;

RETURN tuition_for_credits(v_total_credits);
END tuition_for_student;

PROCEDURE student_transcript(p_student_id IN NUMBER) IS
CURSOR c_transcript IS
SELECT c.course_code, c.course_name, c.credits, e.score, e.grade, e.status
FROM ENROLLMENTS e
JOIN COURSES c ON e.course_id = c.course_id
WHERE e.student_id = p_student_id
ORDER BY c.course_code;
v_student_name  VARCHAR2(200);
v_gpa STUDENTS.gpa%TYPE;
v_total_credits NUMBER := 0;
v_tuition       NUMBER;
BEGIN
BEGIN
SELECT gpa INTO v_gpa
FROM STUDENTS
WHERE student_id = p_student_id;
EXCEPTION
WHEN NO_DATA_FOUND THEN
DBMS_OUTPUT.PUT_LINE('Student not found: ' || p_student_id);
RETURN;
END;

v_student_name := reg_util_pkg.student_name(p_student_id);

DBMS_OUTPUT.PUT_LINE('==========================================');
DBMS_OUTPUT.PUT_LINE('           STUDENT TRANSCRIPT');
DBMS_OUTPUT.PUT_LINE('==========================================');
DBMS_OUTPUT.PUT_LINE('Student ID: ' || p_student_id);
DBMS_OUTPUT.PUT_LINE('Student Name: ' || v_student_name);
DBMS_OUTPUT.PUT_LINE('------------------------------------------');
DBMS_OUTPUT.PUT_LINE('COURSE CODE | COURSE NAME | CREDITS | SCORE | GRADE');
DBMS_OUTPUT.PUT_LINE('------------------------------------------');
FOR r IN c_transcript LOOP
DBMS_OUTPUT.PUT_LINE(
r.course_code || ' | ' || r.course_name || ' | ' || r.credits || ' | ' ||NVL(TO_CHAR(r.score), 'Not graded') || ' | ' || NVL(r.grade, 'Not graded'));
IF r.status = reg_constants_pkg.c_enrollment_active THEN
v_total_credits := v_total_credits + r.credits;
END IF;
END LOOP;
v_tuition := tuition_for_student(p_student_id);
DBMS_OUTPUT.PUT_LINE('------------------------------------------');
DBMS_OUTPUT.PUT_LINE('GPA: ' || NVL(TO_CHAR(v_gpa), 'Not calculated'));
DBMS_OUTPUT.PUT_LINE('Total Active Credits: ' || v_total_credits);
DBMS_OUTPUT.PUT_LINE('Total Tuition: ' || reg_util_pkg.format_rwf(v_tuition));
DBMS_OUTPUT.PUT_LINE('==========================================');
END student_transcript;

PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL) IS
CURSOR c_courses IS
SELECT course_id, course_code, course_name, department, max_students
FROM COURSES
WHERE p_department IS NULL OR UPPER(department) = UPPER(p_department)
ORDER BY course_code;

CURSOR c_enrollments(p_course_id IN NUMBER) IS
SELECT score FROM ENROLLMENTS WHERE course_id = p_course_id;
v_course c_courses%ROWTYPE;
v_seats_left   NUMBER;
v_grade_a      NUMBER;
v_grade_b      NUMBER;
v_grade_c      NUMBER;
v_grade_d      NUMBER;
v_grade_f      NUMBER;
v_ungraded     NUMBER;
v_letter_grade VARCHAR2(1);
BEGIN
DBMS_OUTPUT.PUT_LINE('==========================================');
DBMS_OUTPUT.PUT_LINE('              COURSE REPORT');
DBMS_OUTPUT.PUT_LINE('==========================================');
DBMS_OUTPUT.PUT_LINE('Department: ' || NVL(p_department, 'ALL DEPARTMENTS'));

OPEN c_courses;
LOOP
FETCH c_courses INTO v_course;
EXIT WHEN c_courses%NOTFOUND;

v_grade_a    := 0;
v_grade_b    := 0;
v_grade_c    := 0;
v_grade_d    := 0;
v_grade_f    := 0;
v_ungraded   := 0;
v_seats_left := reg_util_pkg.seats_left(v_course.course_id);

DBMS_OUTPUT.PUT_LINE('');
DBMS_OUTPUT.PUT_LINE('------------------------------------------');
DBMS_OUTPUT.PUT_LINE('Course Code: ' || v_course.course_code);
DBMS_OUTPUT.PUT_LINE('Course Name: ' || v_course.course_name);
DBMS_OUTPUT.PUT_LINE('Department: ' || v_course.department);
DBMS_OUTPUT.PUT_LINE('Maximum Students: ' || v_course.max_students);
DBMS_OUTPUT.PUT_LINE('Seats Left: ' || v_seats_left);

FOR r IN c_enrollments(v_course.course_id) LOOP
IF r.score IS NULL THEN
v_ungraded := v_ungraded + 1;
ELSE
v_letter_grade := reg_util_pkg.letter_grade(r.score);
CASE v_letter_grade
WHEN 'A' THEN v_grade_a := v_grade_a + 1;
WHEN 'B' THEN v_grade_b := v_grade_b + 1;
WHEN 'C' THEN v_grade_c := v_grade_c + 1;
WHEN 'D' THEN v_grade_d := v_grade_d + 1;
WHEN 'F' THEN v_grade_f := v_grade_f + 1;
END CASE;
END IF;
END LOOP;

DBMS_OUTPUT.PUT_LINE('GRADE DISTRIBUTION');
DBMS_OUTPUT.PUT_LINE('A: ' || v_grade_a);
DBMS_OUTPUT.PUT_LINE('B: ' || v_grade_b);
DBMS_OUTPUT.PUT_LINE('C: ' || v_grade_c);
DBMS_OUTPUT.PUT_LINE('D: ' || v_grade_d);
DBMS_OUTPUT.PUT_LINE('F: ' || v_grade_f);
DBMS_OUTPUT.PUT_LINE('Ungraded: ' || v_ungraded);
END LOOP;
CLOSE c_courses;

DBMS_OUTPUT.PUT_LINE('');
DBMS_OUTPUT.PUT_LINE('==========================================');
DBMS_OUTPUT.PUT_LINE('END OF COURSE REPORT');
DBMS_OUTPUT.PUT_LINE('==========================================');
EXCEPTION
WHEN OTHERS THEN
IF c_courses%ISOPEN THEN
CLOSE c_courses;
END IF;
RAISE;
END course_report;

PROCEDURE audit_report(p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)) IS
v_insert_count NUMBER := 0;
v_update_count NUMBER := 0;
v_delete_count NUMBER := 0;

CURSOR c_enrollments IS
SELECT DISTINCT a.enrollment_id, s.first_name, s.last_name, c.course_code
FROM enrollment_audit a
LEFT JOIN students s ON a.student_id = s.student_id
LEFT JOIN courses c  ON a.course_id  = c.course_id
WHERE a.changed_at >= p_since
ORDER BY a.enrollment_id;

v_enrollment_id enrollment_audit.enrollment_id%TYPE;
v_first_name    students.first_name%TYPE;
v_last_name     students.last_name%TYPE;
v_course_code   courses.course_code%TYPE;

CURSOR c_audit(p_enr_id NUMBER) IS
SELECT action, old_score, new_score, old_grade, new_grade, changed_by, changed_at
FROM enrollment_audit
WHERE enrollment_id = p_enr_id
AND changed_at >= p_since
ORDER BY changed_at, audit_id;
BEGIN
DBMS_OUTPUT.PUT_LINE('===== ENROLLMENT AUDIT REPORT =====');
DBMS_OUTPUT.PUT_LINE('Since: ' || TO_CHAR(p_since, 'DD-MON-YYYY HH24:MI:SS'));

OPEN c_enrollments;
LOOP
FETCH c_enrollments INTO v_enrollment_id, v_first_name, v_last_name, v_course_code;
EXIT WHEN c_enrollments%NOTFOUND;

DBMS_OUTPUT.PUT_LINE(
'Enrollment ' || v_enrollment_id || ' | ' ||NVL(v_first_name, 'Unknown') || ' ' || NVL(v_last_name, 'Unknown') || ' | ' ||NVL(v_course_code, 'Unknown')
);

FOR audit_rec IN c_audit(v_enrollment_id) LOOP
DBMS_OUTPUT.PUT_LINE(
audit_rec.action ||
' score ' || NVL(TO_CHAR(audit_rec.old_score), 'NULL') || ' -> ' ||
NVL(TO_CHAR(audit_rec.new_score), 'NULL') ||
' grade ' || NVL(audit_rec.old_grade, 'NULL') || ' -> ' ||
NVL(audit_rec.new_grade, 'NULL') ||
' | by ' || NVL(audit_rec.changed_by, 'Unknown') ||
' at ' || TO_CHAR(audit_rec.changed_at, 'HH24:MI:SS')
);

CASE UPPER(audit_rec.action)
WHEN 'I' THEN v_insert_count := v_insert_count + 1;
WHEN 'U' THEN v_update_count := v_update_count + 1;
WHEN 'D' THEN v_delete_count := v_delete_count + 1;
END CASE;
END LOOP;
END LOOP;
CLOSE c_enrollments;

DBMS_OUTPUT.PUT_LINE('===== AUDIT SUMMARY =====');
DBMS_OUTPUT.PUT_LINE('INSERTS: ' || v_insert_count);
DBMS_OUTPUT.PUT_LINE('UPDATES: ' || v_update_count);
DBMS_OUTPUT.PUT_LINE('DELETES: ' || v_delete_count);
EXCEPTION
WHEN OTHERS THEN
IF c_enrollments%ISOPEN THEN
CLOSE c_enrollments;
END IF;
RAISE;
END audit_report;
END report_pkg;
/
SHOW ERRORS PACKAGE report_pkg;
SHOW ERRORS PACKAGE BODY report_pkg;

