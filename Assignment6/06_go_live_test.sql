-- ==========================================================
-- FILE   : 06_go_live_test.sql
-- Phase  : 5.1 (Go-Live test, plain SQL, one transaction, ROLLBACK at the end)
-- Author : Nurssah Ufitinema | ID: 29584
-- Run    : after 01 to 05, run the whole file in one go (Run Script)
-- ==========================================================
SET SERVEROUTPUT ON;
---- start clean: nothing waiting from an earlier run
ROLLBACK;
VARIABLE g_audit_start NUMBER
VARIABLE g_enr_before NUMBER
VARIABLE g_stu_before NUMBER
VARIABLE g_cap_before NUMBER
---- keep the starting numbers, they are compared again in G18
BEGIN
    SELECT NVL(MAX(enrollment_audit.audit_id), 0) INTO :g_audit_start FROM enrollment_audit;
    SELECT COUNT(*) INTO :g_enr_before FROM enrollments;
    SELECT COUNT(*) INTO :g_stu_before FROM students;
    SELECT courses.max_students INTO :g_cap_before FROM courses WHERE courses.course_id = 115;
    DBMS_OUTPUT.PUT_LINE('BEFORE: enrollments ' || :g_enr_before || ' |
    students ' || :g_stu_before || ' | course 115 seats ' || :g_cap_before);
END;
/
-- G1: UPDATE enrollments SET score = score WHERE score IS NOT NULL
DECLARE
    v_scored NUMBER;
    v_rows NUMBER;
    v_mismatch NUMBER;
BEGIN
DBMS_OUTPUT.PUT_LINE('--- G1: score = score for all graded enrollments ---');
---- how many enrollments have a score
SELECT COUNT(*) INTO v_scored FROM enrollments WHERE enrollments.score IS NOT NULL;
UPDATE enrollments SET score = score WHERE score IS NOT NULL;
v_rows := SQL%ROWCOUNT;
---- the Phase 0 grade mismatch query, as a count
SELECT COUNT(*) INTO v_mismatch FROM enrollments WHERE enrollments.score IS NOT NULL
AND (enrollments.grade IS NULL OR enrollments.grade <>
CASE WHEN enrollments.score >= 90 THEN 'A' WHEN enrollments.score >= 80 THEN 'B'
WHEN enrollments.score >= 70 THEN 'C' WHEN enrollments.score >= 60 THEN 'D' ELSE 'F' END);
DBMS_OUTPUT.PUT_LINE('Actual: ' || v_rows || ' rows updated, ' || v_mismatch 
|| ' grade mismatches. Expected: 71 rows, 0 mismatches');
IF v_rows = v_scored AND v_mismatch = 0 THEN DBMS_OUTPUT.PUT_LINE('PASS'); ELSE DBMS_OUTPUT.PUT_LINE('FAIL'); END IF;
END;
/
-- G2: insert a student with spaces, big letters and no status
DECLARE
    v_id NUMBER;
    v_first students.first_name%TYPE;
    v_last students.last_name%TYPE;
    v_email students.email%TYPE;
    v_status students.status%TYPE;
BEGIN
    DBMS_OUTPUT.PUT_LINE('--- G2: clean student ---');
    SELECT MAX(students.student_id) + 1 INTO v_id FROM students;
    INSERT INTO students (student_id, first_name, last_name, email) VALUES (v_id, ' jane ', ' DOE', 'Jane.Doe@Email.com');
    SELECT students.first_name, students.last_name, students.email, students.status
    INTO v_first, v_last, v_email, v_status FROM students WHERE students.student_id = v_id;
    DBMS_OUTPUT.PUT_LINE('Actual: ' || v_first || ' / ' || v_last || ' / ' ||
    v_email || ' / ' || v_status || '. Expected: Jane / Doe / jane.doe@email.com / Active');
    IF v_first = 'Jane' AND v_last = 'Doe' AND v_email = 'jane.doe@email.com' AND
    v_status = 'Active' THEN DBMS_OUTPUT.PUT_LINE('PASS');
    ELSE DBMS_OUTPUT.PUT_LINE('FAIL'); END IF;
END;
/
-- G3: bad e-mail, expect -20101
DECLARE
    v_id NUMBER;
BEGIN
    DBMS_OUTPUT.PUT_LINE('--- G3: bad e-mail ---');
    SELECT MAX(students.student_id) + 1 INTO v_id FROM students;
    INSERT INTO students (student_id, first_name, last_name, email) VALUES (v_id, 'Jane', 'Doe', 'jane.doe-at-email');
    DBMS_OUTPUT.PUT_LINE('FAIL: no error');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN DBMS_OUTPUT.PUT_LINE('PASS: ' || SQLERRM);
        ELSE DBMS_OUTPUT.PUT_LINE('FAIL: ' || SQLERRM); END IF;
END;
/
-- G4: bad status, expect -20101
BEGIN
    DBMS_OUTPUT.PUT_LINE('--- G4: bad status ---');
    UPDATE students SET status = 'Expelled' WHERE student_id = 1001;
    DBMS_OUTPUT.PUT_LINE('FAIL: no error');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN DBMS_OUTPUT.PUT_LINE('PASS: ' || SQLERRM);
        ELSE DBMS_OUTPUT.PUT_LINE('FAIL: ' || SQLERRM); END IF;
END;
/
-- G5: enrollment without date and status
DECLARE
    v_id NUMBER;
    v_date enrollments.enrollment_date%TYPE;
    v_status enrollments.status%TYPE;
BEGIN
    DBMS_OUTPUT.PUT_LINE('--- G5: default date and status ---');
    v_id := enrollment_seq.NEXTVAL;
    INSERT INTO enrollments (enrollment_id, student_id, course_id) VALUES (v_id, 1010, 103);
    SELECT enrollments.enrollment_date, enrollments.status INTO v_date, v_status FROM enrollments
    WHERE enrollments.enrollment_id = v_id;
    DBMS_OUTPUT.PUT_LINE('Actual: date ' || TO_CHAR(v_date, 'DD-MON-YYYY') || ' | status '
    || v_status || '. Expected: today and Active');
    IF TRUNC(v_date) = TRUNC(SYSDATE) AND v_status = 'Active' THEN DBMS_OUTPUT.PUT_LINE('PASS');
    ELSE DBMS_OUTPUT.PUT_LINE('FAIL');
    END IF;
END;
/
-- G6: GPA too low, expect -20109
DECLARE
    v_id NUMBER;
BEGIN
    DBMS_OUTPUT.PUT_LINE('--- G6: GPA too low ---');
    v_id := enrollment_seq.NEXTVAL;
    INSERT INTO enrollments (enrollment_id, student_id, course_id) VALUES (v_id, 1016, 110);
    DBMS_OUTPUT.PUT_LINE('FAIL: no error');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = trg_support_pkg.c_err_gpa_too_low THEN DBMS_OUTPUT.PUT_LINE('PASS: ' || SQLERRM);
        ELSE DBMS_OUTPUT.PUT_LINE('FAIL: ' || SQLERRM); END IF;
END;
/
-- G7: suspend student 1049, the Active enrollment becomes Dropped
DECLARE
    v_before NUMBER;
    v_after NUMBER;
BEGIN
    DBMS_OUTPUT.PUT_LINE('--- G7: cascade ---');
    SELECT COUNT(*) INTO v_before FROM enrollments WHERE enrollments.student_id = 1049 AND enrollments.status = 'Active';
    UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
    SELECT COUNT(*) INTO v_after FROM enrollments WHERE enrollments.student_id = 1049 AND enrollments.status = 'Active';
    DBMS_OUTPUT.PUT_LINE('Actual: Active enrollments before ' || v_before || ', after ' || v_after ||
    '. Expected: 1 enrollment set to Dropped');
    IF v_before = 1 AND v_after = 0 THEN DBMS_OUTPUT.PUT_LINE('PASS'); ELSE DBMS_OUTPUT.PUT_LINE('FAIL'); END IF;
END;
/
-- G8: student not Active, expect -20102
DECLARE
    v_id NUMBER;
BEGIN
    DBMS_OUTPUT.PUT_LINE('--- G8: student not active ---');
    v_id := enrollment_seq.NEXTVAL;
    INSERT INTO enrollments (enrollment_id, student_id, course_id) VALUES (v_id, 1049, 105);
    DBMS_OUTPUT.PUT_LINE('FAIL: no error');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = trg_support_pkg.c_err_student_not_active THEN DBMS_OUTPUT.PUT_LINE('PASS: ' || SQLERRM);
        ELSE DBMS_OUTPUT.PUT_LINE('FAIL: ' || SQLERRM); END IF;
END;
/
-- G9: max_students = 3 is allowed
BEGIN
    DBMS_OUTPUT.PUT_LINE('--- G9: capacity 3 allowed ---');
    UPDATE courses SET max_students = 3 WHERE course_id = 115;
    DBMS_OUTPUT.PUT_LINE('Actual: ' || SQL%ROWCOUNT || ' row updated. Expected: allowed');
    IF SQL%ROWCOUNT = 1 THEN DBMS_OUTPUT.PUT_LINE('PASS'); ELSE DBMS_OUTPUT.PUT_LINE('FAIL'); END IF;
EXCEPTION
    WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('FAIL: ' || SQLERRM);
END;
/
-- G10: course 115 is full, expect -20103 and the insert undone
DECLARE
    v_id NUMBER;
    v_count NUMBER;
BEGIN
    DBMS_OUTPUT.PUT_LINE('--- G10: course full ---');
    v_id := enrollment_seq.NEXTVAL;
    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id) VALUES (v_id, 1020, 115);
        DBMS_OUTPUT.PUT_LINE('FAIL: no error');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_course_full THEN DBMS_OUTPUT.PUT_LINE('PASS: ' || SQLERRM);
            ELSE DBMS_OUTPUT.PUT_LINE('FAIL: ' || SQLERRM); END IF;
    END;
    ---- the insert must be undone, so the row must not exist
    SELECT COUNT(*) INTO v_count FROM enrollments WHERE enrollments.enrollment_id = v_id;
    DBMS_OUTPUT.PUT_LINE('Rows with the new id (expected 0): ' || v_count);
END;
/
-- G11: max_students = 2 is too low, expect -20107
BEGIN
    DBMS_OUTPUT.PUT_LINE('--- G11: capacity too low ---');
    UPDATE courses SET max_students = 2 WHERE course_id = 115;
    DBMS_OUTPUT.PUT_LINE('FAIL: no error');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = trg_support_pkg.c_err_capacity_too_low THEN DBMS_OUTPUT.PUT_LINE('PASS: ' || SQLERRM);
        ELSE DBMS_OUTPUT.PUT_LINE('FAIL: ' || SQLERRM); END IF;
END;
/
-- G12: score 87.3 on the G5 enrollment becomes 87.5 and grade B
DECLARE
    v_id NUMBER;
    v_score enrollments.score%TYPE;
    v_grade enrollments.grade%TYPE;
BEGIN
    DBMS_OUTPUT.PUT_LINE('--- G12: rounding ---');
    ---- find the G5 enrollment with SQL
    SELECT MAX(enrollments.enrollment_id) INTO v_id FROM enrollments
    WHERE enrollments.student_id = 1010 AND enrollments.course_id = 103;
    UPDATE enrollments SET score = 87.3 WHERE enrollment_id = v_id;
    SELECT enrollments.score, enrollments.grade INTO v_score, v_grade FROM enrollments WHERE enrollments.enrollment_id = v_id;
    DBMS_OUTPUT.PUT_LINE('Actual: score ' || v_score || ' | grade ' || v_grade || '. Expected: 87.5 | B');
    IF v_score = 87.5 AND v_grade = 'B' THEN DBMS_OUTPUT.PUT_LINE('PASS'); ELSE DBMS_OUTPUT.PUT_LINE('FAIL'); END IF;
END;
/
-- G13: score 105, expect -20104
BEGIN
    DBMS_OUTPUT.PUT_LINE('--- G13: invalid score ---');
    UPDATE enrollments SET score = 105 WHERE enrollment_id = 5;
    DBMS_OUTPUT.PUT_LINE('FAIL: no error');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = trg_support_pkg.c_err_invalid_score THEN DBMS_OUTPUT.PUT_LINE('PASS: ' || SQLERRM);
        ELSE DBMS_OUTPUT.PUT_LINE('FAIL: ' || SQLERRM); END IF;
END;
/
-- G14: change the grade alone, expect -20105
BEGIN
    DBMS_OUTPUT.PUT_LINE('--- G14: grade change ---');
    UPDATE enrollments SET grade = 'A' WHERE enrollment_id = 5;
    DBMS_OUTPUT.PUT_LINE('FAIL: no error');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = trg_support_pkg.c_err_grade_change THEN DBMS_OUTPUT.PUT_LINE('PASS: ' || SQLERRM);
        ELSE DBMS_OUTPUT.PUT_LINE('FAIL: ' || SQLERRM); END IF;
END;
/
-- G15: delete a course that has enrollments, expect -20106
BEGIN
    DBMS_OUTPUT.PUT_LINE('--- G15: course in use ---');
    DELETE FROM courses WHERE course_id = 101;
    DBMS_OUTPUT.PUT_LINE('FAIL: no error');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = trg_support_pkg.c_err_course_in_use THEN DBMS_OUTPUT.PUT_LINE('PASS: ' || SQLERRM);
        ELSE DBMS_OUTPUT.PUT_LINE('FAIL: ' || SQLERRM); END IF;
END;
/
-- G16: maintenance mode ON, a delete is rejected, expect -20108
BEGIN
    DBMS_OUTPUT.PUT_LINE('--- G16: maintenance mode ---');
    trg_support_pkg.set_maintenance_mode(TRUE);
    BEGIN
        DELETE FROM enrollments WHERE enrollment_id = 75;
        DBMS_OUTPUT.PUT_LINE('FAIL: no error');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_maintenance_mode THEN DBMS_OUTPUT.PUT_LINE('PASS: ' || SQLERRM);
            ELSE DBMS_OUTPUT.PUT_LINE('FAIL: ' || SQLERRM); END IF;
    END;
    ---- always switch maintenance mode OFF again
    trg_support_pkg.set_maintenance_mode(FALSE);
END;
/
-- G17: audit rows of this run, by action
DECLARE
    v_inserts NUMBER;
    v_updates NUMBER;
    v_deletes NUMBER;
BEGIN
    DBMS_OUTPUT.PUT_LINE('--- G17: audit rows of this run ---');
    SELECT COUNT(CASE WHEN enrollment_audit.action = 'I' THEN 1 END),
        COUNT(CASE WHEN enrollment_audit.action = 'U' THEN 1 END),
        COUNT(CASE WHEN enrollment_audit.action = 'D' THEN 1 END)
    INTO v_inserts, v_updates, v_deletes
    FROM enrollment_audit WHERE enrollment_audit.audit_id > :g_audit_start;
    DBMS_OUTPUT.PUT_LINE('Actual: I = ' || v_inserts || ', U = ' || v_updates || ', D = ' || v_deletes || '. Expected: I = 1, U = 73, D = 0');
    IF v_inserts = 1 AND v_updates = 73 AND v_deletes = 0 THEN DBMS_OUTPUT.PUT_LINE('PASS'); ELSE DBMS_OUTPUT.PUT_LINE('FAIL'); END IF;
END;
/
---- the audit report, before the end of the transaction
BEGIN
    DBMS_OUTPUT.PUT_LINE('--- audit_report before the ROLLBACK ---');
    report_pkg.audit_report;
END;
/
-- G18: ROLLBACK and prove with SQL that the data is back to the original state
ROLLBACK;
DECLARE
    v_enr NUMBER;
    v_stu NUMBER;
    v_cap NUMBER;
    v_audit NUMBER;
    v_status students.status%TYPE;
BEGIN
    DBMS_OUTPUT.PUT_LINE('--- G18: after ROLLBACK ---');
    SELECT COUNT(*) INTO v_enr FROM enrollments;
    SELECT COUNT(*) INTO v_stu FROM students;
    SELECT courses.max_students INTO v_cap FROM courses WHERE courses.course_id = 115;
    SELECT COUNT(*) INTO v_audit FROM enrollment_audit WHERE enrollment_audit.audit_id > :g_audit_start;
    SELECT students.status INTO v_status FROM students WHERE students.student_id = 1049;
    DBMS_OUTPUT.PUT_LINE('Actual: enrollments ' || v_enr || ' | students ' || v_stu || ' | 
    course 115 seats ' || v_cap || ' | audit rows ' || v_audit || ' | student 1049 ' || v_status);
    DBMS_OUTPUT.PUT_LINE('Expected: 75 | 50 | 35 | 0 | Active (same as the BEFORE line)');
    IF v_enr = :g_enr_before AND v_stu = :g_stu_before AND v_cap = :g_cap_before AND v_audit = 0 THEN
    DBMS_OUTPUT.PUT_LINE('PASS'); ELSE DBMS_OUTPUT.PUT_LINE('FAIL'); END IF;
END;
/

