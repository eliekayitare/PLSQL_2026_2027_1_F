-- =============================================================================
-- SCRIPT  : 06_go_live_test.sql
-- PURPOSE : Phase 5.1 - Plain SQL Go-Live Attack Test Suite (G1-G18)
-- RULES   : R1 - R11
-- AUTHOR  : Mico Shingiro Abou Nasaire | ID: 20251SEN235
-- =============================================================================

SET DEFINE OFF;
SET SERVEROUTPUT ON;

DECLARE
    v_rows         NUMBER;
    v_mismatch_cnt NUMBER;
    v_new_stu_id   STUDENTS.student_id%TYPE;
    v_fname        STUDENTS.first_name%TYPE;
    v_lname        STUDENTS.last_name%TYPE;
    v_email        STUDENTS.email%TYPE;
    v_status       STUDENTS.status%TYPE;
    v_g5_enr_id    ENROLLMENTS.enrollment_id%TYPE;
    v_g5_date      ENROLLMENTS.enrollment_date%TYPE;
    v_g5_status    ENROLLMENTS.status%TYPE;
    v_g12_score    ENROLLMENTS.score%TYPE;
    v_g12_grade    ENROLLMENTS.grade%TYPE;
    v_cnt_i        NUMBER;
    v_cnt_u        NUMBER;
    v_cnt_d        NUMBER;
    v_tot_enr      NUMBER;
    v_tot_stu      NUMBER;
    v_c115_max     COURSES.max_students%TYPE;
    v_tot_aud      NUMBER;
BEGIN
    DBMS_OUTPUT.PUT_LINE('========================================================================');
    DBMS_OUTPUT.PUT_LINE('STARTING GO-LIVE DATABASE TRIGGER TEST SUITE (PLAIN SQL)');
    DBMS_OUTPUT.PUT_LINE('========================================================================');

    -- G1: Re-save all non-null scores so trg_enrollments_score fixes stored grades
    BEGIN
        UPDATE ENROLLMENTS SET score = score WHERE score IS NOT NULL;
        v_rows := SQL%ROWCOUNT;

        SELECT COUNT(*) INTO v_mismatch_cnt
        FROM ENROLLMENTS
        WHERE score IS NOT NULL
          AND NVL(grade, 'X') <> CASE
                WHEN score >= 90 THEN 'A'
                WHEN score >= 80 THEN 'B'
                WHEN score >= 70 THEN 'C'
                WHEN score >= 60 THEN 'D'
                ELSE 'F'
              END;

        DBMS_OUTPUT.PUT_LINE('[G1]  Updated ' || v_rows || ' rows | Remaining grade mismatches: ' || v_mismatch_cnt);
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('[G1]  FAIL: ' || SQLERRM);
    END;

    -- G2: Insert student with messy casing/spaces and NULL status
    BEGIN
        SELECT NVL(MAX(student_id), 1000) + 1 INTO v_new_stu_id FROM STUDENTS;

        INSERT INTO STUDENTS (student_id, first_name, last_name, email, status)
        VALUES (v_new_stu_id, '  jane ', ' DOE', 'Jane.Doe@Email.com', NULL);

        SELECT first_name, last_name, email, status
        INTO v_fname, v_lname, v_email, v_status
        FROM STUDENTS
        WHERE student_id = v_new_stu_id;

        DBMS_OUTPUT.PUT_LINE('[G2]  PASS -> Stored as: ' || v_fname || ' / ' || v_lname ||
                             ' / ' || v_email || ' / ' || v_status);
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('[G2]  FAIL: ' || SQLERRM);
    END;

    -- G3: Insert student with invalid email 'jane.doe-at-email' -> expect -20101
    BEGIN
        INSERT INTO STUDENTS (student_id, first_name, last_name, email)
        VALUES (v_new_stu_id + 1, 'Bad', 'Email', 'jane.doe-at-email');
        DBMS_OUTPUT.PUT_LINE('[G3]  FAIL: Insert succeeded unexpectedly');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
                DBMS_OUTPUT.PUT_LINE('[G3]  PASS (' || SQLCODE || '): ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('[G3]  FAIL: ' || SQLERRM);
            END IF;
    END;

    -- G4: Update student 1001 status to 'Expelled' -> expect -20101
    BEGIN
        UPDATE STUDENTS SET status = 'Expelled' WHERE student_id = 1001;
        DBMS_OUTPUT.PUT_LINE('[G4]  FAIL: Update succeeded unexpectedly');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
                DBMS_OUTPUT.PUT_LINE('[G4]  PASS (' || SQLCODE || '): ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('[G4]  FAIL: ' || SQLERRM);
            END IF;
    END;

    -- G5: Insert enrollment for student 1010, course 103 with NULL date & status
    BEGIN
        INSERT INTO ENROLLMENTS (enrollment_id, student_id, course_id, enrollment_date, status)
        VALUES (enrollment_seq.NEXTVAL, 1010, 103, NULL, NULL);

        SELECT enrollment_id, enrollment_date, status
        INTO v_g5_enr_id, v_g5_date, v_g5_status
        FROM ENROLLMENTS
        WHERE student_id = 1010 AND course_id = 103;

        DBMS_OUTPUT.PUT_LINE('[G5]  PASS -> Enrollment ' || v_g5_enr_id || ' inserted with date ' ||
                             TO_CHAR(v_g5_date, 'YYYY-MM-DD') || ' and status ' || v_g5_status);
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('[G5]  FAIL: ' || SQLERRM);
    END;

    -- G6: Insert enrollment for student 1016 in 500-level course 110 -> expect -20109
    BEGIN
        INSERT INTO ENROLLMENTS (enrollment_id, student_id, course_id)
        VALUES (enrollment_seq.NEXTVAL, 1016, 110);
        DBMS_OUTPUT.PUT_LINE('[G6]  FAIL: Insert succeeded unexpectedly');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_gpa_too_low THEN
                DBMS_OUTPUT.PUT_LINE('[G6]  PASS (' || SQLCODE || '): ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('[G6]  FAIL: ' || SQLERRM);
            END IF;
    END;

    -- G7: Update student 1049 status to 'Suspended' -> cascades Active enrollments to 'Dropped'
    BEGIN
        UPDATE STUDENTS SET status = 'Suspended' WHERE student_id = 1049;

        SELECT COUNT(*) INTO v_rows
        FROM ENROLLMENTS
        WHERE student_id = 1049 AND status = 'Dropped';

        DBMS_OUTPUT.PUT_LINE('[G7]  PASS -> Student 1049 Suspended; Dropped enrollments: ' || v_rows);
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('[G7]  FAIL: ' || SQLERRM);
    END;

    -- G8: Insert enrollment for Suspended student 1049 in course 105 -> expect -20102
    BEGIN
        INSERT INTO ENROLLMENTS (enrollment_id, student_id, course_id)
        VALUES (enrollment_seq.NEXTVAL, 1049, 105);
        DBMS_OUTPUT.PUT_LINE('[G8]  FAIL: Insert succeeded unexpectedly');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_student_not_active THEN
                DBMS_OUTPUT.PUT_LINE('[G8]  PASS (' || SQLCODE || '): ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('[G8]  FAIL: ' || SQLERRM);
            END IF;
    END;

    -- G9: Update course 115 max_students = 3 (matches current 3 Active enrollments)
    BEGIN
        UPDATE COURSES SET max_students = 3 WHERE course_id = 115;
        DBMS_OUTPUT.PUT_LINE('[G9]  PASS -> Course 115 max_students set to 3');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('[G9]  FAIL: ' || SQLERRM);
    END;

    -- G10: Insert enrollment for student 1020 in full course 115 -> expect -20103
    BEGIN
        INSERT INTO ENROLLMENTS (enrollment_id, student_id, course_id)
        VALUES (enrollment_seq.NEXTVAL, 1020, 115);
        DBMS_OUTPUT.PUT_LINE('[G10] FAIL: Insert succeeded unexpectedly');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_course_full THEN
                DBMS_OUTPUT.PUT_LINE('[G10] PASS (' || SQLCODE || '): ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('[G10] FAIL: ' || SQLERRM);
            END IF;
    END;

    -- G11: Update course 115 max_students = 2 (below 3 Active enrollments) -> expect -20107
    BEGIN
        UPDATE COURSES SET max_students = 2 WHERE course_id = 115;
        DBMS_OUTPUT.PUT_LINE('[G11] FAIL: Update succeeded unexpectedly');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_capacity_too_low THEN
                DBMS_OUTPUT.PUT_LINE('[G11] PASS (' || SQLCODE || '): ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('[G11] FAIL: ' || SQLERRM);
            END IF;
    END;

    -- G12: Update G5 enrollment score to 87.3 -> stored as 87.5, grade B
    BEGIN
        UPDATE ENROLLMENTS
        SET score = 87.3
        WHERE enrollment_id = v_g5_enr_id;

        SELECT score, grade
        INTO v_g12_score, v_g12_grade
        FROM ENROLLMENTS
        WHERE enrollment_id = v_g5_enr_id;

        DBMS_OUTPUT.PUT_LINE('[G12] PASS -> Score: ' || v_g12_score || ', Grade: ' || v_g12_grade);
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('[G12] FAIL: ' || SQLERRM);
    END;

    -- G13: Update enrollment 5 score = 105 -> expect -20104
    BEGIN
        UPDATE ENROLLMENTS SET score = 105 WHERE enrollment_id = 5;
        DBMS_OUTPUT.PUT_LINE('[G13] FAIL: Update succeeded unexpectedly');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_invalid_score THEN
                DBMS_OUTPUT.PUT_LINE('[G13] PASS (' || SQLCODE || '): ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('[G13] FAIL: ' || SQLERRM);
            END IF;
    END;

    -- G14: Update enrollment 5 grade = 'A' directly -> expect -20105
    BEGIN
        UPDATE ENROLLMENTS SET grade = 'A' WHERE enrollment_id = 5;
        DBMS_OUTPUT.PUT_LINE('[G14] FAIL: Update succeeded unexpectedly');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_grade_change THEN
                DBMS_OUTPUT.PUT_LINE('[G14] PASS (' || SQLCODE || '): ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('[G14] FAIL: ' || SQLERRM);
            END IF;
    END;

    -- G15: Delete course 101 -> expect -20106
    BEGIN
        DELETE FROM COURSES WHERE course_id = 101;
        DBMS_OUTPUT.PUT_LINE('[G15] FAIL: Delete succeeded unexpectedly');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_course_in_use THEN
                DBMS_OUTPUT.PUT_LINE('[G15] PASS (' || SQLCODE || '): ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('[G15] FAIL: ' || SQLERRM);
            END IF;
    END;

    -- G16: Maintenance mode ON -> DELETE enrollment 75 -> expect -20108 -> Maintenance mode OFF
    BEGIN
        trg_support_pkg.set_maintenance_mode(TRUE);
        DELETE FROM ENROLLMENTS WHERE enrollment_id = 75;
        trg_support_pkg.set_maintenance_mode(FALSE);
        DBMS_OUTPUT.PUT_LINE('[G16] FAIL: Delete succeeded during maintenance mode');
    EXCEPTION
        WHEN OTHERS THEN
            trg_support_pkg.set_maintenance_mode(FALSE);
            IF SQLCODE = trg_support_pkg.c_err_maintenance_mode THEN
                DBMS_OUTPUT.PUT_LINE('[G16] PASS (' || SQLCODE || '): ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('[G16] FAIL: ' || SQLERRM);
            END IF;
    END;

    -- G17: Count ENROLLMENT_AUDIT rows by action for this run
    SELECT COUNT(CASE WHEN action = 'I' THEN 1 END),
           COUNT(CASE WHEN action = 'U' THEN 1 END),
           COUNT(CASE WHEN action = 'D' THEN 1 END)
    INTO v_cnt_i, v_cnt_u, v_cnt_d
    FROM ENROLLMENT_AUDIT;

    DBMS_OUTPUT.PUT_LINE('[G17] Audit counts -> I = ' || v_cnt_i || ', U = ' || v_cnt_u || ', D = ' || v_cnt_d);

    -- Print full audit report before ROLLBACK
    report_pkg.audit_report;

    -- G18: Rollback all test changes and verify clean baseline state
    ROLLBACK;

    SELECT COUNT(*) INTO v_tot_enr FROM ENROLLMENTS;
    SELECT COUNT(*) INTO v_tot_stu FROM STUDENTS;
    SELECT max_students INTO v_c115_max FROM COURSES WHERE course_id = 115;
    SELECT COUNT(*) INTO v_tot_aud FROM ENROLLMENT_AUDIT;

    DBMS_OUTPUT.PUT_LINE('[G18] After ROLLBACK -> Enrollments: ' || v_tot_enr ||
                         ', Students: ' || v_tot_stu ||
                         ', Course 115 max_students: ' || v_c115_max ||
                         ', Audit rows: ' || v_tot_aud);
END;
/