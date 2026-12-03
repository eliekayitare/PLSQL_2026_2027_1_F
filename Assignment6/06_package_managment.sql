SET SERVEROUTPUT ON SIZE UNLIMITED;

-- ===========================================
-- PHASE 5.1 | Go-Live test: plain SQL statements G1 to G18 in ONE transaction, ending with ROLLBACK
-- Author  : Mugisha Uwase Talia | ID: 29211
-- ===========================================
DECLARE
v_start TIMESTAMP := SYSTIMESTAMP;
v_stu_before  NUMBER;
v_enr_before  NUMBER;
v_cap115_before courses.max_students%TYPE;
v_template  students%ROWTYPE;
v_stu  students%ROWTYPE;
v_new_id students.student_id%TYPE;
v_g5 enrollments.enrollment_id%TYPE;
v_first students.first_name%TYPE;
v_last students.last_name%TYPE;
v_email students.email%TYPE;
v_sstatus students.status%TYPE;
v_estatus enrollments.status%TYPE;
v_date enrollments.enrollment_date%TYPE;
v_score enrollments.score%TYPE;
v_grade enrollments.grade%TYPE;
v_rows NUMBER;
v_n NUMBER;
v_before NUMBER;
v_after  NUMBER;
v_i NUMBER;  v_u NUMBER;  v_d NUMBER;
v_code NUMBER;
v_msg VARCHAR2(500);
BEGIN
SELECT COUNT(*) INTO v_stu_before FROM students;
SELECT COUNT(*) INTO v_enr_before FROM enrollments;
SELECT max_students INTO v_cap115_before FROM courses WHERE course_id = 115;

SELECT * INTO v_template FROM students WHERE student_id = 1001;
SELECT MAX(student_id) + 1 INTO v_new_id FROM students;
trg_support_pkg.set_maintenance_mode(FALSE);
DBMS_OUTPUT.PUT_LINE('Before: ' || v_enr_before || ' enrollments, ' || v_stu_before
|| ' students, course 115 has ' || v_cap115_before || ' seats');

 -- G1: re-save every score; the triggers must repair the grades
BEGIN
UPDATE enrollments SET score = score WHERE score IS NOT NULL;
v_rows := SQL%ROWCOUNT;
SELECT COUNT(*) INTO v_n
FROM   enrollments e
WHERE  e.score IS NOT NULL
AND  NVL(e.grade, '?') <> CASE WHEN e.score >= 90 THEN 'A' WHEN e.score >= 80 THEN 'B'
WHEN e.score >= 70 THEN 'C' WHEN e.score >= 60 THEN 'D' ELSE 'F' END;
DBMS_OUTPUT.PUT_LINE('G1 : ' || v_rows || ' rows updated (expected 71); grade mismatches now: ' || v_n
 || CASE WHEN v_n = 0 THEN ' -> PASS' ELSE ' -> FAIL' END);
EXCEPTION
WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('G1 : FAIL - ' || SQLERRM);
END;

-- G2: new student with messy values and no status
BEGIN
v_stu := v_template;
v_stu.student_id := v_new_id;
v_stu.first_name := ' jane ';
v_stu.last_name  := ' DOE';
v_stu.email:= 'Jane.Doe@Email.com';
v_stu.status     := NULL;
INSERT INTO students VALUES v_stu;
SELECT first_name, last_name, email, status INTO v_first, v_last, v_email, v_sstatus
FROM   students WHERE student_id = v_new_id;
DBMS_OUTPUT.PUT_LINE('G2 : stored as ' || v_first || ' / ' || v_last || ' / ' || v_email || ' / ' || v_sstatus
|| CASE WHEN v_first = 'Jane' AND v_last = 'Doe' AND v_email = 'jane.doe@email.com'
AND v_sstatus = 'Active' THEN ' -> PASS' ELSE ' -> FAIL' END);
EXCEPTION
 WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('G2 : FAIL - ' || SQLERRM);
END;

-- G3: invalid e-mail
BEGIN
v_stu := v_template;
v_stu.student_id := v_new_id + 1;
v_stu.email:= 'jane.doe-at-email';
INSERT INTO students VALUES v_stu;
DBMS_OUTPUT.PUT_LINE('G3 : FAIL - no error raised');
EXCEPTION
WHEN OTHERS THEN
IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
DBMS_OUTPUT.PUT_LINE('G3 : PASS - ' || SQLERRM);
ELSE
DBMS_OUTPUT.PUT_LINE('G3 : FAIL - ' || SQLERRM);
END IF;
END;

-- G4: invalid status
BEGIN
UPDATE students SET status = 'Expelled' WHERE student_id = 1001;
DBMS_OUTPUT.PUT_LINE('G4 : FAIL - no error raised');
EXCEPTION
WHEN OTHERS THEN
IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
DBMS_OUTPUT.PUT_LINE('G4 : PASS - ' || SQLERRM);
ELSE
DBMS_OUTPUT.PUT_LINE('G4 : FAIL - ' || SQLERRM);
END IF;
END;

-- G5: enrollment without date and status (the new ID is kept with RETURNING, not typed)
BEGIN
INSERT INTO enrollments (enrollment_id, student_id, course_id)
VALUES (enrollment_seq.NEXTVAL, 1010, 103)
RETURNING enrollment_id INTO v_g5;
SELECT status, enrollment_date INTO v_estatus, v_date FROM enrollments WHERE enrollment_id = v_g5;
DBMS_OUTPUT.PUT_LINE('G5 : enrollment ' || v_g5 || ' inserted, status ' || v_estatus || ', date '
|| TO_CHAR(v_date, 'DD-MON-YYYY')
|| CASE WHEN v_estatus = 'Active' AND TRUNC(v_date) = TRUNC(SYSDATE)
THEN ' -> PASS' ELSE ' -> FAIL' END);
EXCEPTION
WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('G5 : FAIL - ' || SQLERRM);
END;
-- G6: GPA too low for a 500-level course
BEGIN
INSERT INTO enrollments (enrollment_id, student_id, course_id) VALUES (enrollment_seq.NEXTVAL, 1016, 110);
DBMS_OUTPUT.PUT_LINE('G6 : FAIL - no error raised');
EXCEPTION
WHEN OTHERS THEN
IF SQLCODE = trg_support_pkg.c_err_gpa_too_low THEN
DBMS_OUTPUT.PUT_LINE('G6 : PASS - ' || SQLERRM);
ELSE
DBMS_OUTPUT.PUT_LINE('G6 : FAIL - ' || SQLERRM);
END IF;
END;
-- G7: a student stops being Active, so the Active enrollments become Dropped
BEGIN
SELECT COUNT(*) INTO v_before FROM enrollments WHERE student_id = 1049 AND status = 'Active';
UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
SELECT COUNT(*) INTO v_after FROM enrollments WHERE student_id = 1049 AND status = 'Active';
DBMS_OUTPUT.PUT_LINE('G7 : Active enrollments of 1049: before ' || v_before || ', after ' || v_after
|| CASE WHEN v_after = 0 AND v_before >= 1 THEN ' -> PASS' ELSE ' -> FAIL' END);
EXCEPTION
WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('G7 : FAIL - ' || SQLERRM);
 END;

-- G8: a suspended student cannot enroll
BEGIN
INSERT INTO enrollments (enrollment_id, student_id, course_id) VALUES (enrollment_seq.NEXTVAL, 1049, 105);
DBMS_OUTPUT.PUT_LINE('G8 : FAIL - no error raised');
EXCEPTION
 WHEN OTHERS THEN
IF SQLCODE = trg_support_pkg.c_err_student_not_active THEN
DBMS_OUTPUT.PUT_LINE('G8 : PASS - ' || SQLERRM);
ELSE
 DBMS_OUTPUT.PUT_LINE('G8 : FAIL - ' || SQLERRM);
END IF;
END;

-- G9: set the capacity of course 115 to its current number of Active enrollments
BEGIN
UPDATE courses SET max_students = 3 WHERE course_id = 115;
SELECT COUNT(*) INTO v_n FROM enrollments WHERE course_id = 115 AND status = 'Active';
DBMS_OUTPUT.PUT_LINE('G9 : allowed, course 115 has ' || v_n || ' Active enrollments -> PASS');
EXCEPTION
WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('G9 : FAIL - ' || SQLERRM);
END;

-- G10: course 115 is full, the insert must be undone
BEGIN
INSERT INTO enrollments (enrollment_id, student_id, course_id) VALUES (enrollment_seq.NEXTVAL, 1020, 115);
DBMS_OUTPUT.PUT_LINE('G10: FAIL - no error raised');
EXCEPTION
WHEN OTHERS THEN
v_code:= SQLCODE;
v_msg := SQLERRM;
SELECT COUNT(*) INTO v_n FROM enrollments WHERE student_id = 1020 AND course_id = 115;
IF v_code = trg_support_pkg.c_err_course_full AND v_n = 0 THEN
DBMS_OUTPUT.PUT_LINE('G10: PASS (insert undone) - ' || v_msg);
ELSE
DBMS_OUTPUT.PUT_LINE('G10: FAIL - ' || v_msg);
END IF;
END;

-- G11: capacity lower than the Active enrollments
BEGIN
UPDATE courses SET max_students = 2 WHERE course_id = 115;
DBMS_OUTPUT.PUT_LINE('G11: FAIL - no error raised');
EXCEPTION
WHEN OTHERS THEN
IF SQLCODE = trg_support_pkg.c_err_capacity_too_low THEN
DBMS_OUTPUT.PUT_LINE('G11: PASS - ' || SQLERRM);
ELSE
DBMS_OUTPUT.PUT_LINE('G11: FAIL - ' || SQLERRM);
END IF;
END;

-- G12: score is rounded and the grade is derived
    BEGIN
UPDATE enrollments SET score = 87.3 WHERE enrollment_id = v_g5;
SELECT score, grade INTO v_score, v_grade FROM enrollments WHERE enrollment_id = v_g5;
DBMS_OUTPUT.PUT_LINE('G12: stored as ' || v_score || ', grade ' || v_grade
|| CASE WHEN v_score = 87.5 AND v_grade = 'B' THEN ' -> PASS' ELSE ' -> FAIL' END);
EXCEPTION
WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('G12: FAIL - ' || SQLERRM);
END;

-- G13: invalid score
BEGIN
UPDATE enrollments SET score = 105 WHERE enrollment_id = 5;
DBMS_OUTPUT.PUT_LINE('G13: FAIL - no error raised');
EXCEPTION
WHEN OTHERS THEN
IF SQLCODE = trg_support_pkg.c_err_invalid_score THEN
DBMS_OUTPUT.PUT_LINE('G13: PASS - ' || SQLERRM);
ELSE
DBMS_OUTPUT.PUT_LINE('G13: FAIL - ' || SQLERRM);
END IF;
END;

-- G14: grade changed on its own
BEGIN
UPDATE enrollments SET grade = 'A' WHERE enrollment_id = 5;
DBMS_OUTPUT.PUT_LINE('G14: FAIL - no error raised');
EXCEPTION
WHEN OTHERS THEN
IF SQLCODE = trg_support_pkg.c_err_grade_change THEN
DBMS_OUTPUT.PUT_LINE('G14: PASS - ' || SQLERRM);
ELSE
DBMS_OUTPUT.PUT_LINE('G14: FAIL - ' || SQLERRM);
END IF;
END;
-- G15: delete a course that has enrollments
BEGIN
DELETE FROM courses WHERE course_id = 101;
DBMS_OUTPUT.PUT_LINE('G15: FAIL - no error raised');
EXCEPTION
WHEN OTHERS THEN
iF SQLCODE = trg_support_pkg.c_err_course_in_use THEN
DBMS_OUTPUT.PUT_LINE('G15: PASS - ' || SQLERRM);
ELSE
DBMS_OUTPUT.PUT_LINE('G15: FAIL - ' || SQLERRM);
END IF;
END;

-- G16: maintenance mode on, then DELETE, then maintenance mode off
BEGIN
trg_support_pkg.set_maintenance_mode(TRUE);
DELETE FROM enrollments WHERE enrollment_id = 75;
trg_support_pkg.set_maintenance_mode(FALSE);
DBMS_OUTPUT.PUT_LINE('G16: FAIL - no error raised');
EXCEPTION
WHEN OTHERS THEN
v_code := SQLCODE;
v_msg := SQLERRM;
trg_support_pkg.set_maintenance_mode(FALSE);
IF v_code = trg_support_pkg.c_err_maintenance_mode THEN
DBMS_OUTPUT.PUT_LINE('G16: PASS - ' || v_msg);
ELSE
DBMS_OUTPUT.PUT_LINE('G16: FAIL - ' || v_msg);
END IF;
END;
-- G17: audit rows of this run, by action
SELECT NVL(SUM(CASE WHEN action = 'I' THEN 1 END), 0),
NVL(SUM(CASE WHEN action = 'U' THEN 1 END), 0),
NVL(SUM(CASE WHEN action = 'D' THEN 1 END), 0)
INTO  v_i, v_u, v_d
FROM enrollment_audit
WHERE changed_at >= v_start;
DBMS_OUTPUT.PUT_LINE('G17: I=' || v_i || ', U=' || v_u || ', D=' || v_d
|| CASE WHEN v_i = 1 AND v_u = 73 AND v_d = 0 THEN ' -> PASS (expected I=1, U=73, D=0)'
ELSE ' -> DIFFERENT from expected I=1, U=73, D=0' END);

-- the audit report, before the end of the transaction
report_pkg.audit_report(v_start);

-- undo everything; the caller decides (R9)
ROLLBACK;

-- G18: the data is back to its original state
SELECT COUNT(*) INTO v_enr_before FROM enrollments;   
SELECT COUNT(*) INTO v_stu_before FROM students;
SELECT max_students INTO v_n FROM courses WHERE course_id = 115;
SELECT COUNT(*) INTO v_after FROM enrollment_audit WHERE changed_at >= v_start;
DBMS_OUTPUT.PUT_LINE('G18: enrollments ' || v_enr_before || ' (expected 75), students ' || v_stu_before
|| ' (expected 50), course 115 seats ' || v_n || ' (was ' || v_cap115_before
|| '), audit rows from this run ' || v_after || ' (expected 0)'
|| CASE WHEN v_enr_before = 75 AND v_stu_before = 50 AND v_n = v_cap115_before
                                      AND v_after = 0 THEN ' -> PASS' ELSE ' -> FAIL' END);
trg_support_pkg.set_maintenance_mode(FALSE);
END;
/