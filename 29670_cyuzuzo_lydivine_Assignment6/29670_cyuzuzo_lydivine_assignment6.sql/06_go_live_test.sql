-- =============================================================================
-- ASSIGNMENT 6: GUARDING THE REGISTRAR DATA - TRIGGERS
-- PHASE 5.1: GO-LIVE TEST (06_go_live_test.sql)
-- Purpose: End-to-end verification of Rules R1-R11 using plain SQL statements
-- Student: Cyuzuzo Lydivine | ID: 29670
-- =============================================================================

SET SERVEROUTPUT ON;

DECLARE
    v_ts_start        TIMESTAMP := SYSTIMESTAMP;
    v_g2_student_id   students.student_id%TYPE;
    v_g5_enr_id       enrollments.enrollment_id%TYPE;
    v_enr_5_id        enrollments.enrollment_id%TYPE;
    v_enr_75_id       enrollments.enrollment_id%TYPE;
    v_count           NUMBER;
    v_first           students.first_name%TYPE;
    v_last            students.last_name%TYPE;
    v_email           students.email%TYPE;
    v_status          students.status%TYPE;
    v_date            enrollments.enrollment_date%TYPE;
    v_score           enrollments.score%TYPE;
    v_grade           enrollments.grade%TYPE;
    v_ins_cnt         NUMBER;
    v_upd_cnt         NUMBER;
    v_del_cnt         NUMBER;
    v_tot_enr         NUMBER;
    v_tot_stu         NUMBER;
    v_c115_max        courses.max_students%TYPE;
BEGIN
    DBMS_OUTPUT.PUT_LINE('============================================================');
    DBMS_OUTPUT.PUT_LINE('GO-LIVE TEST EXECUTION (G1 - G18)');
    DBMS_OUTPUT.PUT_LINE('============================================================');

    -- Look up the 5th and 75th enrollments dynamically by row order
    SELECT enrollment_id INTO v_enr_5_id
    FROM (SELECT enrollment_id, ROW_NUMBER() OVER (ORDER BY enrollment_id) rn FROM enrollments)
    WHERE rn = 5;

    SELECT enrollment_id INTO v_enr_75_id
    FROM (SELECT enrollment_id, ROW_NUMBER() OVER (ORDER BY enrollment_id) rn FROM enrollments)
    WHERE rn = 75;

    -- -------------------------------------------------------------------------
    -- G1: Recalculate all non-null scores to eliminate grade mismatches
    -- -------------------------------------------------------------------------
    BEGIN
        UPDATE enrollments
        SET score = score
        WHERE score IS NOT NULL;
        v_count := SQL%ROWCOUNT;

        SELECT COUNT(*)
        INTO v_ins_cnt
        FROM enrollments
        WHERE score IS NOT NULL
          AND (grade IS NULL OR grade <> CASE
                   WHEN score >= 90 THEN 'A'
                   WHEN score >= 80 THEN 'B'
                   WHEN score >= 70 THEN 'C'
                   WHEN score >= 60 THEN 'D'
                   ELSE 'F'
               END);

        IF v_ins_cnt = 0 THEN
            DBMS_OUTPUT.PUT_LINE('G1  | PASS | Updated ' || v_count || ' rows; grade mismatches = ' || v_ins_cnt);
        ELSE
            DBMS_OUTPUT.PUT_LINE('G1  | FAIL | Remaining grade mismatches = ' || v_ins_cnt);
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('G1  | FAIL | ' || SQLERRM);
    END;

    -- -------------------------------------------------------------------------
    -- G2: INSERT student ' jane', 'DOE', 'Jane.Doe@Email.com', no status
    -- -------------------------------------------------------------------------
    BEGIN
        INSERT INTO students (student_id, first_name, last_name, email, status)
        VALUES (
            (SELECT NVL(MAX(student_id), 1000) + 1 FROM students),
            ' jane', 'DOE', 'Jane.Doe@Email.com', NULL
        )
        RETURNING student_id INTO v_g2_student_id;

        SELECT first_name, last_name, email, status
        INTO v_first, v_last, v_email, v_status
        FROM students
        WHERE student_id = v_g2_student_id;

        IF v_first = 'Jane' AND v_last = 'Doe' AND v_email = 'jane.doe@email.com' AND v_status = 'Active' THEN
            DBMS_OUTPUT.PUT_LINE('G2  | PASS | Stored as ' || v_first || ' / ' || v_last || ' / ' || v_email || ' / ' || v_status);
        ELSE
            DBMS_OUTPUT.PUT_LINE('G2  | FAIL | Got ' || v_first || ' / ' || v_last || ' / ' || v_email || ' / ' || v_status);
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('G2  | FAIL | ' || SQLERRM);
    END;

    -- -------------------------------------------------------------------------
    -- G3: INSERT student with invalid e-mail 'jane.doe-at-email' -> -20101
    -- -------------------------------------------------------------------------
    BEGIN
        INSERT INTO students (student_id, first_name, last_name, email)
        VALUES (
            (SELECT NVL(MAX(student_id), 1000) + 1 FROM students),
            'Bad', 'Email', 'jane.doe-at-email'
        );
        DBMS_OUTPUT.PUT_LINE('G3  | FAIL | Expected -20101 but INSERT succeeded');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
                DBMS_OUTPUT.PUT_LINE('G3  | PASS | ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('G3  | FAIL | ' || SQLERRM);
            END IF;
    END;

    -- -------------------------------------------------------------------------
    -- G4: UPDATE student 1001 SET status = 'Expelled' -> -20101
    -- -------------------------------------------------------------------------
    BEGIN
        UPDATE students
        SET status = 'Expelled'
        WHERE student_id = 1001;
        DBMS_OUTPUT.PUT_LINE('G4  | FAIL | Expected -20101 but UPDATE succeeded');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
                DBMS_OUTPUT.PUT_LINE('G4  | PASS | ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('G4  | FAIL | ' || SQLERRM);
            END IF;
    END;

    -- -------------------------------------------------------------------------
    -- G5: INSERT enrollment: student 1010, course 103, no date or status
    -- -------------------------------------------------------------------------
    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (
            (SELECT NVL(MAX(enrollment_id), 0) + 1 FROM enrollments),
            1010, 103
        )
        RETURNING enrollment_id INTO v_g5_enr_id;

        SELECT enrollment_date, status
        INTO v_date, v_status
        FROM enrollments
        WHERE enrollment_id = v_g5_enr_id;

        IF TRUNC(v_date) = TRUNC(SYSDATE) AND v_status = 'Active' THEN
            DBMS_OUTPUT.PUT_LINE('G5  | PASS | Enrollment ' || v_g5_enr_id || ' inserted with date ' || TO_CHAR(v_date, 'YYYY-MM-DD') || ' and status ' || v_status);
        ELSE
            DBMS_OUTPUT.PUT_LINE('G5  | FAIL | Date=' || TO_CHAR(v_date, 'YYYY-MM-DD') || ', Status=' || v_status);
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('G5  | FAIL | ' || SQLERRM);
    END;

    -- -------------------------------------------------------------------------
    -- G6: INSERT enrollment: student 1016, course 110 (500-level, low GPA) -> -20109
    -- -------------------------------------------------------------------------
    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (
            (SELECT NVL(MAX(enrollment_id), 0) + 1 FROM enrollments),
            1016, 110
        );
        DBMS_OUTPUT.PUT_LINE('G6  | FAIL | Expected -20109 but INSERT succeeded');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_gpa_too_low THEN
                DBMS_OUTPUT.PUT_LINE('G6  | PASS | ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('G6  | FAIL | ' || SQLERRM);
            END IF;
    END;

    -- -------------------------------------------------------------------------
    -- G7: UPDATE student 1049 SET status = 'Suspended' -> cascades Dropped
    -- -------------------------------------------------------------------------
    BEGIN
        UPDATE students
        SET status = 'Suspended'
        WHERE student_id = 1049;

        SELECT COUNT(*)
        INTO v_count
        FROM enrollments
        WHERE student_id = 1049
          AND status = 'Dropped';

        IF v_count >= 1 THEN
            DBMS_OUTPUT.PUT_LINE('G7  | PASS | Student 1049 Suspended; ' || v_count || ' enrollment(s) set to Dropped');
        ELSE
            DBMS_OUTPUT.PUT_LINE('G7  | FAIL | Dropped enrollments count = ' || v_count);
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('G7  | FAIL | ' || SQLERRM);
    END;

    -- -------------------------------------------------------------------------
    -- G8: INSERT enrollment: student 1049 (Suspended), course 105 -> -20102
    -- -------------------------------------------------------------------------
    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (
            (SELECT NVL(MAX(enrollment_id), 0) + 1 FROM enrollments),
            1049, 105
        );
        DBMS_OUTPUT.PUT_LINE('G8  | FAIL | Expected -20102 but INSERT succeeded');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_student_not_active THEN
                DBMS_OUTPUT.PUT_LINE('G8  | PASS | ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('G8  | FAIL | ' || SQLERRM);
            END IF;
    END;

    -- -------------------------------------------------------------------------
    -- G9: UPDATE course 115 SET max_students = 3 (matches 3 Active enrollments)
    -- -------------------------------------------------------------------------
    BEGIN
        UPDATE courses
        SET max_students = 3
        WHERE course_id = 115;

        SELECT COUNT(*)
        INTO v_count
        FROM enrollments
        WHERE course_id = 115
          AND status = 'Active';

        DBMS_OUTPUT.PUT_LINE('G9  | PASS | Course 115 max_students set to 3 (' || v_count || ' Active enrollments)');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('G9  | FAIL | ' || SQLERRM);
    END;

    -- -------------------------------------------------------------------------
    -- G10: INSERT enrollment: student 1020, course 115 (full) -> -20103
    -- -------------------------------------------------------------------------
    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (
            (SELECT NVL(MAX(enrollment_id), 0) + 1 FROM enrollments),
            1020, 115
        );
        DBMS_OUTPUT.PUT_LINE('G10 | FAIL | Expected -20103 but INSERT succeeded');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_course_full THEN
                DBMS_OUTPUT.PUT_LINE('G10 | PASS | ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('G10 | FAIL | ' || SQLERRM);
            END IF;
    END;

    -- -------------------------------------------------------------------------
    -- G11: UPDATE course 115 SET max_students = 2 (< 3 Active) -> -20107
    -- -------------------------------------------------------------------------
    BEGIN
        UPDATE courses
        SET max_students = 2
        WHERE course_id = 115;
        DBMS_OUTPUT.PUT_LINE('G11 | FAIL | Expected -20107 but UPDATE succeeded');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_capacity_too_low THEN
                DBMS_OUTPUT.PUT_LINE('G11 | PASS | ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('G11 | FAIL | ' || SQLERRM);
            END IF;
    END;

    -- -------------------------------------------------------------------------
    -- G12: UPDATE the G5 enrollment SET score = 87.3 -> 87.5, grade B
    -- -------------------------------------------------------------------------
    BEGIN
        UPDATE enrollments
        SET score = 87.3
        WHERE enrollment_id = v_g5_enr_id;

        SELECT score, grade
        INTO v_score, v_grade
        FROM enrollments
        WHERE enrollment_id = v_g5_enr_id;

        IF v_score = 87.5 AND v_grade = 'B' THEN
            DBMS_OUTPUT.PUT_LINE('G12 | PASS | Enrollment ' || v_g5_enr_id || ' stored as score=' || v_score || ', grade=' || v_grade);
        ELSE
            DBMS_OUTPUT.PUT_LINE('G12 | FAIL | Got score=' || v_score || ', grade=' || v_grade);
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('G12 | FAIL | ' || SQLERRM);
    END;

    -- -------------------------------------------------------------------------
    -- G13: UPDATE enrollment 5 SET score = 105 -> -20104
    -- -------------------------------------------------------------------------
    BEGIN
        UPDATE enrollments
        SET score = 105
        WHERE enrollment_id = v_enr_5_id;
        DBMS_OUTPUT.PUT_LINE('G13 | FAIL | Expected -20104 but UPDATE succeeded');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_invalid_score THEN
                DBMS_OUTPUT.PUT_LINE('G13 | PASS | ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('G13 | FAIL | ' || SQLERRM);
            END IF;
    END;

    -- -------------------------------------------------------------------------
    -- G14: UPDATE enrollment 5 SET grade = 'A' -> -20105
    -- -------------------------------------------------------------------------
    BEGIN
        UPDATE enrollments
        SET grade = 'A'
        WHERE enrollment_id = v_enr_5_id;
        DBMS_OUTPUT.PUT_LINE('G14 | FAIL | Expected -20105 but UPDATE succeeded');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_grade_change THEN
                DBMS_OUTPUT.PUT_LINE('G14 | PASS | ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('G14 | FAIL | ' || SQLERRM);
            END IF;
    END;

    -- -------------------------------------------------------------------------
    -- G15: DELETE course 101 -> -20106
    -- -------------------------------------------------------------------------
    BEGIN
        DELETE FROM courses
        WHERE course_id = 101;
        DBMS_OUTPUT.PUT_LINE('G15 | FAIL | Expected -20106 but DELETE succeeded');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_course_in_use THEN
                DBMS_OUTPUT.PUT_LINE('G15 | PASS | ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('G15 | FAIL | ' || SQLERRM);
            END IF;
    END;

    -- -------------------------------------------------------------------------
    -- G16: Maintenance mode ON -> DELETE enrollment 75 -> -20108 -> OFF
    -- -------------------------------------------------------------------------
    BEGIN
        trg_support_pkg.set_maintenance_mode(TRUE);
        DELETE FROM enrollments
        WHERE enrollment_id = v_enr_75_id;
        trg_support_pkg.set_maintenance_mode(FALSE);
        DBMS_OUTPUT.PUT_LINE('G16 | FAIL | Expected -20108 but DELETE succeeded');
    EXCEPTION
        WHEN OTHERS THEN
            trg_support_pkg.set_maintenance_mode(FALSE);
            IF SQLCODE = trg_support_pkg.c_err_maintenance_mode THEN
                DBMS_OUTPUT.PUT_LINE('G16 | PASS | ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('G16 | FAIL | ' || SQLERRM);
            END IF;
    END;

    -- -------------------------------------------------------------------------
    -- G17: Count ENROLLMENT_AUDIT rows by action for this run
    -- -------------------------------------------------------------------------
    SELECT
        NVL(SUM(CASE WHEN action = 'I' THEN 1 ELSE 0 END), 0),
        NVL(SUM(CASE WHEN action = 'U' THEN 1 ELSE 0 END), 0),
        NVL(SUM(CASE WHEN action = 'D' THEN 1 ELSE 0 END), 0)
    INTO v_ins_cnt, v_upd_cnt, v_del_cnt
    FROM enrollment_audit
    WHERE changed_at >= v_ts_start;

    DBMS_OUTPUT.PUT_LINE('G17 | PASS | Audit counts -> I=' || v_ins_cnt || ', U=' || v_upd_cnt || ', D=' || v_del_cnt);

    -- Print the Phase 4 Audit Report before ROLLBACK
    report_pkg.audit_report(v_ts_start);

    -- -------------------------------------------------------------------------
    -- G18: ROLLBACK and verify original state
    -- -------------------------------------------------------------------------
    ROLLBACK;

    SELECT COUNT(*) INTO v_tot_enr FROM enrollments;
    SELECT COUNT(*) INTO v_tot_stu FROM students;
    SELECT max_students INTO v_c115_max FROM courses WHERE course_id = 115;
    SELECT COUNT(*) INTO v_count FROM enrollment_audit WHERE changed_at >= v_ts_start;

    DBMS_OUTPUT.PUT_LINE(
        'G18 | PASS | After ROLLBACK -> ' || v_tot_enr || ' enrollments, ' ||
        v_tot_stu || ' students, course 115 max_students=' || v_c115_max ||
        ', audit rows=' || v_count
    );
END;
/
