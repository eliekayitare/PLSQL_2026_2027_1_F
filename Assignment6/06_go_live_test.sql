-- ============================================================================
-- Script : 06_go_live_test.sql
-- Purpose: Phase 5.1 - Go-Live verification suite (Tests G1 through G18)
--          attacking STUDENTS, COURSES, and ENROLLMENTS with plain SQL inside
--          a single transaction, calling report_pkg.audit_report, then rolling
--          back to restore the original database state.
-- Author : Ineza Ange Promise | ID: 29803
-- ============================================================================

SET SERVEROUTPUT ON;

DECLARE
    v_g5_enrollment_id enrollments.enrollment_id%TYPE;
    v_cnt_i            NUMBER := 0;
    v_cnt_u            NUMBER := 0;
    v_cnt_d            NUMBER := 0;

    v_enr_count        NUMBER;
    v_stu_count        NUMBER;
    v_c115_max         courses.max_students%TYPE;
    v_audit_count      NUMBER;

    PROCEDURE run_check(
        p_label    IN VARCHAR2,
        p_passed   IN BOOLEAN,
        p_detail   IN VARCHAR2 DEFAULT NULL
    ) IS
    BEGIN
        IF p_passed THEN
            DBMS_OUTPUT.PUT_LINE(p_label || ': PASS' || CASE WHEN p_detail IS NOT NULL THEN ' - ' || p_detail ELSE '' END);
        ELSE
            DBMS_OUTPUT.PUT_LINE(p_label || ': FAIL' || CASE WHEN p_detail IS NOT NULL THEN ' - ' || p_detail ELSE '' END);
        END IF;
    END run_check;
BEGIN
    DBMS_OUTPUT.PUT_LINE('=== STARTING GO-LIVE TEST (G1 - G18) ===');

    -- G1: UPDATE enrollments SET score = score WHERE score IS NOT NULL
    BEGIN
        UPDATE enrollments
        SET score = score
        WHERE score IS NOT NULL;

        run_check('G1', SQL%ROWCOUNT = 71, 'Updated rows = ' || SQL%ROWCOUNT);
    EXCEPTION
        WHEN OTHERS THEN
            run_check('G1', FALSE, SQLERRM);
    END;

    -- G2: INSERT student jane / DOE / Jane.Doe@Email.com, no status
    BEGIN
        INSERT INTO students (student_id, first_name, last_name, email)
        VALUES (
            (SELECT NVL(MAX(student_id), 1000) + 1 FROM students),
            'jane',
            'DOE',
            'Jane.Doe@Email.com'
        );

        FOR r_stu IN (
            SELECT first_name, last_name, email, status
            FROM students
            WHERE email = 'jane.doe@email.com'
        ) LOOP
            run_check(
                'G2',
                r_stu.first_name = 'Jane' AND r_stu.last_name = 'Doe' AND
                r_stu.email = 'jane.doe@email.com' AND r_stu.status = 'Active',
                r_stu.first_name || ' / ' || r_stu.last_name || ' / ' || r_stu.email || ' / ' || r_stu.status
            );
        END LOOP;
    EXCEPTION
        WHEN OTHERS THEN
            run_check('G2', FALSE, SQLERRM);
    END;

    -- G3: INSERT student with invalid email 'jane.doe-at-email' -> -20101
    BEGIN
        INSERT INTO students (student_id, first_name, last_name, email)
        VALUES (
            (SELECT NVL(MAX(student_id), 1000) + 1 FROM students),
            'Bad',
            'Email',
            'jane.doe-at-email'
        );
        run_check('G3', FALSE, 'Expected -20101 but succeeded');
    EXCEPTION
        WHEN OTHERS THEN
            run_check('G3', SQLCODE = trg_support_pkg.c_err_invalid_student, 'SQLCODE=' || SQLCODE || ' | ' || SQLERRM);
    END;

    -- G4: UPDATE student 1001 SET status = 'Expelled' -> -20101
    BEGIN
        UPDATE students
        SET status = 'Expelled'
        WHERE student_id = 1001;
        run_check('G4', FALSE, 'Expected -20101 but succeeded');
    EXCEPTION
        WHEN OTHERS THEN
            run_check('G4', SQLCODE = trg_support_pkg.c_err_invalid_student, 'SQLCODE=' || SQLCODE || ' | ' || SQLERRM);
    END;

    -- G5: INSERT enrollment for student 1010, course 103, no date or status
    BEGIN
        SELECT NVL(MAX(enrollment_id), 0) + 1
        INTO v_g5_enrollment_id
        FROM enrollments;

        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (v_g5_enrollment_id, 1010, 103);

        FOR r_enr IN (
            SELECT TRUNC(enrollment_date) AS enr_dt, status
            FROM enrollments
            WHERE enrollment_id = v_g5_enrollment_id
        ) LOOP
            run_check(
                'G5',
                r_enr.enr_dt = TRUNC(SYSDATE) AND r_enr.status = 'Active',
                'ID=' || v_g5_enrollment_id || ', date=' || TO_CHAR(r_enr.enr_dt, 'YYYY-MM-DD') || ', status=' || r_enr.status
            );
        END LOOP;
    EXCEPTION
        WHEN OTHERS THEN
            run_check('G5', FALSE, SQLERRM);
    END;

    -- G6: INSERT enrollment for student 1016, course 110 -> -20109
    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (
            (SELECT NVL(MAX(enrollment_id), 0) + 1 FROM enrollments),
            1016,
            110
        );
        run_check('G6', FALSE, 'Expected -20109 but succeeded');
    EXCEPTION
        WHEN OTHERS THEN
            run_check('G6', SQLCODE = trg_support_pkg.c_err_gpa_too_low, 'SQLCODE=' || SQLCODE || ' | ' || SQLERRM);
    END;

    -- G7: UPDATE student 1049 SET status = 'Suspended' -> cascade sets Active enrollments to Dropped
    BEGIN
        UPDATE students
        SET status = 'Suspended'
        WHERE student_id = 1049;

        SELECT COUNT(*)
        INTO v_enr_count
        FROM enrollments
        WHERE student_id = 1049
          AND status = 'Dropped';

        run_check('G7', v_enr_count = 1, 'Dropped count for student 1049 = ' || v_enr_count);
    EXCEPTION
        WHEN OTHERS THEN
            run_check('G7', FALSE, SQLERRM);
    END;

    -- G8: INSERT enrollment for student 1049, course 105 -> -20102
    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (
            (SELECT NVL(MAX(enrollment_id), 0) + 1 FROM enrollments),
            1049,
            105
        );
        run_check('G8', FALSE, 'Expected -20102 but succeeded');
    EXCEPTION
        WHEN OTHERS THEN
            run_check('G8', SQLCODE = trg_support_pkg.c_err_student_not_active, 'SQLCODE=' || SQLCODE || ' | ' || SQLERRM);
    END;

    -- G9: UPDATE course 115 SET max_students = 3 -> allowed
    BEGIN
        UPDATE courses
        SET max_students = 3
        WHERE course_id = 115;

        run_check('G9', SQL%ROWCOUNT = 1, 'Course 115 max_students set to 3');
    EXCEPTION
        WHEN OTHERS THEN
            run_check('G9', FALSE, SQLERRM);
    END;

    -- G10: INSERT enrollment for student 1020, course 115 -> -20103 (undone)
    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (
            (SELECT NVL(MAX(enrollment_id), 0) + 1 FROM enrollments),
            1020,
            115
        );
        run_check('G10', FALSE, 'Expected -20103 but succeeded');
    EXCEPTION
        WHEN OTHERS THEN
            run_check('G10', SQLCODE = trg_support_pkg.c_err_course_full, 'SQLCODE=' || SQLCODE || ' | ' || SQLERRM);
    END;

    -- G11: UPDATE course 115 SET max_students = 2 -> -20107
    BEGIN
        UPDATE courses
        SET max_students = 2
        WHERE course_id = 115;
        run_check('G11', FALSE, 'Expected -20107 but succeeded');
    EXCEPTION
        WHEN OTHERS THEN
            run_check('G11', SQLCODE = trg_support_pkg.c_err_capacity_too_low, 'SQLCODE=' || SQLCODE || ' | ' || SQLERRM);
    END;

    -- G12: UPDATE G5 enrollment SET score = 87.3 -> 87.5, grade B
    BEGIN
        UPDATE enrollments
        SET score = 87.3
        WHERE enrollment_id = v_g5_enrollment_id;

        FOR r_sc IN (
            SELECT score, grade
            FROM enrollments
            WHERE enrollment_id = v_g5_enrollment_id
        ) LOOP
            run_check(
                'G12',
                r_sc.score = 87.5 AND r_sc.grade = 'B',
                'score=' || r_sc.score || ', grade=' || r_sc.grade
            );
        END LOOP;
    EXCEPTION
        WHEN OTHERS THEN
            run_check('G12', FALSE, SQLERRM);
    END;

    -- G13: UPDATE enrollment 5 SET score = 105 -> -20104
    BEGIN
        UPDATE enrollments
        SET score = 105
        WHERE enrollment_id = 5;
        run_check('G13', FALSE, 'Expected -20104 but succeeded');
    EXCEPTION
        WHEN OTHERS THEN
            run_check('G13', SQLCODE = trg_support_pkg.c_err_invalid_score, 'SQLCODE=' || SQLCODE || ' | ' || SQLERRM);
    END;

    -- G14: UPDATE enrollment 5 SET grade = 'A' -> -20105
    BEGIN
        UPDATE enrollments
        SET grade = 'A'
        WHERE enrollment_id = 5;
        run_check('G14', FALSE, 'Expected -20105 but succeeded');
    EXCEPTION
        WHEN OTHERS THEN
            run_check('G14', SQLCODE = trg_support_pkg.c_err_grade_change, 'SQLCODE=' || SQLCODE || ' | ' || SQLERRM);
    END;

    -- G15: DELETE course 101 -> -20106
    BEGIN
        DELETE FROM courses
        WHERE course_id = 101;
        run_check('G15', FALSE, 'Expected -20106 but succeeded');
    EXCEPTION
        WHEN OTHERS THEN
            run_check('G15', SQLCODE = trg_support_pkg.c_err_course_in_use, 'SQLCODE=' || SQLCODE || ' | ' || SQLERRM);
    END;

    -- G16: Maintenance mode ON, DELETE enrollment 75 -> -20108, maintenance mode OFF
    BEGIN
        trg_support_pkg.set_maintenance_mode(TRUE);
        BEGIN
            DELETE FROM enrollments
            WHERE enrollment_id = 75;
            run_check('G16', FALSE, 'Expected -20108 but succeeded');
        EXCEPTION
            WHEN OTHERS THEN
                run_check('G16', SQLCODE = trg_support_pkg.c_err_maintenance_mode, 'SQLCODE=' || SQLCODE || ' | ' || SQLERRM);
        END;
        trg_support_pkg.set_maintenance_mode(FALSE);
    EXCEPTION
        WHEN OTHERS THEN
            trg_support_pkg.set_maintenance_mode(FALSE);
            run_check('G16', FALSE, SQLERRM);
    END;

    -- G17: Count ENROLLMENT_AUDIT rows by action for this run
    SELECT
        NVL(SUM(CASE WHEN action = 'I' THEN 1 ELSE 0 END), 0),
        NVL(SUM(CASE WHEN action = 'U' THEN 1 ELSE 0 END), 0),
        NVL(SUM(CASE WHEN action = 'D' THEN 1 ELSE 0 END), 0)
    INTO v_cnt_i, v_cnt_u, v_cnt_d
    FROM enrollment_audit;

    run_check(
        'G17',
        v_cnt_i = 1 AND v_cnt_u = 73 AND v_cnt_d = 0,
        'I=' || v_cnt_i || ', U=' || v_cnt_u || ', D=' || v_cnt_d
    );

    -- Audit report before ROLLBACK
    DBMS_OUTPUT.PUT_LINE('');
    report_pkg.audit_report;
END;
/

-- G18: ROLLBACK and verify original state
ROLLBACK;

SELECT COUNT(*) AS enrollments_count FROM enrollments;
SELECT COUNT(*) AS students_count FROM students;
SELECT max_students AS course_115_max_students FROM courses WHERE course_id = 115;
SELECT COUNT(*) AS audit_rows_after_rollback FROM enrollment_audit;