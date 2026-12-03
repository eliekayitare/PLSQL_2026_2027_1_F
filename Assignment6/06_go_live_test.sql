-- ======================================================
-- SCRIPT : 06_go_live_test.sql (Phase 5.1)
-- Purpose: attack the tables with PLAIN SQL (no registrar_pkg), one transaction,
--          then ROLLBACK and prove the data is back.
-- Author  : Nadia Niyompano | ID: 29124
-- Needs  : all triggers from scripts 03-04. NOT NULL columns of STUDENTS other
--          than those inserted in G2/G3 must be added to those INSERTs.
-- =========================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET DEFINE ON
SET LINESIZE 200

COLUMN ma NEW_VALUE v_max_audit NOPRINT
SELECT NVL(MAX(audit_id), 0) AS ma FROM enrollment_audit;
SELECT COUNT(*) AS enrollments_before FROM enrollments;
SELECT COUNT(*) AS students_before  FROM students;
SELECT max_students AS course_115_before FROM courses WHERE course_id = 115;

DECLARE
v_start TIMESTAMP := SYSTIMESTAMP;
v_orig_max NUMBER;      
v_g5 NUMBER;     
v_graded NUMBER;     
v_new_stu NUMBER;
v_n  NUMBER;
v_cnt_i NUMBER; v_cnt_u NUMBER; v_cnt_d NUMBER;
r_stu  students%ROWTYPE;
v_stat  enrollments.status%TYPE;
v_date  enrollments.enrollment_date%TYPE;
v_score  enrollments.score%TYPE;
v_grade  enrollments.grade%TYPE;
BEGIN
SELECT MAX(enrollment_id) INTO v_orig_max FROM enrollments;
SELECT MIN(enrollment_id) INTO v_graded FROM enrollments WHERE score IS NOT NULL;
v_g5 := v_orig_max + 1;

--   G1
BEGIN
UPDATE enrollments SET score = score WHERE score IS NOT NULL;
v_n := SQL%ROWCOUNT;
SELECT COUNT(*) INTO v_cnt_i FROM enrollments e
WHERE  e.score IS NOT NULL
AND    NVL(e.grade, '~') <> CASE
WHEN e.score >= 90 THEN 'A' 
WHEN e.score >= 80 THEN 'B'
WHEN e.score >= 70 THEN 'C'
WHEN e.score >= 60 THEN 'D'
ELSE 'F' 
END;
DBMS_OUTPUT.PUT_LINE('G1  ' || CASE WHEN v_cnt_i = 0 THEN 'PASS' ELSE 'FAIL' END
|| ': rows updated=' || v_n || ', grade mismatches now=' || v_cnt_i);
EXCEPTION 
WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('G1  FAIL: ' || SQLERRM);
END;

--   G2
BEGIN
SELECT NVL(MAX(student_id), 0) + 1 INTO v_new_stu FROM students;
INSERT INTO students (student_id, first_name, last_name, email)
VALUES (v_new_stu, ' jane ', ' DOE', 'Jane.Doe@Email.com');
SELECT * INTO r_stu FROM students WHERE student_id = v_new_stu;
DBMS_OUTPUT.PUT_LINE('G2  ' ||
CASE WHEN r_stu.first_name = 'Jane' AND r_stu.last_name = 'Doe'
AND r_stu.email = 'jane.doe@email.com' AND r_stu.status = 'Active'
THEN 'PASS' ELSE 'FAIL' END
|| ': ' || r_stu.first_name || '/' || r_stu.last_name || '/' || r_stu.email
|| '/' || r_stu.status);
EXCEPTION 
WHEN OTHERS THEN 
DBMS_OUTPUT.PUT_LINE('G2  FAIL: ' || SQLERRM);
END;

--   G3
BEGIN
INSERT INTO students (student_id, first_name, last_name, email)
VALUES (v_new_stu + 1, 'Bad', 'Mail', 'jane.doe-at-email');
DBMS_OUTPUT.PUT_LINE('G3  FAIL: no error raised');
EXCEPTION 
WHEN OTHERS THEN
IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
DBMS_OUTPUT.PUT_LINE('G3  PASS: ' || SQLERRM);
ELSE DBMS_OUTPUT.PUT_LINE('G3  FAIL: ' || SQLERRM); END IF;
END;

--   G4
BEGIN
UPDATE students SET status = 'Expelled' WHERE student_id = 1001;
DBMS_OUTPUT.PUT_LINE('G4  FAIL: no error raised');
EXCEPTION 
WHEN OTHERS THEN
IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
DBMS_OUTPUT.PUT_LINE('G4  PASS: ' || SQLERRM);
ELSE DBMS_OUTPUT.PUT_LINE('G4  FAIL: ' || SQLERRM); END IF;
END;

--   G5
BEGIN
INSERT INTO enrollments (enrollment_id, student_id, course_id)
VALUES (v_g5, 1010, 103);
SELECT status, enrollment_date INTO v_stat, v_date
FROM  enrollments WHERE enrollment_id = v_g5;
DBMS_OUTPUT.PUT_LINE('G5  ' ||
CASE WHEN v_stat = 'Active' AND TRUNC(v_date) = TRUNC(SYSDATE) THEN 'PASS' ELSE 'FAIL' END
|| ': status=' || v_stat || ', date=' || TO_CHAR(v_date, 'YYYY-MM-DD'));
EXCEPTION 
WHEN OTHERS THEN 
DBMS_OUTPUT.PUT_LINE('G5  FAIL: ' || SQLERRM);
END;

--   G6
BEGIN
INSERT INTO enrollments (enrollment_id, student_id, course_id)
VALUES (v_g5 + 1, 1016, 110);
DBMS_OUTPUT.PUT_LINE('G6  FAIL: no error raised');
EXCEPTION 
WHEN OTHERS THEN
IF SQLCODE = trg_support_pkg.c_err_gpa_too_low THEN
DBMS_OUTPUT.PUT_LINE('G6  PASS: ' || SQLERRM);
ELSE
DBMS_OUTPUT.PUT_LINE('G6  FAIL: ' || SQLERRM);
END IF;
END;

--   G7
BEGIN
UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
SELECT COUNT(*) INTO v_n FROM enrollments
WHERE  student_id = 1049 AND status = trg_support_pkg.c_enroll_dropped;
DBMS_OUTPUT.PUT_LINE('G7  ' || CASE WHEN v_n = 1 THEN 'PASS' ELSE 'FAIL' END
|| ': Dropped enrollments of 1049 = ' || v_n);
EXCEPTION
WHEN OTHERS THEN 
DBMS_OUTPUT.PUT_LINE('G7  FAIL: ' || SQLERRM);
END;

--   G8
BEGIN
INSERT INTO enrollments (enrollment_id, student_id, course_id)
VALUES (v_g5 + 1, 1049, 105);
DBMS_OUTPUT.PUT_LINE('G8  FAIL: no error raised');
EXCEPTION WHEN OTHERS THEN
IF SQLCODE = trg_support_pkg.c_err_student_not_active THEN
DBMS_OUTPUT.PUT_LINE('G8  PASS: ' || SQLERRM);
ELSE DBMS_OUTPUT.PUT_LINE('G8  FAIL: ' || SQLERRM); END IF;
END;

--   G9
BEGIN
UPDATE courses SET max_students = 3 WHERE course_id = 115;
DBMS_OUTPUT.PUT_LINE('G9  PASS: allowed, rows=' || SQL%ROWCOUNT);
EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('G9  FAIL: ' || SQLERRM);
END;

--   G10
BEGIN
INSERT INTO enrollments (enrollment_id, student_id, course_id)
VALUES (v_g5 + 1, 1020, 115);
DBMS_OUTPUT.PUT_LINE('G10 FAIL: no error raised');
EXCEPTION WHEN OTHERS THEN
IF SQLCODE = trg_support_pkg.c_err_course_full THEN
SELECT COUNT(*) INTO v_n FROM enrollments WHERE enrollment_id = v_g5 + 1;
DBMS_OUTPUT.PUT_LINE('G10 PASS: ' || SQLERRM || ' | rows left from the insert=' || v_n);
ELSE 
DBMS_OUTPUT.PUT_LINE('G10 FAIL: ' || SQLERRM); 
END IF;
END;

--   G11
BEGIN
UPDATE courses SET max_students = 2 WHERE course_id = 115;
DBMS_OUTPUT.PUT_LINE('G11 FAIL: no error raised');
EXCEPTION WHEN OTHERS THEN
IF SQLCODE = trg_support_pkg.c_err_capacity_too_low THEN
DBMS_OUTPUT.PUT_LINE('G11 PASS: ' || SQLERRM);
ELSE
DBMS_OUTPUT.PUT_LINE('G11 FAIL: ' || SQLERRM); 
END IF;
END;

--   G12
BEGIN
UPDATE enrollments SET score = 87.3 WHERE enrollment_id = v_g5;
SELECT score, grade INTO v_score, v_grade FROM enrollments WHERE enrollment_id = v_g5;
DBMS_OUTPUT.PUT_LINE('G12 ' ||
CASE WHEN v_score = 87.5 AND v_grade = 'B' THEN 'PASS' ELSE 'FAIL' END
|| ': score=' || v_score || ', grade=' || v_grade);
EXCEPTION 
WHEN OTHERS THEN 
DBMS_OUTPUT.PUT_LINE('G12 FAIL: ' || SQLERRM);
END;

--   G13
BEGIN
UPDATE enrollments SET score = 105 WHERE enrollment_id = v_graded;
DBMS_OUTPUT.PUT_LINE('G13 FAIL: no error raised');
EXCEPTION WHEN OTHERS THEN
IF SQLCODE = trg_support_pkg.c_err_invalid_score THEN
DBMS_OUTPUT.PUT_LINE('G13 PASS: ' || SQLERRM);
ELSE 
DBMS_OUTPUT.PUT_LINE('G13 FAIL: ' || SQLERRM); 
END IF;
END;

--   G14
BEGIN
UPDATE enrollments SET grade = 'A' WHERE enrollment_id = v_graded;
DBMS_OUTPUT.PUT_LINE('G14 FAIL: no error raised');
EXCEPTION WHEN OTHERS THEN
IF SQLCODE = trg_support_pkg.c_err_grade_change THEN
DBMS_OUTPUT.PUT_LINE('G14 PASS: ' || SQLERRM);
ELSE 
DBMS_OUTPUT.PUT_LINE('G14 FAIL: ' || SQLERRM); 
END IF;
END;

--   G15
BEGIN
DELETE FROM courses WHERE course_id = 101;
DBMS_OUTPUT.PUT_LINE('G15 FAIL: no error raised');
EXCEPTION WHEN OTHERS THEN
IF SQLCODE = trg_support_pkg.c_err_course_in_use THEN
DBMS_OUTPUT.PUT_LINE('G15 PASS: ' || SQLERRM);
ELSE 
DBMS_OUTPUT.PUT_LINE('G15 FAIL: ' || SQLERRM); 
END IF;
END;

--   G16 (maintenance mode is always switched off again)
trg_support_pkg.set_maintenance_mode(TRUE);
BEGIN
DELETE FROM enrollments WHERE enrollment_id = v_orig_max;
DBMS_OUTPUT.PUT_LINE('G16 FAIL: no error raised');
EXCEPTION WHEN OTHERS THEN
IF SQLCODE = trg_support_pkg.c_err_maintenance_mode THEN
DBMS_OUTPUT.PUT_LINE('G16 PASS: ' || SQLERRM);
ELSE 
DBMS_OUTPUT.PUT_LINE('G16 FAIL: ' || SQLERRM); 
END IF;
END;
trg_support_pkg.set_maintenance_mode(FALSE);

--   G17
BEGIN
SELECT COUNT(CASE WHEN action = 'I' THEN 1 END),
COUNT(CASE WHEN action = 'U' THEN 1 END),
COUNT(CASE WHEN action = 'D' THEN 1 END)
INTO   v_cnt_i, v_cnt_u, v_cnt_d
FROM   enrollment_audit WHERE audit_id > &v_max_audit;
DBMS_OUTPUT.PUT_LINE('G17 ' ||
CASE WHEN v_cnt_i = 1 AND v_cnt_u = 73 AND v_cnt_d = 0 THEN 'PASS' ELSE 'FAIL' END
|| ': I=' || v_cnt_i || ' U=' || v_cnt_u || ' D=' || v_cnt_d);
END;

DBMS_OUTPUT.PUT_LINE('---- audit_report ----');
report_pkg.audit_report(v_start);
END;
/

ROLLBACK;

-- G18 proof that everything is back
SELECT COUNT(*) AS enrollments_after_rollback FROM enrollments;            
SELECT COUNT(*) AS students_after_rollback FROM students;              
SELECT max_students AS course_115_after FROM courses WHERE course_id = 115;
SELECT COUNT(*) AS audit_rows_from_this_run  FROM enrollment_audit
WHERE  audit_id > &v_max_audit;                                            
SELECT student_id, status FROM students WHERE student_id = 1049;
