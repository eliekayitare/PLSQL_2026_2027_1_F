/* NAMES: SEZERANO PACIFIC
   ID: 29732
   PL/SQL ASSIGNMENT 6
   */

-- Phase 5.1: Go-Live Test (Single Transaction + ROLLBACK)

SET SERVEROUTPUT ON SIZE UNLIMITED
SET DEFINE OFF

DECLARE
v_cnt NUMBER;
v_first_name students.first_name%TYPE;
v_last_name students.last_name%TYPE;
v_email students.email%TYPE;
v_status students.status%TYPE;
v_score enrollments.score%TYPE;
v_grade enrollments.grade%TYPE;
v_enr_date enrollments.enrollment_date%TYPE;
v_g5_enr_id enrollments.enrollment_id%TYPE;
v_max_students  courses.max_students%TYPE;
v_ins_cnt NUMBER;
v_upd_cnt NUMBER;
v_del_cnt NUMBER;
v_stu_cnt NUMBER;
v_enr_cnt NUMBER;
v_aud_cnt NUMBER;
BEGIN
DBMS_OUTPUT.PUT_LINE('=== STARTING GO-LIVE TEST SUITE (G1 - G18) ===');
-- G1: Re-score existing graded enrollments to align grades with R5
BEGIN
UPDATE enrollments SET score = score WHERE score IS NOT NULL;
v_cnt := SQL%ROWCOUNT;
SELECT COUNT(*) INTO v_cnt FROM enrollments e JOIN courses c ON c.course_id = e.course_id WHERE e.score IS NOT NULL AND NVL(e.grade, '##') <> CASE
WHEN ROUND(e.score * 2) / 2 >= 90 THEN 'A'
WHEN ROUND(e.score * 2) / 2 >= 80 THEN 'B'
WHEN ROUND(e.score * 2) / 2 >= 70 THEN 'C'
WHEN ROUND(e.score * 2) / 2 >= 60 THEN 'D'
ELSE 'F'
END;
IF v_cnt = 0 THEN
DBMS_OUTPUT.PUT_LINE('G1: PASS (0 grade mismatches remaining)');
ELSE
DBMS_OUTPUT.PUT_LINE('G1: FAIL - ' || v_cnt || ' grade mismatches remain');
END IF;
EXCEPTION
WHEN OTHERS THEN
DBMS_OUTPUT.PUT_LINE('G1: FAIL - ' || SQLERRM);
END;
-- G2: Insert student with mixed-case name/email and NULL status
BEGIN
INSERT INTO students (first_name, last_name, email)
VALUES ('jane', 'DOE', 'Jane.Doe@Email.com');
SELECT first_name, last_name, email, status INTO v_first_name, v_last_name, v_email, v_status FROM students WHERE LOWER(email) = 'jane.doe@email.com';
IF v_first_name = 'Jane' AND v_last_name = 'Doe'
AND v_email = 'jane.doe@email.com' AND v_status = 'Active' THEN
DBMS_OUTPUT.PUT_LINE('G2: PASS (' || v_first_name || ' / ' || v_last_name || ' / ' || v_email || ' / ' || v_status || ')');
ELSE
DBMS_OUTPUT.PUT_LINE('G2: FAIL - got ' || v_first_name || ' / ' || v_last_name || ' / ' || v_email || ' / ' || v_status);
END IF;
EXCEPTION
WHEN OTHERS THEN
DBMS_OUTPUT.PUT_LINE('G2: FAIL - ' || SQLERRM);
END;

-- G3: Invalid email -> expect -20101
BEGIN
INSERT INTO students (first_name, last_name, email, status)
VALUES ('Jane', 'Doe', 'jane.doe-at-email', 'Active');
DBMS_OUTPUT.PUT_LINE('G3: FAIL - expected -20101 but succeeded');
EXCEPTION
WHEN OTHERS THEN
IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
DBMS_OUTPUT.PUT_LINE('G3: PASS (-20101)');
ELSE
DBMS_OUTPUT.PUT_LINE('G3: FAIL - ' || SQLERRM);
END IF;
END;

-- G4: Update student 1001 status to 'Expelled' -> expect -20101
BEGIN
UPDATE students
SET status = 'Expelled'
WHERE student_id = 1001;
DBMS_OUTPUT.PUT_LINE('G4: FAIL - expected -20101 but succeeded');
EXCEPTION
WHEN OTHERS THEN
IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
DBMS_OUTPUT.PUT_LINE('G4: PASS (-20101)');
ELSE
DBMS_OUTPUT.PUT_LINE('G4: FAIL - ' || SQLERRM);
END IF;
END;

-- G5: Insert enrollment for student 1010, course 103, no date or status
BEGIN
INSERT INTO enrollments (student_id, course_id)
VALUES (1010, 103);
SELECT enrollment_id, enrollment_date, status
INTO v_g5_enr_id, v_enr_date, v_status
FROM enrollments
WHERE student_id = 1010
AND course_id = 103
ORDER BY enrollment_id DESC
FETCH FIRST 1 ROWS ONLY;
IF TRUNC(v_enr_date) = TRUNC(SYSDATE) AND v_status = 'Active' THEN
DBMS_OUTPUT.PUT_LINE('G5: PASS (ID=' || v_g5_enr_id || ', status=' || v_status || ')');
ELSE
DBMS_OUTPUT.PUT_LINE('G5: FAIL - date=' || v_enr_date || ', status=' || v_status);
END IF;
EXCEPTION
WHEN OTHERS THEN
DBMS_OUTPUT.PUT_LINE('G5: FAIL - ' || SQLERRM);
END;
-- G6: Insert enrollment for student 1016, course 110 -> expect -20109
BEGIN
INSERT INTO enrollments (student_id, course_id)
VALUES (1016, 110);
DBMS_OUTPUT.PUT_LINE('G6: FAIL - expected -20109 but succeeded');
EXCEPTION
WHEN OTHERS THEN
IF SQLCODE = trg_support_pkg.c_err_gpa_too_low THEN
DBMS_OUTPUT.PUT_LINE('G6: PASS (-20109)');
ELSE
DBMS_OUTPUT.PUT_LINE('G6: FAIL - ' || SQLERRM);
END IF;
END;
-- G7: Update student 1049 status to 'Suspended' -> 1 enrollment set to 'Dropped'
BEGIN
UPDATE students
SET status = 'Suspended'
WHERE student_id = 1049;
SELECT COUNT(*)
INTO v_cnt
FROM enrollments
WHERE student_id = 1049
AND status = 'Dropped';
IF v_cnt = 1 THEN
DBMS_OUTPUT.PUT_LINE('G7: PASS (' || v_cnt || ' enrollment set to Dropped)');
ELSE
DBMS_OUTPUT.PUT_LINE('G7: FAIL - dropped count = ' || v_cnt);
END IF;
EXCEPTION
WHEN OTHERS THEN
DBMS_OUTPUT.PUT_LINE('G7: FAIL - ' || SQLERRM);
END;

-- G8: Insert enrollment for student 1049, course 105 -> expect -20102
BEGIN
INSERT INTO enrollments (student_id, course_id)
VALUES (1049, 105);
DBMS_OUTPUT.PUT_LINE('G8: FAIL - expected -20102 but succeeded');
EXCEPTION
WHEN OTHERS THEN
IF SQLCODE = trg_support_pkg.c_err_student_not_active THEN
DBMS_OUTPUT.PUT_LINE('G8: PASS (-20102)');
ELSE
DBMS_OUTPUT.PUT_LINE('G8: FAIL - ' || SQLERRM);
END IF;
END;

-- G9: Update course 115 max_students = 3 -> allowed (3 Active enrollments)
BEGIN
UPDATE courses
SET max_students = 3
WHERE course_id = 115;
SELECT max_students INTO v_max_students FROM courses WHERE course_id = 115;

IF v_max_students = 3 THEN
DBMS_OUTPUT.PUT_LINE('G9: PASS (max_students set to 3)');
ELSE
DBMS_OUTPUT.PUT_LINE('G9: FAIL - max_students = ' || v_max_students);
END IF;
EXCEPTION
WHEN OTHERS THEN
DBMS_OUTPUT.PUT_LINE('G9: FAIL - ' || SQLERRM);
END;
-- G10: Insert enrollment for student 1020, course 115 -> expect -20103
BEGIN
INSERT INTO enrollments (student_id, course_id)
VALUES (1020, 115);
DBMS_OUTPUT.PUT_LINE('G10: FAIL - expected -20103 but succeeded');
EXCEPTION
WHEN OTHERS THEN
IF SQLCODE = trg_support_pkg.c_err_course_full THEN
DBMS_OUTPUT.PUT_LINE('G10: PASS (-20103)');
ELSE
DBMS_OUTPUT.PUT_LINE('G10: FAIL - ' || SQLERRM);
END IF;
END;
-- G11: Update course 115 max_students = 2 -> expect -20107
BEGIN
UPDATE courses SET max_students = 2 
WHERE course_id = 115;
DBMS_OUTPUT.PUT_LINE('G11: FAIL - expected -20107 but succeeded');
EXCEPTION
WHEN OTHERS THEN
IF SQLCODE = trg_support_pkg.c_err_capacity_too_low THEN
DBMS_OUTPUT.PUT_LINE('G11: PASS (-20107)');
ELSE
DBMS_OUTPUT.PUT_LINE('G11: FAIL - ' || SQLERRM);
END IF;
END;
-- G12: Update G5 enrollment score = 87.3 -> stored as 87.5, grade B
BEGIN
UPDATE enrollments
SET score = 87.3
WHERE enrollment_id = v_g5_enr_id;
SELECT score, grade INTO v_score, v_grade FROM enrollments WHERE enrollment_id = v_g5_enr_id;
IF v_score = 87.5 AND v_grade = 'B' THEN
DBMS_OUTPUT.PUT_LINE('G12: PASS (score=' || v_score || ', grade=' || v_grade || ')');
ELSE
DBMS_OUTPUT.PUT_LINE('G12: FAIL - score=' || v_score || ', grade=' || v_grade);
END IF;
EXCEPTION
WHEN OTHERS THEN
DBMS_OUTPUT.PUT_LINE('G12: FAIL - ' || SQLERRM);
END;

-- G13: Update enrollment 5 score = 105 -> expect -20104
BEGIN
UPDATE enrollments
SET score = 105 WHERE enrollment_id = 5;
DBMS_OUTPUT.PUT_LINE('G13: FAIL - expected -20104 but succeeded');
EXCEPTION
WHEN OTHERS THEN
IF SQLCODE = trg_support_pkg.c_err_invalid_score THEN
DBMS_OUTPUT.PUT_LINE('G13: PASS (-20104)');
ELSE
DBMS_OUTPUT.PUT_LINE('G13: FAIL - ' || SQLERRM);
END IF;
END;
-- G14: Update enrollment 5 grade = 'A' -> expect -20105
BEGIN
UPDATE enrollments
SET grade = 'A'
WHERE enrollment_id = 5;
DBMS_OUTPUT.PUT_LINE('G14: FAIL - expected -20105 but succeeded');
EXCEPTION
WHEN OTHERS THEN
IF SQLCODE = trg_support_pkg.c_err_grade_change THEN 
DBMS_OUTPUT.PUT_LINE('G14: PASS (-20105)');
ELSE
DBMS_OUTPUT.PUT_LINE('G14: FAIL - ' || SQLERRM);
END IF;
END;
-- G15: Delete course 101 -> expect -20106
BEGIN
DELETE FROM courses WHERE course_id = 101;
DBMS_OUTPUT.PUT_LINE('G15: FAIL - expected -20106 but succeeded');
EXCEPTION
WHEN OTHERS THEN
IF SQLCODE = trg_support_pkg.c_err_course_in_use THEN
DBMS_OUTPUT.PUT_LINE('G15: PASS (-20106)');
ELSE
DBMS_OUTPUT.PUT_LINE('G15: FAIL - ' || SQLERRM);
END IF;
END;

-- G16: Maintenance mode ON, DELETE enrollment 75 -> expect -20108, then OFF
BEGIN
trg_support_pkg.set_maintenance_mode(TRUE);
BEGIN
DELETE FROM enrollments WHERE enrollment_id = 75;
DBMS_OUTPUT.PUT_LINE('G16: FAIL - expected -20108 but succeeded');
EXCEPTION
WHEN OTHERS THEN
IF SQLCODE = trg_support_pkg.c_err_maintenance_mode THEN
DBMS_OUTPUT.PUT_LINE('G16: PASS (-20108)');
ELSE
DBMS_OUTPUT.PUT_LINE('G16: FAIL - ' || SQLERRM);
END IF;
END;
trg_support_pkg.set_maintenance_mode(FALSE);
EXCEPTION
WHEN OTHERS THEN
trg_support_pkg.set_maintenance_mode(FALSE);
DBMS_OUTPUT.PUT_LINE('G16: FAIL - ' || SQLERRM);
END;

-- G17: Count ENROLLMENT_AUDIT rows by action for this run
SELECT NVL(SUM(CASE WHEN action = 'I' THEN 1 ELSE 0 END), 0),
NVL(SUM(CASE WHEN action = 'U' THEN 1 ELSE 0 END), 0),
NVL(SUM(CASE WHEN action = 'D' THEN 1 ELSE 0 END), 0)
INTO v_ins_cnt, v_upd_cnt, v_del_cnt
FROM enrollment_audit;
DBMS_OUTPUT.PUT_LINE('G17: Audit counts -> I=' || v_ins_cnt || ', U=' || v_upd_cnt || ', D=' || v_del_cnt);

-- Audit Report before ROLLBACK
report_pkg.audit_report(TRUNC(SYSTIMESTAMP));
END;
/

-- G18: ROLLBACK and verify original state
ROLLBACK;

SELECT COUNT(*) AS enrollment_count FROM enrollments;
SELECT COUNT(*) AS student_count    FROM students;
SELECT course_id, max_students    FROM courses WHERE course_id = 115;
SELECT COUNT(*) AS audit_row_count  FROM enrollment_audit;