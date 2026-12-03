-- ================================================================================
--  FILE    : 06_go_live_test.sql
--  PHASE   : Phase 5.1 - Go-Live Validation Test Suite (G1 - G18)
--  AUTHOR  : Tuyumvire Elissa | ID: 29736
-- ================================================================================

SET SERVEROUTPUT ON;

DECLARE
    v_test_start TIMESTAMP := SYSTIMESTAMP;
    v_count      NUMBER;
    v_i_count    NUMBER;
    v_u_count    NUMBER;
    v_d_count    NUMBER;
BEGIN
    DBMS_OUTPUT.PUT_LINE('==========================================================');
    DBMS_OUTPUT.PUT_LINE('STARTING GO-LIVE TEST SUITE (G1 - G18)');
    DBMS_OUTPUT.PUT_LINE('==========================================================');

    -- G1: Recalculate all non-null scores and verify 0 grade mismatches
    DECLARE
        v_rows_updated NUMBER;
        v_mismatches   NUMBER;
    BEGIN
        UPDATE enrollments
        SET score = score
        WHERE score IS NOT NULL;
        v_rows_updated := SQL%ROWCOUNT;

        SELECT COUNT(*)
        INTO v_mismatches
        FROM enrollments
        WHERE score IS NOT NULL
          AND (
              grade IS NULL
              OR grade <> CASE
                  WHEN ROUND(score * 2) / 2 >= 90 THEN 'A'
                  WHEN ROUND(score * 2) / 2 >= 80 THEN 'B'
                  WHEN ROUND(score * 2) / 2 >= 70 THEN 'C'
                  WHEN ROUND(score * 2) / 2 >= 60 THEN 'D'
                  ELSE 'F'
              END
          );

        IF v_rows_updated = 71 AND v_mismatches = 0 THEN
            DBMS_OUTPUT.PUT_LINE('G1 : PASS (' || v_rows_updated || ' rows updated, 0 mismatches)');
        ELSE
            DBMS_OUTPUT.PUT_LINE('G1 : FAIL (updated=' || v_rows_updated || ', mismatches=' || v_mismatches || ')');
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('G1 : FAIL (' || SQLERRM || ')');
    END;

    -- G2: Insert student with unformatted names/email and no status
    DECLARE
        v_first  students.first_name%TYPE;
        v_last   students.last_name%TYPE;
        v_email  students.email%TYPE;
        v_status students.status%TYPE;
    BEGIN
        INSERT INTO students (student_id, first_name, last_name, email)
        VALUES ((SELECT NVL(MAX(student_id), 1050) + 1 FROM students), ' jane ', 'DOE', 'Jane.Doe@Email.com');

        SELECT first_name, last_name, email, status
        INTO v_first, v_last, v_email, v_status
        FROM students
        WHERE email = 'jane.doe@email.com';

        IF v_first = 'Jane' AND v_last = 'Doe'
           AND v_email = 'jane.doe@email.com' AND v_status = 'Active' THEN
            DBMS_OUTPUT.PUT_LINE('G2 : PASS (Stored as ' || v_first || ' / ' || v_last ||
                                 ' / ' || v_email || ' / ' || v_status || ')');
        ELSE
            DBMS_OUTPUT.PUT_LINE('G2 : FAIL (Unexpected stored values)');
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('G2 : FAIL (' || SQLERRM || ')');
    END;

    -- G3: Insert student with invalid email 'jane.doe-at-email' -> expect -20101
    BEGIN
        INSERT INTO students (student_id, first_name, last_name, email)
        VALUES ((SELECT NVL(MAX(student_id), 1050) + 1 FROM students), 'Jane', 'Doe', 'jane.doe-at-email');
        DBMS_OUTPUT.PUT_LINE('G3 : FAIL (Invalid email was accepted)');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
                DBMS_OUTPUT.PUT_LINE('G3 : PASS (' || SQLERRM || ')');
            ELSE
                DBMS_OUTPUT.PUT_LINE('G3 : FAIL (' || SQLERRM || ')');
            END IF;
    END;

    -- G4: Update student 1001 status to 'Expelled' -> expect -20101
    BEGIN
        UPDATE students
        SET status = 'Expelled'
        WHERE student_id = 1001;
        DBMS_OUTPUT.PUT_LINE('G4 : FAIL (Invalid status Expelled was accepted)');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
                DBMS_OUTPUT.PUT_LINE('G4 : PASS (' || SQLERRM || ')');
            ELSE
                DBMS_OUTPUT.PUT_LINE('G4 : FAIL (' || SQLERRM || ')');
            END IF;
    END;

    -- G5: Insert enrollment for student 1010, course 103 with no date or status
    DECLARE
        v_enr_date enrollments.enrollment_date%TYPE;
        v_status   enrollments.status%TYPE;
    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (enrollment_seq.NEXTVAL, 1010, 103);

        SELECT enrollment_date, status
        INTO v_enr_date, v_status
        FROM enrollments
        WHERE student_id = 1010
          AND course_id = 103;

        IF TRUNC(v_enr_date) = TRUNC(SYSDATE) AND v_status = 'Active' THEN
            DBMS_OUTPUT.PUT_LINE('G5 : PASS (Inserted with date ' ||
                                 TO_CHAR(v_enr_date, 'YYYY-MM-DD') || ' and status ' || v_status || ')');
        ELSE
            DBMS_OUTPUT.PUT_LINE('G5 : FAIL (Unexpected date or status)');
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('G5 : FAIL (' || SQLERRM || ')');
    END;

    -- G6: Insert enrollment for student 1016 (GPA 2.7) in course 110 (500-level) -> expect -20109
    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (enrollment_seq.NEXTVAL, 1016, 110);
        DBMS_OUTPUT.PUT_LINE('G6 : FAIL (Low-GPA enrollment into 500-level course succeeded)');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_gpa_too_low THEN
                DBMS_OUTPUT.PUT_LINE('G6 : PASS (' || SQLERRM || ')');
            ELSE
                DBMS_OUTPUT.PUT_LINE('G6 : FAIL (' || SQLERRM || ')');
            END IF;
    END;

    -- G7: Update student 1049 status to 'Suspended' -> cascades 1 enrollment to Dropped
    DECLARE
        v_dropped NUMBER;
    BEGIN
        UPDATE students
        SET status = 'Suspended'
        WHERE student_id = 1049;

        SELECT COUNT(*)
        INTO v_dropped
        FROM enrollments
        WHERE student_id = 1049
          AND status = 'Dropped';

        IF v_dropped = 1 THEN
            DBMS_OUTPUT.PUT_LINE('G7 : PASS (1 enrollment set to Dropped)');
        ELSE
            DBMS_OUTPUT.PUT_LINE('G7 : FAIL (Dropped count = ' || v_dropped || ')');
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('G7 : FAIL (' || SQLERRM || ')');
    END;

    -- G8: Insert enrollment for inactive/suspended student 1049 -> expect -20102
    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (enrollment_seq.NEXTVAL, 1049, 105);
        DBMS_OUTPUT.PUT_LINE('G8 : FAIL (Suspended student enrollment succeeded)');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_student_not_active THEN
                DBMS_OUTPUT.PUT_LINE('G8 : PASS (' || SQLERRM || ')');
            ELSE
                DBMS_OUTPUT.PUT_LINE('G8 : FAIL (' || SQLERRM || ')');
            END IF;
    END;

    -- G9: Update course 115 max_students = 3 (matches its 3 Active enrollments)
    DECLARE
        v_max NUMBER;
    BEGIN
        UPDATE courses
        SET max_students = 3
        WHERE course_id = 115;

        SELECT max_students
        INTO v_max
        FROM courses
        WHERE course_id = 115;

        IF v_max = 3 THEN
            DBMS_OUTPUT.PUT_LINE('G9 : PASS (Course 115 max_students updated to 3)');
        ELSE
            DBMS_OUTPUT.PUT_LINE('G9 : FAIL (max_students = ' || v_max || ')');
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('G9 : FAIL (' || SQLERRM || ')');
    END;

    -- G10: Insert enrollment for student 1020 into full course 115 -> expect -20103
    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (enrollment_seq.NEXTVAL, 1020, 115);
        DBMS_OUTPUT.PUT_LINE('G10: FAIL (Full course insert succeeded)');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_course_full THEN
                DBMS_OUTPUT.PUT_LINE('G10: PASS (' || SQLERRM || ')');
            ELSE
                DBMS_OUTPUT.PUT_LINE('G10: FAIL (' || SQLERRM || ')');
            END IF;
    END;

    -- G11: Update course 115 max_students = 2 (below 3 Active enrollments) -> expect -20107
    BEGIN
        UPDATE courses
        SET max_students = 2
        WHERE course_id = 115;
        DBMS_OUTPUT.PUT_LINE('G11: FAIL (Capacity below active count was allowed)');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_capacity_too_low THEN
                DBMS_OUTPUT.PUT_LINE('G11: PASS (' || SQLERRM || ')');
            ELSE
                DBMS_OUTPUT.PUT_LINE('G11: FAIL (' || SQLERRM || ')');
            END IF;
    END;

    -- G12: Update G5 enrollment score to 87.3 -> stored as 87.5, grade B
    DECLARE
        v_g5_id enrollments.enrollment_id%TYPE;
        v_score enrollments.score%TYPE;
        v_grade enrollments.grade%TYPE;
    BEGIN
        SELECT enrollment_id
        INTO v_g5_id
        FROM enrollments
        WHERE student_id = 1010
          AND course_id = 103;

        UPDATE enrollments
        SET score = 87.3
        WHERE enrollment_id = v_g5_id;

        SELECT score, grade
        INTO v_score, v_grade
        FROM enrollments
        WHERE enrollment_id = v_g5_id;

        IF v_score = 87.5 AND v_grade = 'B' THEN
            DBMS_OUTPUT.PUT_LINE('G12: PASS (Enrollment ' || v_g5_id || ' stored as ' ||
                                 v_score || ', grade ' || v_grade || ')');
        ELSE
            DBMS_OUTPUT.PUT_LINE('G12: FAIL (score=' || v_score || ', grade=' || v_grade || ')');
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('G12: FAIL (' || SQLERRM || ')');
    END;

    -- G13: Update enrollment 5 score = 105 -> expect -20104
    BEGIN
        UPDATE enrollments
        SET score = 105
        WHERE enrollment_id = 5;
        DBMS_OUTPUT.PUT_LINE('G13: FAIL (Out-of-range score 105 was allowed)');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_invalid_score THEN
                DBMS_OUTPUT.PUT_LINE('G13: PASS (' || SQLERRM || ')');
            ELSE
                DBMS_OUTPUT.PUT_LINE('G13: FAIL (' || SQLERRM || ')');
            END IF;
    END;

    -- G14: Update enrollment 5 grade = 'A' directly -> expect -20105
    BEGIN
        UPDATE enrollments
        SET grade = 'A'
        WHERE enrollment_id = 5;
        DBMS_OUTPUT.PUT_LINE('G14: FAIL (Direct grade update was allowed)');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_grade_change THEN
                DBMS_OUTPUT.PUT_LINE('G14: PASS (' || SQLERRM || ')');
            ELSE
                DBMS_OUTPUT.PUT_LINE('G14: FAIL (' || SQLERRM || ')');
            END IF;
    END;

    -- G15: Delete course 101 -> expect -20106
    BEGIN
        DELETE FROM courses
        WHERE course_id = 101;
        DBMS_OUTPUT.PUT_LINE('G15: FAIL (Course with enrollments was deleted)');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_course_in_use THEN
                DBMS_OUTPUT.PUT_LINE('G15: PASS (' || SQLERRM || ')');
            ELSE
                DBMS_OUTPUT.PUT_LINE('G15: FAIL (' || SQLERRM || ')');
            END IF;
    END;

    -- G16: Maintenance mode ON -> DELETE enrollment 75 -> expect -20108 -> Maintenance mode OFF
    DECLARE
        v_caught BOOLEAN := FALSE;
    BEGIN
        trg_support_pkg.set_maintenance_mode(TRUE);
        BEGIN
            DELETE FROM enrollments
            WHERE enrollment_id = 75;
        EXCEPTION
            WHEN OTHERS THEN
                IF SQLCODE = trg_support_pkg.c_err_maintenance_mode THEN
                    v_caught := TRUE;
                    DBMS_OUTPUT.PUT_LINE('G16: PASS (' || SQLERRM || ')');
                ELSE
                    DBMS_OUTPUT.PUT_LINE('G16: FAIL (' || SQLERRM || ')');
                END IF;
        END;
        trg_support_pkg.set_maintenance_mode(FALSE);

        IF NOT v_caught THEN
            DBMS_OUTPUT.PUT_LINE('G16: FAIL (Delete succeeded while maintenance mode was ON)');
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            trg_support_pkg.set_maintenance_mode(FALSE);
            DBMS_OUTPUT.PUT_LINE('G16: FAIL (' || SQLERRM || ')');
    END;

    -- G17: Count ENROLLMENT_AUDIT rows by action for this test run (Expected: I=1, U=73, D=0)
    SELECT COUNT(CASE WHEN action = 'I' THEN 1 END),
           COUNT(CASE WHEN action = 'U' THEN 1 END),
           COUNT(CASE WHEN action = 'D' THEN 1 END)
    INTO v_i_count, v_u_count, v_d_count
    FROM enrollment_audit
    WHERE changed_at >= v_test_start;

    IF v_i_count = 1 AND v_u_count = 73 AND v_d_count = 0 THEN
        DBMS_OUTPUT.PUT_LINE('G17: PASS (Audit counts -> I=' || v_i_count ||
                             ', U=' || v_u_count || ', D=' || v_d_count || ')');
    ELSE
        DBMS_OUTPUT.PUT_LINE('G17: FAIL (Audit counts -> I=' || v_i_count ||
                             ', U=' || v_u_count || ', D=' || v_d_count || ')');
    END IF;

    -- Run Phase 4 audit report before rolling back test transaction
    report_pkg.audit_report(v_test_start);

    -- Roll back all test changes
    ROLLBACK;

    -- G18: Verify database returned to exact initial state
    DECLARE
        v_enr_cnt   NUMBER;
        v_stu_cnt   NUMBER;
        v_c115_max  NUMBER;
        v_aud_cnt   NUMBER;
    BEGIN
        SELECT COUNT(*) INTO v_enr_cnt  FROM enrollments;
        SELECT COUNT(*) INTO v_stu_cnt  FROM students;
        SELECT max_students INTO v_c115_max FROM courses WHERE course_id = 115;
        SELECT COUNT(*) INTO v_aud_cnt  FROM enrollment_audit;

        IF v_enr_cnt = 75 AND v_stu_cnt = 50 AND v_c115_max = 35 AND v_aud_cnt = 0 THEN
            DBMS_OUTPUT.PUT_LINE('G18: PASS (Enrollments=' || v_enr_cnt ||
                                 ', Students=' || v_stu_cnt ||
                                 ', Course 115 seats=' || v_c115_max ||
                                 ', Audit rows=' || v_aud_cnt || ')');
        ELSE
            DBMS_OUTPUT.PUT_LINE('G18: FAIL (Enrollments=' || v_enr_cnt ||
                                 ', Students=' || v_stu_cnt ||
                                 ', Course 115 seats=' || v_c115_max ||
                                 ', Audit rows=' || v_aud_cnt || ')');
        END IF;
    END;
END;
/