-- ============================================================================
-- SCRIPT  : 06_go_live_test.sql
-- PURPOSE : Phase 5.1 - Go-Live Plain SQL Attack Suite (Tests G1 - G18)
--           Proves triggers enforce R1-R11 even when registrar_pkg is bypassed.
-- MODULE  : Registrar Module 2.0 - Triggers
-- Author  : Diane Iradukunda  ID: 20251SEN123
-- ============================================================================

SET SERVEROUTPUT ON;

DECLARE
    v_rows         NUMBER;
    v_g5_enr_id    NUMBER;
    v_g5_date      DATE;
    v_g5_status    enrollments.status%TYPE;
    v_g2_first     students.first_name%TYPE;
    v_g2_last      students.last_name%TYPE;
    v_g2_email     students.email%TYPE;
    v_g2_status    students.status%TYPE;
    v_g12_score    enrollments.score%TYPE;
    v_g12_grade    enrollments.grade%TYPE;
    v_cnt_i        NUMBER;
    v_cnt_u        NUMBER;
    v_cnt_d        NUMBER;
    v_mismatch_cnt NUMBER;
BEGIN
    DBMS_OUTPUT.PUT_LINE('================================================================================');
    DBMS_OUTPUT.PUT_LINE('STARTING ASSIGNMENT 6 GO-LIVE TEST SUITE (G1 - G17)');
    DBMS_OUTPUT.PUT_LINE('================================================================================');

    -- ------------------------------------------------------------------------
    -- G1: UPDATE enrollments SET score = score WHERE score IS NOT NULL
    -- Expected: 71 rows updated; grade-mismatch query returns 0 rows
    -- ------------------------------------------------------------------------
    UPDATE enrollments
    SET score = score
    WHERE score IS NOT NULL;
    v_rows := SQL%ROWCOUNT;

    SELECT COUNT(*)
    INTO v_mismatch_cnt
    FROM enrollments
    WHERE score IS NOT NULL
      AND NVL(grade, 'NONE') <> CASE
                                    WHEN score >= 90 THEN 'A'
                                    WHEN score >= 80 THEN 'B'
                                    WHEN score >= 70 THEN 'C'
                                    WHEN score >= 60 THEN 'D'
                                    ELSE 'F'
                                END;

    DBMS_OUTPUT.PUT_LINE('G1  | ' || CASE WHEN v_rows = 71 AND v_mismatch_cnt = 0 THEN 'PASS' ELSE 'FAIL' END ||
                         ' -> Updated ' || v_rows || ' rows; grade mismatches now = ' || v_mismatch_cnt);

    -- ------------------------------------------------------------------------
    -- G2: INSERT student ('  jane ', 'DOE', 'Jane.Doe@Email.com', status NULL)
    -- Expected: Stored as Jane / Doe / jane.doe@email.com / Active
    -- ------------------------------------------------------------------------
    INSERT INTO students (student_id, first_name, last_name, email, gpa, status)
    VALUES (9901, '  jane ', 'DOE', 'Jane.Doe@Email.com', 3.50, NULL);

    SELECT first_name, last_name, email, status
    INTO v_g2_first, v_g2_last, v_g2_email, v_g2_status
    FROM students
    WHERE student_id = 9901;

    DBMS_OUTPUT.PUT_LINE('G2  | ' ||
                         CASE WHEN v_g2_first = 'Jane' AND v_g2_last = 'Doe'
                               AND v_g2_email = 'jane.doe@email.com' AND v_g2_status = 'Active'
                              THEN 'PASS' ELSE 'FAIL' END ||
                         ' -> Stored as: ' || v_g2_first || ' / ' || v_g2_last ||
                         ' / ' || v_g2_email || ' / ' || v_g2_status);

    -- ------------------------------------------------------------------------
    -- G3: INSERT student with invalid email 'jane.doe-at-email'
    -- Expected: -20101 (c_err_invalid_student)
    -- ------------------------------------------------------------------------
    BEGIN
        INSERT INTO students (student_id, first_name, last_name, email, gpa)
        VALUES (9902, 'Jane', 'Doe', 'jane.doe-at-email', 3.20);
        DBMS_OUTPUT.PUT_LINE('G3  | FAIL -> Invalid email insert was unexpectedly allowed');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
                DBMS_OUTPUT.PUT_LINE('G3  | PASS -> ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('G3  | FAIL -> ' || SQLERRM);
            END IF;
    END;

    -- ------------------------------------------------------------------------
    -- G4: UPDATE student 1001 SET status = 'Expelled'
    -- Expected: -20101 (c_err_invalid_student)
    -- ------------------------------------------------------------------------
    BEGIN
        UPDATE students
        SET status = 'Expelled'
        WHERE student_id = 1001;
        DBMS_OUTPUT.PUT_LINE('G4  | FAIL -> Invalid status update was unexpectedly allowed');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
                DBMS_OUTPUT.PUT_LINE('G4  | PASS -> ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('G4  | FAIL -> ' || SQLERRM);
            END IF;
    END;

    -- ------------------------------------------------------------------------
    -- G5: INSERT enrollment: student 1010, course 103, no date or status
    -- Expected: Inserted with today's date (TRUNC(SYSDATE)) and status Active
    -- ------------------------------------------------------------------------
    INSERT INTO enrollments (enrollment_id, student_id, course_id)
    VALUES ((SELECT NVL(MAX(enrollment_id), 0) + 1 FROM enrollments), 1010, 103);

    -- Find G5 enrollment_id dynamically using SQL
    SELECT enrollment_id, enrollment_date, status
    INTO v_g5_enr_id, v_g5_date, v_g5_status
    FROM enrollments
    WHERE student_id = 1010
      AND course_id  = 103;

    DBMS_OUTPUT.PUT_LINE('G5  | ' ||
                         CASE WHEN TRUNC(v_g5_date) = TRUNC(SYSDATE) AND v_g5_status = 'Active'
                              THEN 'PASS' ELSE 'FAIL' END ||
                         ' -> Enrollment ID ' || v_g5_enr_id ||
                         ' inserted with date ' || TO_CHAR(v_g5_date, 'YYYY-MM-DD') ||
                         ' and status ' || v_g5_status);

    -- ------------------------------------------------------------------------
    -- G6: INSERT enrollment: student 1016, course 110 (500-level, GPA < 3.0)
    -- Expected: -20109 (c_err_gpa_too_low)
    -- ------------------------------------------------------------------------
    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES ((SELECT NVL(MAX(enrollment_id), 0) + 1 FROM enrollments), 1016, 110);
        DBMS_OUTPUT.PUT_LINE('G6  | FAIL -> Low GPA 500-level enrollment was unexpectedly allowed');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_gpa_too_low THEN
                DBMS_OUTPUT.PUT_LINE('G6  | PASS -> ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('G6  | FAIL -> ' || SQLERRM);
            END IF;
    END;

    -- ------------------------------------------------------------------------
    -- G7: UPDATE student 1049 SET status = 'Suspended'
    -- Expected: 1 Active enrollment cascaded to Dropped
    -- ------------------------------------------------------------------------
    UPDATE students
    SET status = 'Suspended'
    WHERE student_id = 1049;

    SELECT COUNT(*)
    INTO v_rows
    FROM enrollments
    WHERE student_id = 1049
      AND status = 'Dropped';

    DBMS_OUTPUT.PUT_LINE('G7  | ' || CASE WHEN v_rows = 1 THEN 'PASS' ELSE 'FAIL' END ||
                         ' -> Student 1049 Suspended; Dropped enrollments = ' || v_rows);

    -- ------------------------------------------------------------------------
    -- G8: INSERT enrollment: student 1049, course 105 (Inactive/Suspended)
    -- Expected: -20102 (c_err_student_not_active)
    -- ------------------------------------------------------------------------
    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES ((SELECT NVL(MAX(enrollment_id), 0) + 1 FROM enrollments), 1049, 105);
        DBMS_OUTPUT.PUT_LINE('G8  | FAIL -> Suspended student enrollment was unexpectedly allowed');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_student_not_active THEN
                DBMS_OUTPUT.PUT_LINE('G8  | PASS -> ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('G8  | FAIL -> ' || SQLERRM);
            END IF;
    END;

    -- ------------------------------------------------------------------------
    -- G9: UPDATE course 115 SET max_students = 3
    -- Expected: Allowed (matches 3 Active enrollments)
    -- ------------------------------------------------------------------------
    UPDATE courses
    SET max_students = 3
    WHERE course_id = 115;

    DBMS_OUTPUT.PUT_LINE('G9  | ' || CASE WHEN SQL%ROWCOUNT = 1 THEN 'PASS' ELSE 'FAIL' END ||
                         ' -> Course 115 max_students updated to 3');

    -- ------------------------------------------------------------------------
    -- G10: INSERT enrollment: student 1020, course 115 (course now full)
    -- Expected: -20103 (c_err_course_full); insert undone
    -- ------------------------------------------------------------------------
    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES ((SELECT NVL(MAX(enrollment_id), 0) + 1 FROM enrollments), 1020, 115);
        DBMS_OUTPUT.PUT_LINE('G10 | FAIL -> Over-capacity enrollment was unexpectedly allowed');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_course_full THEN
                DBMS_OUTPUT.PUT_LINE('G10 | PASS -> ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('G10 | FAIL -> ' || SQLERRM);
            END IF;
    END;

    -- ------------------------------------------------------------------------
    -- G11: UPDATE course 115 SET max_students = 2 (below 3 Active enrollments)
    -- Expected: -20107 (c_err_capacity_too_low)
    -- ------------------------------------------------------------------------
    BEGIN
        UPDATE courses
        SET max_students = 2
        WHERE course_id = 115;
        DBMS_OUTPUT.PUT_LINE('G11 | FAIL -> Capacity below Active enrollments was unexpectedly allowed');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_capacity_too_low THEN
                DBMS_OUTPUT.PUT_LINE('G11 | PASS -> ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('G11 | FAIL -> ' || SQLERRM);
            END IF;
    END;

    -- ------------------------------------------------------------------------
    -- G12: UPDATE the G5 enrollment SET score = 87.3
    -- Expected: Stored as score 87.5, grade B
    -- ------------------------------------------------------------------------
    UPDATE enrollments
    SET score = 87.3
    WHERE enrollment_id = v_g5_enr_id;

    SELECT score, grade
    INTO v_g12_score, v_g12_grade
    FROM enrollments
    WHERE enrollment_id = v_g5_enr_id;

    DBMS_OUTPUT.PUT_LINE('G12 | ' ||
                         CASE WHEN v_g12_score = 87.5 AND v_g12_grade = 'B' THEN 'PASS' ELSE 'FAIL' END ||
                         ' -> G5 enrollment updated: score = ' || v_g12_score || ', grade = ' || v_g12_grade);

    -- ------------------------------------------------------------------------
    -- G13: UPDATE enrollment 5 SET score = 105
    -- Expected: -20104 (c_err_invalid_score)
    -- ------------------------------------------------------------------------
    BEGIN
        UPDATE enrollments
        SET score = 105
        WHERE enrollment_id = 5;
        DBMS_OUTPUT.PUT_LINE('G13 | FAIL -> Score > 100 was unexpectedly allowed');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_invalid_score THEN
                DBMS_OUTPUT.PUT_LINE('G13 | PASS -> ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('G13 | FAIL -> ' || SQLERRM);
            END IF;
    END;

    -- ------------------------------------------------------------------------
    -- G14: UPDATE enrollment 5 SET grade = 'A' (without updating score)
    -- Expected: -20105 (c_err_grade_change)
    -- ------------------------------------------------------------------------
    BEGIN
        UPDATE enrollments
        SET grade = 'A'
        WHERE enrollment_id = 5;
        DBMS_OUTPUT.PUT_LINE('G14 | FAIL -> Direct grade update was unexpectedly allowed');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_grade_change THEN
                DBMS_OUTPUT.PUT_LINE('G14 | PASS -> ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('G14 | FAIL -> ' || SQLERRM);
            END IF;
    END;

    -- ------------------------------------------------------------------------
    -- G15: DELETE course 101 (still has enrollments)
    -- Expected: -20106 (c_err_course_in_use)
    -- ------------------------------------------------------------------------
    BEGIN
        DELETE FROM courses
        WHERE course_id = 101;
        DBMS_OUTPUT.PUT_LINE('G15 | FAIL -> Course deletion with enrollments was unexpectedly allowed');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_course_in_use THEN
                DBMS_OUTPUT.PUT_LINE('G15 | PASS -> ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('G15 | FAIL -> ' || SQLERRM);
            END IF;
    END;

    -- ------------------------------------------------------------------------
    -- G16: Maintenance mode ON, DELETE enrollment 75, then maintenance mode OFF
    -- Expected: -20108 (c_err_maintenance_mode)
    -- ------------------------------------------------------------------------
    trg_support_pkg.set_maintenance_mode(TRUE);
    BEGIN
        DELETE FROM enrollments
        WHERE enrollment_id = 75;
        DBMS_OUTPUT.PUT_LINE('G16 | FAIL -> Delete during maintenance mode was unexpectedly allowed');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_maintenance_mode THEN
                DBMS_OUTPUT.PUT_LINE('G16 | PASS -> ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('G16 | FAIL -> ' || SQLERRM);
            END IF;
    END;
    trg_support_pkg.set_maintenance_mode(FALSE);

    -- ------------------------------------------------------------------------
    -- G17: Count ENROLLMENT_AUDIT rows by action for this run
    -- Expected: I = 1, U = 73, D = 0
    -- ------------------------------------------------------------------------
    SELECT COUNT(CASE WHEN action = 'I' THEN 1 END),
           COUNT(CASE WHEN action = 'U' THEN 1 END),
           COUNT(CASE WHEN action = 'D' THEN 1 END)
    INTO v_cnt_i, v_cnt_u, v_cnt_d
    FROM enrollment_audit;

    DBMS_OUTPUT.PUT_LINE('G17 | ' ||
                         CASE WHEN v_cnt_i = 1 AND v_cnt_u = 73 AND v_cnt_d = 0 THEN 'PASS' ELSE 'FAIL' END ||
                         ' -> Audit counts: I=' || v_cnt_i || ', U=' || v_cnt_u || ', D=' || v_cnt_d);

    -- Print full chronological audit report before rollback (Phase 4)
    DBMS_OUTPUT.PUT_LINE('');
    report_pkg.audit_report;

    -- Rollback all test DML so original lab tables remain clean
    ROLLBACK;
    DBMS_OUTPUT.PUT_LINE('ROLLBACK executed successfully.');
END;
/

-- ----------------------------------------------------------------------------
-- G18: SQL Verification After ROLLBACK
-- Expected: 75 enrollments, 50 students, course 115 max_students = 35, 0 audit rows
-- ----------------------------------------------------------------------------
SELECT 
    (SELECT COUNT(*) FROM enrollments) AS total_enrollments,
    (SELECT COUNT(*) FROM students) AS total_students,
    (SELECT max_students FROM courses WHERE course_id = 115) AS course_115_seats,
    (SELECT COUNT(*) FROM enrollment_audit) AS total_audit_rows
FROM dual;