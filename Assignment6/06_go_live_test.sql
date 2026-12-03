-- ============================================================
-- SCRIPT: 06_go_live_test.sql
-- PROJECT: Guarding the Registrar Data - Triggers
-- AUTHOR: Mark Rwabuneza | ID: 28750
-- PHASE: 5 (Task 5.1) - Go-Live Plain SQL Attack & Audit Test
-- ============================================================

SET SERVEROUTPUT ON;

DECLARE
    v_rows         NUMBER;
    v_mismatch_cnt NUMBER;
    v_g2_stud_id   students.student_id%TYPE;
    v_g2_first     students.first_name%TYPE;
    v_g2_last      students.last_name%TYPE;
    v_g2_email     students.email%TYPE;
    v_g2_status    students.status%TYPE;
    v_g5_enr_id    enrollments.enrollment_id%TYPE;
    v_g5_date      enrollments.enrollment_date%TYPE;
    v_g5_status    enrollments.status%TYPE;
    v_g7_dropped   NUMBER;
    v_g9_max       courses.max_students%TYPE;
    v_g12_score    enrollments.score%TYPE;
    v_g12_grade    enrollments.grade%TYPE;
    v_aud_i        NUMBER := 0;
    v_aud_u        NUMBER := 0;
    v_aud_d        NUMBER := 0;
    v_enr_cnt      NUMBER;
    v_stud_cnt     NUMBER;
    v_c115_max     courses.max_students%TYPE;
    v_aud_cnt      NUMBER;
BEGIN
    DBMS_OUTPUT.PUT_LINE('================================================================================');
    DBMS_OUTPUT.PUT_LINE('           REGISTRAR MODULE - GO-LIVE TRIGGER TEST SUITE (G1 - G18)             ');
    DBMS_OUTPUT.PUT_LINE('================================================================================');

    -- ------------------------------------------------------------
    -- G1: Heal all existing grade mismatches via plain UPDATE
    -- ------------------------------------------------------------
    BEGIN
        UPDATE enrollments
        SET score = score
        WHERE score IS NOT NULL;
        v_rows := SQL%ROWCOUNT;

        SELECT COUNT(*)
        INTO v_mismatch_cnt
        FROM enrollments
        WHERE score IS NOT NULL
          AND NVL(grade, 'X') !=
              CASE
                  WHEN score >= 90 THEN 'A'
                  WHEN score >= 80 THEN 'B'
                  WHEN score >= 70 THEN 'C'
                  WHEN score >= 60 THEN 'D'
                  ELSE 'F'
              END;

        IF v_rows = 71 AND v_mismatch_cnt = 0 THEN
            DBMS_OUTPUT.PUT_LINE('[G1]  PASS -> ' || v_rows || ' rows updated; grade-mismatch count = ' || v_mismatch_cnt);
        ELSE
            DBMS_OUTPUT.PUT_LINE('[G1]  FAIL -> rows=' || v_rows || ', mismatches=' || v_mismatch_cnt);
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('[G1]  FAIL -> ' || SQLERRM);
    END;

    -- ------------------------------------------------------------
    -- G2: INSERT student with unformatted name/email and NULL status
    -- ------------------------------------------------------------
    BEGIN
        SELECT NVL(MAX(student_id), 1050) + 1 INTO v_g2_stud_id FROM students;

        INSERT INTO students (student_id, first_name, last_name, email, gpa, status)
        VALUES (v_g2_stud_id, 'jane', 'DOE', 'Jane.Doe@Email.com', 3.50, NULL);

        SELECT first_name, last_name, email, status
        INTO v_g2_first, v_g2_last, v_g2_email, v_g2_status
        FROM students
        WHERE student_id = v_g2_stud_id;

        IF v_g2_first = 'Jane' AND v_g2_last = 'Doe' AND v_g2_email = 'jane.doe@email.com' AND v_g2_status = 'Active' THEN
            DBMS_OUTPUT.PUT_LINE('[G2]  PASS -> Stored as ' || v_g2_first || ' / ' || v_g2_last || ' / ' || v_g2_email || ' / ' || v_g2_status);
        ELSE
            DBMS_OUTPUT.PUT_LINE('[G2]  FAIL -> Unexpected formatting: ' || v_g2_first || ' ' || v_g2_last);
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('[G2]  FAIL -> ' || SQLERRM);
    END;

    -- ------------------------------------------------------------
    -- G3: INSERT student with invalid email 'jane.doe-at-email' (-20101)
    -- ------------------------------------------------------------
    BEGIN
        INSERT INTO students (student_id, first_name, last_name, email, gpa, status)
        VALUES (v_g2_stud_id + 1, 'Bad', 'Email', 'jane.doe-at-email', 3.00, 'Active');
        DBMS_OUTPUT.PUT_LINE('[G3]  FAIL -> Invalid email insert was allowed');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
                DBMS_OUTPUT.PUT_LINE('[G3]  PASS -> Caught ' || SQLCODE || ' (' || SQLERRM || ')');
            ELSE
                DBMS_OUTPUT.PUT_LINE('[G3]  FAIL -> Unexpected error: ' || SQLERRM);
            END IF;
    END;

    -- ------------------------------------------------------------
    -- G4: UPDATE student 1001 status to 'Expelled' (-20101)
    -- ------------------------------------------------------------
    BEGIN
        UPDATE students SET status = 'Expelled' WHERE student_id = 1001;
        DBMS_OUTPUT.PUT_LINE('[G4]  FAIL -> Invalid status update was allowed');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
                DBMS_OUTPUT.PUT_LINE('[G4]  PASS -> Caught ' || SQLCODE || ' (' || SQLERRM || ')');
            ELSE
                DBMS_OUTPUT.PUT_LINE('[G4]  FAIL -> Unexpected error: ' || SQLERRM);
            END IF;
    END;

    -- ------------------------------------------------------------
    -- G5: INSERT enrollment for student 1010, course 103 with NULL date/status
    -- ------------------------------------------------------------
    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id, enrollment_date, status)
        VALUES (enrollment_seq.NEXTVAL, 1010, 103, NULL, NULL)
        RETURNING enrollment_id INTO v_g5_enr_id;

        SELECT enrollment_date, status
        INTO v_g5_date, v_g5_status
        FROM enrollments
        WHERE enrollment_id = v_g5_enr_id;

        IF v_g5_date = TRUNC(SYSDATE) AND v_g5_status = 'Active' THEN
            DBMS_OUTPUT.PUT_LINE('[G5]  PASS -> Enrollment ID ' || v_g5_enr_id || ' inserted with date ' ||
                                 TO_CHAR(v_g5_date, 'DD-MON-YYYY') || ' and status ' || v_g5_status);
        ELSE
            DBMS_OUTPUT.PUT_LINE('[G5]  FAIL -> Date or status not defaulted properly');
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('[G5]  FAIL -> ' || SQLERRM);
    END;

    -- ------------------------------------------------------------
    -- G6: INSERT enrollment for student 1016 in 500-level course 110 (-20109)
    -- ------------------------------------------------------------
    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (enrollment_seq.NEXTVAL, 1016, 110);
        DBMS_OUTPUT.PUT_LINE('[G6]  FAIL -> Low GPA enrollment in 500-level course was allowed');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_gpa_too_low THEN
                DBMS_OUTPUT.PUT_LINE('[G6]  PASS -> Caught ' || SQLCODE || ' (' || SQLERRM || ')');
            ELSE
                DBMS_OUTPUT.PUT_LINE('[G6]  FAIL -> Unexpected error: ' || SQLERRM);
            END IF;
    END;

    -- ------------------------------------------------------------
    -- G7: UPDATE student 1049 status to 'Suspended' -> Cascade Dropped (R8)
    -- ------------------------------------------------------------
    BEGIN
        UPDATE students SET status = 'Suspended' WHERE student_id = 1049;

        SELECT COUNT(*)
        INTO v_g7_dropped
        FROM enrollments
        WHERE student_id = 1049
          AND status = 'Dropped';

        IF v_g7_dropped = 1 THEN
            DBMS_OUTPUT.PUT_LINE('[G7]  PASS -> Student 1049 suspended; ' || v_g7_dropped || ' enrollment set to Dropped');
        ELSE
            DBMS_OUTPUT.PUT_LINE('[G7]  FAIL -> Expected 1 Dropped enrollment, got ' || v_g7_dropped);
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('[G7]  FAIL -> ' || SQLERRM);
    END;

    -- ------------------------------------------------------------
    -- G8: INSERT enrollment for suspended student 1049 in course 105 (-20102)
    -- ------------------------------------------------------------
    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (enrollment_seq.NEXTVAL, 1049, 105);
        DBMS_OUTPUT.PUT_LINE('[G8]  FAIL -> Suspended student enrollment was allowed');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_student_not_active THEN
                DBMS_OUTPUT.PUT_LINE('[G8]  PASS -> Caught ' || SQLCODE || ' (' || SQLERRM || ')');
            ELSE
                DBMS_OUTPUT.PUT_LINE('[G8]  FAIL -> Unexpected error: ' || SQLERRM);
            END IF;
    END;

    -- ------------------------------------------------------------
    -- G9: UPDATE course 115 max_students = 3 (Allowed, matches 3 active)
    -- ------------------------------------------------------------
    BEGIN
        UPDATE courses SET max_students = 3 WHERE course_id = 115;
        SELECT max_students INTO v_g9_max FROM courses WHERE course_id = 115;

        IF v_g9_max = 3 THEN
            DBMS_OUTPUT.PUT_LINE('[G9]  PASS -> Course 115 max_students updated to ' || v_g9_max);
        ELSE
            DBMS_OUTPUT.PUT_LINE('[G9]  FAIL -> Course 115 max_students is ' || v_g9_max);
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('[G9]  FAIL -> ' || SQLERRM);
    END;

    -- ------------------------------------------------------------
    -- G10: INSERT enrollment for student 1020 in full course 115 (-20103)
    -- ------------------------------------------------------------
    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (enrollment_seq.NEXTVAL, 1020, 115);
        DBMS_OUTPUT.PUT_LINE('[G10] FAIL -> Over-capacity enrollment was allowed');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_course_full THEN
                DBMS_OUTPUT.PUT_LINE('[G10] PASS -> Caught ' || SQLCODE || ' (' || SQLERRM || ')');
            ELSE
                DBMS_OUTPUT.PUT_LINE('[G10] FAIL -> Unexpected error: ' || SQLERRM);
            END IF;
    END;

    -- ------------------------------------------------------------
    -- G11: UPDATE course 115 max_students = 2 below active count (-20107)
    -- ------------------------------------------------------------
    BEGIN
        UPDATE courses SET max_students = 2 WHERE course_id = 115;
        DBMS_OUTPUT.PUT_LINE('[G11] FAIL -> Setting max_students below active count was allowed');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_capacity_too_low THEN
                DBMS_OUTPUT.PUT_LINE('[G11] PASS -> Caught ' || SQLCODE || ' (' || SQLERRM || ')');
            ELSE
                DBMS_OUTPUT.PUT_LINE('[G11] FAIL -> Unexpected error: ' || SQLERRM);
            END IF;
    END;

    -- ------------------------------------------------------------
    -- G12: UPDATE G5 enrollment score = 87.3 -> rounded 87.5, grade B
    -- ------------------------------------------------------------
    BEGIN
        UPDATE enrollments
        SET score = 87.3
        WHERE enrollment_id = v_g5_enr_id;

        SELECT score, grade
        INTO v_g12_score, v_g12_grade
        FROM enrollments
        WHERE enrollment_id = v_g5_enr_id;

        IF v_g12_score = 87.5 AND v_g12_grade = 'B' THEN
            DBMS_OUTPUT.PUT_LINE('[G12] PASS -> Score stored as ' || v_g12_score || ', grade ' || v_g12_grade);
        ELSE
            DBMS_OUTPUT.PUT_LINE('[G12] FAIL -> Got score=' || v_g12_score || ', grade=' || v_g12_grade);
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('[G12] FAIL -> ' || SQLERRM);
    END;

    -- ------------------------------------------------------------
    -- G13: UPDATE enrollment 5 score = 105 (-20104)
    -- ------------------------------------------------------------
    BEGIN
        UPDATE enrollments SET score = 105 WHERE enrollment_id = 5;
        DBMS_OUTPUT.PUT_LINE('[G13] FAIL -> Score > 100 was allowed');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_invalid_score THEN
                DBMS_OUTPUT.PUT_LINE('[G13] PASS -> Caught ' || SQLCODE || ' (' || SQLERRM || ')');
            ELSE
                DBMS_OUTPUT.PUT_LINE('[G13] FAIL -> Unexpected error: ' || SQLERRM);
            END IF;
    END;

    -- ------------------------------------------------------------
    -- G14: UPDATE enrollment 5 grade = 'A' directly (-20105)
    -- ------------------------------------------------------------
    BEGIN
        UPDATE enrollments SET grade = 'A' WHERE enrollment_id = 5;
        DBMS_OUTPUT.PUT_LINE('[G14] FAIL -> Direct grade update was allowed');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_grade_change THEN
                DBMS_OUTPUT.PUT_LINE('[G14] PASS -> Caught ' || SQLCODE || ' (' || SQLERRM || ')');
            ELSE
                DBMS_OUTPUT.PUT_LINE('[G14] FAIL -> Unexpected error: ' || SQLERRM);
            END IF;
    END;

    -- ------------------------------------------------------------
    -- G15: DELETE course 101 while enrollments exist (-20106)
    -- ------------------------------------------------------------
    BEGIN
        DELETE FROM courses WHERE course_id = 101;
        DBMS_OUTPUT.PUT_LINE('[G15] FAIL -> Deletion of course with enrollments was allowed');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_course_in_use THEN
                DBMS_OUTPUT.PUT_LINE('[G15] PASS -> Caught ' || SQLCODE || ' (' || SQLERRM || ')');
            ELSE
                DBMS_OUTPUT.PUT_LINE('[G15] FAIL -> Unexpected error: ' || SQLERRM);
            END IF;
    END;

    -- ------------------------------------------------------------
    -- G16: Maintenance mode ON -> DELETE enrollment 75 (-20108) -> OFF
    -- ------------------------------------------------------------
    BEGIN
        trg_support_pkg.set_maintenance_mode(TRUE);
        BEGIN
            DELETE FROM enrollments WHERE enrollment_id = 75;
            DBMS_OUTPUT.PUT_LINE('[G16] FAIL -> Delete during maintenance mode was allowed');
        EXCEPTION
            WHEN OTHERS THEN
                IF SQLCODE = trg_support_pkg.c_err_maintenance_mode THEN
                    DBMS_OUTPUT.PUT_LINE('[G16] PASS -> Caught ' || SQLCODE || ' (' || SQLERRM || ')');
                ELSE
                    DBMS_OUTPUT.PUT_LINE('[G16] FAIL -> Unexpected error: ' || SQLERRM);
                END IF;
        END;
        trg_support_pkg.set_maintenance_mode(FALSE);
    END;

    -- ------------------------------------------------------------
    -- G17: Count ENROLLMENT_AUDIT rows by action for this run
    -- ------------------------------------------------------------
    SELECT
        COUNT(CASE WHEN action = 'I' THEN 1 END),
        COUNT(CASE WHEN action = 'U' THEN 1 END),
        COUNT(CASE WHEN action = 'D' THEN 1 END)
    INTO v_aud_i, v_aud_u, v_aud_d
    FROM enrollment_audit;

    IF v_aud_i = 1 AND v_aud_u = 73 AND v_aud_d = 0 THEN
        DBMS_OUTPUT.PUT_LINE('[G17] PASS -> ENROLLMENT_AUDIT counts: I=' || v_aud_i || ', U=' || v_aud_u || ', D=' || v_aud_d);
    ELSE
        DBMS_OUTPUT.PUT_LINE('[G17] FAIL -> Expected I=1, U=73, D=0; got I=' || v_aud_i || ', U=' || v_aud_u || ', D=' || v_aud_d);
    END IF;

    -- Print full audit report before rolling back
    DBMS_OUTPUT.PUT_LINE(CHR(10) || '--- Printing report_pkg.audit_report prior to ROLLBACK ---');
    report_pkg.audit_report;

    -- ------------------------------------------------------------
    -- G18: ROLLBACK and verify database is restored to baseline
    -- ------------------------------------------------------------
    ROLLBACK;

    SELECT COUNT(*) INTO v_enr_cnt FROM enrollments;
    SELECT COUNT(*) INTO v_stud_cnt FROM students;
    SELECT max_students INTO v_c115_max FROM courses WHERE course_id = 115;
    SELECT COUNT(*) INTO v_aud_cnt FROM enrollment_audit;

    IF v_enr_cnt = 75 AND v_stud_cnt = 50 AND v_c115_max = 35 AND v_aud_cnt = 0 THEN
        DBMS_OUTPUT.PUT_LINE('[G18] PASS -> After ROLLBACK: ' || v_enr_cnt || ' enrollments, ' ||
                             v_stud_cnt || ' students, course 115 max_students=' || v_c115_max ||
                             ', audit rows=' || v_aud_cnt);
    ELSE
        DBMS_OUTPUT.PUT_LINE('[G18] FAIL -> Post-rollback counts mismatch: enr=' || v_enr_cnt ||
                             ', stud=' || v_stud_cnt || ', c115=' || v_c115_max || ', aud=' || v_aud_cnt);
    END IF;
    DBMS_OUTPUT.PUT_LINE('================================================================================');
END;
/