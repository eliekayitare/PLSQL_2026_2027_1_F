-- ============================================================================
-- SCRIPT: 06_go_live_test.sql
-- PHASE : Phase 5.1 - Go-Live Test
-- Author: Nyakare Shania | ID: 29700
-- ============================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED;

-- ============================================================================
-- Plain SQL statements only (INSERT, UPDATE, DELETE), no registrar_pkg procedure:
-- the point is to prove that the rules hold even when someone bypasses the module.
-- All tests run in ONE transaction. Each test is in its own inner block.
-- A test that expects an error has a WHEN OTHERS handler that compares SQLCODE
-- with the constant of trg_support_pkg and prints PASS, any other result prints FAIL.
-- The script ends with ROLLBACK and proves that the data is back to its original state.
-- ============================================================================

DECLARE
    v_start    TIMESTAMP := SYSTIMESTAMP;
    v_enr_before   NUMBER;
    v_stu_before   NUMBER;
    v_seats_before NUMBER;
    v_audit_before NUMBER;
    v_enr_after    NUMBER;
    v_stu_after    NUMBER;
    v_seats_after  NUMBER;
    v_audit_new    NUMBER;
    v_next     NUMBER;
    v_new_sid  NUMBER;
    v_g5_id    NUMBER;
    v_other_id NUMBER;
    v_last_id  NUMBER;
    v_graded   NUMBER;
    v_mismatch NUMBER;
    v_before   NUMBER;
    v_after    NUMBER;
    v_text     VARCHAR2(200);
    v_score    enrollments.score%TYPE;
    v_grade    enrollments.grade%TYPE;
    v_status   enrollments.status%TYPE;
    v_code     NUMBER;
    v_msg      VARCHAR2(500);
    v_g1_rows  NUMBER := 0;
    v_g7_rows  NUMBER := 0;
    v_i        NUMBER;
    v_u        NUMBER;
    v_d        NUMBER;
BEGIN
    -- Values before the test (used for the G18 proof)
    SELECT COUNT(*) INTO v_enr_before FROM enrollments;
    SELECT COUNT(*) INTO v_stu_before FROM students;
    SELECT max_students INTO v_seats_before FROM courses WHERE course_id = 115;
    SELECT NVL(MAX(audit_id), 0) INTO v_audit_before FROM enrollment_audit;

    -- ------------------------------------------------------------------------
    -- G1: UPDATE enrollments SET score = score WHERE score IS NOT NULL
    -- Expected: 71 rows updated; the grade mismatch query of Phase 0 returns 0 rows
    -- ------------------------------------------------------------------------
    BEGIN
        SELECT COUNT(*) INTO v_graded FROM enrollments WHERE score IS NOT NULL;

        UPDATE enrollments SET score = score WHERE score IS NOT NULL;
        v_g1_rows := SQL%ROWCOUNT;

        SELECT COUNT(*)
          INTO v_mismatch
          FROM enrollments e
         WHERE e.score IS NOT NULL
           AND (e.grade IS NULL
                OR e.grade <> CASE
                                  WHEN e.score >= 90 THEN 'A'
                                  WHEN e.score >= 80 THEN 'B'
                                  WHEN e.score >= 70 THEN 'C'
                                  WHEN e.score >= 60 THEN 'D'
                                  ELSE 'F'
                              END);

        IF v_g1_rows = v_graded AND v_mismatch = 0 THEN
            DBMS_OUTPUT.PUT_LINE('G1 : PASS - ' || v_g1_rows || ' rows updated, grade mismatches: ' || v_mismatch);
        ELSE
            DBMS_OUTPUT.PUT_LINE('G1 : FAIL - ' || v_g1_rows || ' rows updated, grade mismatches: ' || v_mismatch);
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('G1 : FAIL - ' || SQLERRM);
    END;

    -- ------------------------------------------------------------------------
    -- G2: INSERT a student ' jane ' / ' DOE' / 'Jane.Doe@Email.com', no status
    -- Expected: stored as Jane / Doe / jane.doe@email.com / Active
    -- ------------------------------------------------------------------------
    BEGIN
        SELECT NVL(MAX(student_id), 0) + 1 INTO v_new_sid FROM students;

        INSERT INTO students (student_id, first_name, last_name, email)
        VALUES (v_new_sid, ' jane ', ' DOE', 'Jane.Doe@Email.com');

        SELECT first_name || '/' || last_name || '/' || email || '/' || status
          INTO v_text
          FROM students
         WHERE student_id = v_new_sid;

        IF v_text = 'Jane/Doe/jane.doe@email.com/Active' THEN
            DBMS_OUTPUT.PUT_LINE('G2 : PASS - stored as ' || v_text);
        ELSE
            DBMS_OUTPUT.PUT_LINE('G2 : FAIL - stored as ' || v_text);
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('G2 : FAIL - ' || SQLERRM);
    END;

    -- ------------------------------------------------------------------------
    -- G3: INSERT a student with e-mail 'jane.doe-at-email'   Expected: -20101
    -- ------------------------------------------------------------------------
    BEGIN
        INSERT INTO students (student_id, first_name, last_name, email)
        VALUES (v_new_sid + 1, 'Test', 'User', 'jane.doe-at-email');
        DBMS_OUTPUT.PUT_LINE('G3 : FAIL - no error was raised');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
                DBMS_OUTPUT.PUT_LINE('G3 : PASS - ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('G3 : FAIL - ' || SQLERRM);
            END IF;
    END;

    -- ------------------------------------------------------------------------
    -- G4: UPDATE student 1001 SET status = 'Expelled'   Expected: -20101
    -- ------------------------------------------------------------------------
    BEGIN
        UPDATE students SET status = 'Expelled' WHERE student_id = 1001;
        DBMS_OUTPUT.PUT_LINE('G4 : FAIL - no error was raised');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
                DBMS_OUTPUT.PUT_LINE('G4 : PASS - ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('G4 : FAIL - ' || SQLERRM);
            END IF;
    END;

    -- ------------------------------------------------------------------------
    -- G5: INSERT enrollment (student 1010, course 103), no date, no status
    -- Expected: inserted with today's date and status Active
    -- ------------------------------------------------------------------------
    BEGIN
        SELECT NVL(MAX(enrollment_id), 0) + 1 INTO v_next FROM enrollments;

        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (v_next, 1010, 103);

        SELECT enrollment_id, status
          INTO v_g5_id, v_status
          FROM enrollments
         WHERE student_id = 1010
           AND course_id  = 103;

        SELECT COUNT(*)
          INTO v_after
          FROM enrollments
         WHERE enrollment_id = v_g5_id
           AND TRUNC(enrollment_date) = TRUNC(SYSDATE);

        IF v_status = 'Active' AND v_after = 1 THEN
            DBMS_OUTPUT.PUT_LINE('G5 : PASS - enrollment ' || v_g5_id || ' inserted with status ' || v_status || ' and today''s date');
        ELSE
            DBMS_OUTPUT.PUT_LINE('G5 : FAIL - status ' || v_status || ', date today: ' || v_after);
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('G5 : FAIL - ' || SQLERRM);
    END;

    -- ------------------------------------------------------------------------
    -- G6: INSERT enrollment (student 1016, course 110)   Expected: -20109
    -- ------------------------------------------------------------------------
    BEGIN
        SELECT NVL(MAX(enrollment_id), 0) + 1 INTO v_next FROM enrollments;

        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (v_next, 1016, 110);
        DBMS_OUTPUT.PUT_LINE('G6 : FAIL - no error was raised');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_gpa_too_low THEN
                DBMS_OUTPUT.PUT_LINE('G6 : PASS - ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('G6 : FAIL - ' || SQLERRM);
            END IF;
    END;

    -- ------------------------------------------------------------------------
    -- G7: UPDATE student 1049 SET status = 'Suspended'
    -- Expected: 1 enrollment set to Dropped (cascade)
    -- ------------------------------------------------------------------------
    BEGIN
        SELECT COUNT(*) INTO v_before FROM enrollments WHERE student_id = 1049 AND status = 'Active';

        UPDATE students SET status = 'Suspended' WHERE student_id = 1049;

        SELECT COUNT(*) INTO v_after FROM enrollments WHERE student_id = 1049 AND status = 'Active';
        v_g7_rows := v_before - v_after;

        IF v_after = 0 AND v_g7_rows > 0 THEN
            DBMS_OUTPUT.PUT_LINE('G7 : PASS - ' || v_g7_rows || ' enrollment(s) set to Dropped');
        ELSE
            DBMS_OUTPUT.PUT_LINE('G7 : FAIL - Active before: ' || v_before || ', after: ' || v_after);
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('G7 : FAIL - ' || SQLERRM);
    END;

    -- ------------------------------------------------------------------------
    -- G8: INSERT enrollment (student 1049, course 105)   Expected: -20102
    -- ------------------------------------------------------------------------
    BEGIN
        SELECT NVL(MAX(enrollment_id), 0) + 1 INTO v_next FROM enrollments;

        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (v_next, 1049, 105);
        DBMS_OUTPUT.PUT_LINE('G8 : FAIL - no error was raised');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_student_not_active THEN
                DBMS_OUTPUT.PUT_LINE('G8 : PASS - ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('G8 : FAIL - ' || SQLERRM);
            END IF;
    END;

    -- ------------------------------------------------------------------------
    -- G9: UPDATE course 115 SET max_students = 3   Expected: allowed (3 Active enrollments)
    -- ------------------------------------------------------------------------
    BEGIN
        UPDATE courses SET max_students = 3 WHERE course_id = 115;
        DBMS_OUTPUT.PUT_LINE('G9 : PASS - allowed, ' || SQL%ROWCOUNT || ' row updated');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('G9 : FAIL - ' || SQLERRM);
    END;

    -- ------------------------------------------------------------------------
    -- G10: INSERT enrollment (student 1020, course 115)
    -- Expected: -20103 (course full) and the insert is undone
    -- ------------------------------------------------------------------------
    BEGIN
        SELECT NVL(MAX(enrollment_id), 0) + 1 INTO v_next FROM enrollments;

        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (v_next, 1020, 115);
        DBMS_OUTPUT.PUT_LINE('G10: FAIL - no error was raised');
    EXCEPTION
        WHEN OTHERS THEN
            v_code := SQLCODE;
            v_msg  := SQLERRM;
            SELECT COUNT(*) INTO v_after FROM enrollments WHERE enrollment_id = v_next;
            IF v_code = trg_support_pkg.c_err_course_full AND v_after = 0 THEN
                DBMS_OUTPUT.PUT_LINE('G10: PASS - ' || v_msg || ' (insert undone)');
            ELSE
                DBMS_OUTPUT.PUT_LINE('G10: FAIL - ' || v_msg || ' (rows left: ' || v_after || ')');
            END IF;
    END;

    -- ------------------------------------------------------------------------
    -- G11: UPDATE course 115 SET max_students = 2   Expected: -20107
    -- ------------------------------------------------------------------------
    BEGIN
        UPDATE courses SET max_students = 2 WHERE course_id = 115;
        DBMS_OUTPUT.PUT_LINE('G11: FAIL - no error was raised');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_capacity_too_low THEN
                DBMS_OUTPUT.PUT_LINE('G11: PASS - ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('G11: FAIL - ' || SQLERRM);
            END IF;
    END;

    -- ------------------------------------------------------------------------
    -- G12: UPDATE the G5 enrollment SET score = 87.3   Expected: stored as 87.5, grade B
    -- ------------------------------------------------------------------------
    BEGIN
        UPDATE enrollments SET score = 87.3 WHERE enrollment_id = v_g5_id;

        SELECT score, grade INTO v_score, v_grade FROM enrollments WHERE enrollment_id = v_g5_id;

        IF v_score = 87.5 AND v_grade = 'B' THEN
            DBMS_OUTPUT.PUT_LINE('G12: PASS - stored as ' || v_score || ', grade ' || v_grade);
        ELSE
            DBMS_OUTPUT.PUT_LINE('G12: FAIL - stored as ' || v_score || ', grade ' || v_grade);
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('G12: FAIL - ' || SQLERRM);
    END;

    SELECT MIN(enrollment_id) INTO v_other_id FROM enrollments WHERE enrollment_id <> v_g5_id;
    SELECT MAX(enrollment_id) INTO v_last_id  FROM enrollments WHERE enrollment_id <> v_g5_id;

    -- ------------------------------------------------------------------------
    -- G13: UPDATE an enrollment SET score = 105   Expected: -20104
    -- ------------------------------------------------------------------------
    BEGIN
        UPDATE enrollments SET score = 105 WHERE enrollment_id = v_other_id;
        DBMS_OUTPUT.PUT_LINE('G13: FAIL - no error was raised');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_invalid_score THEN
                DBMS_OUTPUT.PUT_LINE('G13: PASS - ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('G13: FAIL - ' || SQLERRM);
            END IF;
    END;

    -- ------------------------------------------------------------------------
    -- G14: UPDATE an enrollment SET grade = 'A'   Expected: -20105
    -- ------------------------------------------------------------------------
    BEGIN
        UPDATE enrollments SET grade = 'A' WHERE enrollment_id = v_other_id;
        DBMS_OUTPUT.PUT_LINE('G14: FAIL - no error was raised');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_grade_change THEN
                DBMS_OUTPUT.PUT_LINE('G14: PASS - ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('G14: FAIL - ' || SQLERRM);
            END IF;
    END;

    -- ------------------------------------------------------------------------
    -- G15: DELETE course 101   Expected: -20106
    -- ------------------------------------------------------------------------
    BEGIN
        DELETE FROM courses WHERE course_id = 101;
        DBMS_OUTPUT.PUT_LINE('G15: FAIL - no error was raised');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_course_in_use THEN
                DBMS_OUTPUT.PUT_LINE('G15: PASS - ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('G15: FAIL - ' || SQLERRM);
            END IF;
    END;

    -- ------------------------------------------------------------------------
    -- G16: maintenance mode on, DELETE an enrollment, maintenance mode off
    -- Expected: -20108
    -- ------------------------------------------------------------------------
    BEGIN
        trg_support_pkg.set_maintenance_mode(TRUE);
        DELETE FROM enrollments WHERE enrollment_id = v_last_id;
        DBMS_OUTPUT.PUT_LINE('G16: FAIL - no error was raised');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_maintenance_mode THEN
                DBMS_OUTPUT.PUT_LINE('G16: PASS - ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('G16: FAIL - ' || SQLERRM);
            END IF;
    END;
    trg_support_pkg.set_maintenance_mode(FALSE);

    -- ------------------------------------------------------------------------
    -- G17: count the ENROLLMENT_AUDIT rows of this run by action
    -- Expected: I = 1, U = 73, D = 0
    -- (U = rows of G1 + enrollments dropped in G7 + the G12 update)
    -- ------------------------------------------------------------------------
    BEGIN
        SELECT NVL(SUM(CASE action WHEN 'I' THEN 1 ELSE 0 END), 0),
               NVL(SUM(CASE action WHEN 'U' THEN 1 ELSE 0 END), 0),
               NVL(SUM(CASE action WHEN 'D' THEN 1 ELSE 0 END), 0)
          INTO v_i, v_u, v_d
          FROM enrollment_audit
         WHERE audit_id > v_audit_before;

        IF v_i = 1 AND v_d = 0 AND v_u = v_g1_rows + v_g7_rows + 1 THEN
            DBMS_OUTPUT.PUT_LINE('G17: PASS - I = ' || v_i || ', U = ' || v_u || ', D = ' || v_d);
        ELSE
            DBMS_OUTPUT.PUT_LINE('G17: FAIL - I = ' || v_i || ', U = ' || v_u || ', D = ' || v_d);
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('G17: FAIL - ' || SQLERRM);
    END;

    DBMS_OUTPUT.PUT_LINE('---------------- audit report ----------------');
    report_pkg.audit_report(v_start);

    -- ------------------------------------------------------------------------
    -- G18: ROLLBACK and proof that the data is back to its original state
    -- Expected: 75 enrollments, 50 students, course 115 back to its seats, no audit rows
    -- ------------------------------------------------------------------------
    ROLLBACK;

    SELECT COUNT(*) INTO v_enr_after FROM enrollments;
    SELECT COUNT(*) INTO v_stu_after FROM students;
    SELECT max_students INTO v_seats_after FROM courses WHERE course_id = 115;
    SELECT COUNT(*) INTO v_audit_new FROM enrollment_audit WHERE audit_id > v_audit_before;

    DBMS_OUTPUT.PUT_LINE('G18: enrollments ' || v_enr_after || ' (before ' || v_enr_before || '), students '
        || v_stu_after || ' (before ' || v_stu_before || '), seats of course 115 '
        || v_seats_after || ' (before ' || v_seats_before || '), new audit rows ' || v_audit_new);

    IF v_enr_after = v_enr_before AND v_stu_after = v_stu_before
       AND v_seats_after = v_seats_before AND v_audit_new = 0 THEN
        DBMS_OUTPUT.PUT_LINE('G18: PASS - the data is back to its original state');
    ELSE
        DBMS_OUTPUT.PUT_LINE('G18: FAIL - the data is not back to its original state');
    END IF;
END;
/

SELECT
    (SELECT COUNT(*) FROM enrollments)                                AS enrollments_now,
    (SELECT COUNT(*) FROM students)                                   AS students_now,
    (SELECT max_students FROM courses WHERE course_id = 115)          AS seats_115_now,
    (SELECT COUNT(*) FROM enrollment_audit)                           AS audit_rows_total
FROM dual;