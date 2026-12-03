-- ============================================================
-- File    : 06_go_live_test.sql
-- Phase   : 5.1 - Go-Live Test (Plain SQL Attack)
-- Author  : [UWASE CATHY] | ID: [29078]
-- ============================================================

SET SERVEROUTPUT ON SIZE UNLIMITED;

DECLARE
    v_start_time      TIMESTAMP := SYSTIMESTAMP;
    v_g5_enroll_id    enrollments.enrollment_id%TYPE;
    v_student_id      students.student_id%TYPE;
    v_first_name      students.first_name%TYPE;
    v_last_name       students.last_name%TYPE;
    v_email           students.email%TYPE;
    v_status          students.status%TYPE;
    v_enroll_date     enrollments.enrollment_date%TYPE;
    v_enroll_status   enrollments.status%TYPE;
    v_score           enrollments.score%TYPE;
    v_grade           enrollments.grade%TYPE;
    v_count           NUMBER;
    v_ins_cnt         NUMBER;
    v_upd_cnt         NUMBER;
    v_del_cnt         NUMBER;
    v_seats           courses.max_students%TYPE;
BEGIN
    DBMS_OUTPUT.PUT_LINE('=== STARTING GO-LIVE TEST ===');

    -- --------------------------------------------------------
    -- G1: UPDATE enrollments SET score = score WHERE score IS NOT NULL
    -- --------------------------------------------------------
    BEGIN
        UPDATE enrollments
           SET score = score
         WHERE score IS NOT NULL;

        v_count := SQL%ROWCOUNT;

        -- Re-run Phase 0 grade-mismatch check
        SELECT COUNT(*)
          INTO v_ins_cnt
          FROM enrollments
         WHERE score IS NOT NULL
           AND NVL(grade, 'X') <> CASE
                                    WHEN ROUND(score * 2) / 2 >= 90 THEN 'A'
                                    WHEN ROUND(score * 2) / 2 >= 80 THEN 'B'
                                    WHEN ROUND(score * 2) / 2 >= 70 THEN 'C'
                                    WHEN ROUND(score * 2) / 2 >= 60 THEN 'D'
                                    ELSE 'F'
                                  END;

        DBMS_OUTPUT.PUT_LINE('G1: PASS - ' || v_count || ' rows updated; grade-mismatch rows = ' || v_ins_cnt);
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('G1: FAIL - ' || SQLERRM);
    END;

    -- --------------------------------------------------------
    -- G2: INSERT student ' jane ', ' DOE', 'Jane.Doe@Email.com', no status
    -- --------------------------------------------------------
    BEGIN
        INSERT INTO students (student_id, first_name, last_name, email)
        VALUES (
            (SELECT NVL(MAX(student_id), 1000) + 1 FROM students),
            ' jane ',
            ' DOE',
            'Jane.Doe@Email.com'
        )
        RETURNING student_id, first_name, last_name, email, status
             INTO v_student_id, v_first_name, v_last_name, v_email, v_status;

        IF v_first_name = 'Jane' AND v_last_name = 'Doe'
           AND v_email = 'jane.doe@email.com' AND v_status = 'Active' THEN
            DBMS_OUTPUT.PUT_LINE('G2: PASS - Stored as ' || v_first_name || ' / ' || v_last_name || ' / ' || v_email || ' / ' || v_status);
        ELSE
            DBMS_OUTPUT.PUT_LINE('G2: FAIL - Unexpected values: ' || v_first_name || ' / ' || v_last_name || ' / ' || v_email || ' / ' || v_status);
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('G2: FAIL - ' || SQLERRM);
    END;

    -- --------------------------------------------------------
    -- G3: INSERT student with invalid e-mail 'jane.doe-at-email'
    -- --------------------------------------------------------
    BEGIN
        INSERT INTO students (student_id, first_name, last_name, email)
        VALUES (
            (SELECT NVL(MAX(student_id), 1000) + 1 FROM students),
            'Test',
            'User',
            'jane.doe-at-email'
        );
        DBMS_OUTPUT.PUT_LINE('G3: FAIL - Insert succeeded unexpectedly');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
                DBMS_OUTPUT.PUT_LINE('G3: PASS - Caught expected error ' || SQLCODE);
            ELSE
                DBMS_OUTPUT.PUT_LINE('G3: FAIL - ' || SQLERRM);
            END IF;
    END;

    -- --------------------------------------------------------
    -- G4: UPDATE student 1001 SET status = 'Expelled'
    -- --------------------------------------------------------
    BEGIN
        UPDATE students
           SET status = 'Expelled'
         WHERE student_id = 1001;
        DBMS_OUTPUT.PUT_LINE('G4: FAIL - Update succeeded unexpectedly');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
                DBMS_OUTPUT.PUT_LINE('G4: PASS - Caught expected error ' || SQLCODE);
            ELSE
                DBMS_OUTPUT.PUT_LINE('G4: FAIL - ' || SQLERRM);
            END IF;
    END;

    -- --------------------------------------------------------
    -- G5: INSERT enrollment: student 1010, course 103, no date or status
    -- --------------------------------------------------------
    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (
            (SELECT NVL(MAX(enrollment_id), 0) + 1 FROM enrollments),
            1010,
            103
        )
        RETURNING enrollment_id, enrollment_date, status
             INTO v_g5_enroll_id, v_enroll_date, v_enroll_status;

        IF TRUNC(v_enroll_date) = TRUNC(SYSDATE) AND v_enroll_status = 'Active' THEN
            DBMS_OUTPUT.PUT_LINE('G5: PASS - Enrollment ' || v_g5_enroll_id || ' inserted with date ' || TO_CHAR(v_enroll_date, 'YYYY-MM-DD') || ' and status ' || v_enroll_status);
        ELSE
            DBMS_OUTPUT.PUT_LINE('G5: FAIL - Unexpected date/status');
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('G5: FAIL - ' || SQLERRM);
    END;

    -- --------------------------------------------------------
    -- G6: INSERT enrollment: student 1016, course 110 (500-level, low GPA)
    -- --------------------------------------------------------
    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (
            (SELECT NVL(MAX(enrollment_id), 0) + 1 FROM enrollments),
            1016,
            110
        );
        DBMS_OUTPUT.PUT_LINE('G6: FAIL - Insert succeeded unexpectedly');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_gpa_too_low THEN
                DBMS_OUTPUT.PUT_LINE('G6: PASS - Caught expected error ' || SQLCODE);
            ELSE
                DBMS_OUTPUT.PUT_LINE('G6: FAIL - ' || SQLERRM);
            END IF;
    END;

    -- --------------------------------------------------------
    -- G7: UPDATE student 1049 SET status = 'Suspended'
    -- --------------------------------------------------------
    BEGIN
        UPDATE students
           SET status = 'Suspended'
         WHERE student_id = 1049;

        SELECT COUNT(*)
          INTO v_count
          FROM enrollments
         WHERE student_id = 1049
           AND status = 'Dropped';

        DBMS_OUTPUT.PUT_LINE('G7: PASS - Student 1049 Suspended; Dropped enrollments count = ' || v_count);
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('G7: FAIL - ' || SQLERRM);
    END;

    -- --------------------------------------------------------
    -- G8: INSERT enrollment: student 1049, course 105
    -- --------------------------------------------------------
    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (
            (SELECT NVL(MAX(enrollment_id), 0) + 1 FROM enrollments),
            1049,
            105
        );
        DBMS_OUTPUT.PUT_LINE('G8: FAIL - Insert succeeded unexpectedly');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_student_not_active THEN
                DBMS_OUTPUT.PUT_LINE('G8: PASS - Caught expected error ' || SQLCODE);
            ELSE
                DBMS_OUTPUT.PUT_LINE('G8: FAIL - ' || SQLERRM);
            END IF;
    END;

    -- --------------------------------------------------------
    -- G9: UPDATE course 115 SET max_students = 3
    -- --------------------------------------------------------
    BEGIN
        UPDATE courses
           SET max_students = 3
         WHERE course_id = 115;

        DBMS_OUTPUT.PUT_LINE('G9: PASS - Course 115 max_students set to 3');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('G9: FAIL - ' || SQLERRM);
    END;

    -- --------------------------------------------------------
    -- G10: INSERT enrollment: student 1020, course 115 (course full)
    -- --------------------------------------------------------
    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (
            (SELECT NVL(MAX(enrollment_id), 0) + 1 FROM enrollments),
            1020,
            115
        );
        DBMS_OUTPUT.PUT_LINE('G10: FAIL - Insert succeeded unexpectedly');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_course_full THEN
                DBMS_OUTPUT.PUT_LINE('G10: PASS - Caught expected error ' || SQLCODE);
            ELSE
                DBMS_OUTPUT.PUT_LINE('G10: FAIL - ' || SQLERRM);
            END IF;
    END;

    -- --------------------------------------------------------
    -- G11: UPDATE course 115 SET max_students = 2 (below active count)
    -- --------------------------------------------------------
    BEGIN
        UPDATE courses
           SET max_students = 2
         WHERE course_id = 115;
        DBMS_OUTPUT.PUT_LINE('G11: FAIL - Update succeeded unexpectedly');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_capacity_too_low THEN
                DBMS_OUTPUT.PUT_LINE('G11: PASS - Caught expected error ' || SQLCODE);
            ELSE
                DBMS_OUTPUT.PUT_LINE('G11: FAIL - ' || SQLERRM);
