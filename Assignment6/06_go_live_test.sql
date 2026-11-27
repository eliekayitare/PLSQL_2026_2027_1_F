-- ============================================================
-- Project : INSY 8311 - Assignment 6: Triggers
-- File    : 06_go_live_test.sql
-- Phase   : 5 - Go-Live test (G1 to G18)
-- Author  : Munana Leslie | ID: 29638
-- Run as  : lecturer, connected to XEPDB1
-- Note    : the tests use plain INSERT, UPDATE and DELETE statements
--           (not the registrar_pkg procedures) to prove that the
--           rules hold even when someone bypasses the module. All
--           changes are one transaction that ends in ROLLBACK, so the
--           script can be run again and again. A test that expects an
--           error has a WHEN OTHERS handler that compares SQLCODE with
--           the matching constant and prints PASS, otherwise FAIL.
-- ============================================================
SET SERVEROUTPUT ON SIZE UNLIMITED

DECLARE
    v_start         TIMESTAMP := SYSTIMESTAMP;
    v_pass          NUMBER := 0;
    v_fail          NUMBER := 0;

    -- the state of the data before the test (checked again after ROLLBACK)
    v_enr_before    NUMBER;
    v_stu_before    NUMBER;
    v_cap_before    courses.max_students%TYPE;
    v_audit_before  NUMBER;

    v_graded        NUMBER;
    v_rows          NUMBER;
    v_count         NUMBER;
    v_count2        NUMBER;
    v_g5_id         enrollments.enrollment_id%TYPE;
    v_date          enrollments.enrollment_date%TYPE;
    v_estatus       enrollments.status%TYPE;
    v_score         enrollments.score%TYPE;
    v_grade         enrollments.grade%TYPE;
    v_first         students.first_name%TYPE;
    v_last          students.last_name%TYPE;
    v_email         students.email%TYPE;
    v_status        students.status%TYPE;
    v_ins           NUMBER;
    v_upd           NUMBER;
    v_del           NUMBER;

    PROCEDURE report_pass (p_test IN VARCHAR2, p_text IN VARCHAR2) IS
    BEGIN
        v_pass := v_pass + 1;
        DBMS_OUTPUT.PUT_LINE(RPAD(p_test, 4) || '| PASS: ' || p_text);
    END report_pass;

    PROCEDURE report_fail (p_test IN VARCHAR2, p_text IN VARCHAR2) IS
    BEGIN
        v_fail := v_fail + 1;
        DBMS_OUTPUT.PUT_LINE(RPAD(p_test, 4) || '| FAIL: ' || p_text);
    END report_fail;

    -- the Phase 0 grade-mismatch query, as a count
    FUNCTION mismatch_count RETURN NUMBER
    IS
        v_total NUMBER;
    BEGIN
        SELECT COUNT(*)
        INTO   v_total
        FROM   enrollments e
        WHERE  e.score IS NOT NULL
        AND   (e.grade IS NULL
               OR e.grade <> CASE
                                 WHEN e.score >= 90 THEN 'A'
                                 WHEN e.score >= 80 THEN 'B'
                                 WHEN e.score >= 70 THEN 'C'
                                 WHEN e.score >= 60 THEN 'D'
                                 ELSE 'F'
                             END);
        RETURN v_total;
    END mismatch_count;
BEGIN
    SELECT COUNT(*) INTO v_enr_before   FROM enrollments;
    SELECT COUNT(*) INTO v_stu_before   FROM students;
    SELECT max_students INTO v_cap_before FROM courses WHERE course_id = 115;
    SELECT COUNT(*) INTO v_audit_before FROM enrollment_audit;

    DBMS_OUTPUT.PUT_LINE('===== GO-LIVE TEST =====');
    DBMS_OUTPUT.PUT_LINE('At start: ' || v_enr_before || ' enrollments, ' || v_stu_before
                         || ' students, course 115 has ' || v_cap_before
                         || ' seats, ' || v_audit_before || ' audit rows');

    -- --------------------------------------------------------
    -- G1: UPDATE every graded enrollment, nothing else changed
    -- --------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE('--- G1 to G4: students and scores');
    BEGIN
        SELECT COUNT(*) INTO v_graded FROM enrollments WHERE score IS NOT NULL;
        v_count := mismatch_count;

        UPDATE enrollments SET score = score WHERE score IS NOT NULL;
        v_rows := SQL%ROWCOUNT;
        v_count2 := mismatch_count;

        IF v_rows = v_graded AND v_count2 = 0 THEN
            report_pass('G1', v_rows || ' rows updated; grade mismatches before: ' || v_count
                              || ', now: ' || v_count2);
        ELSE
            report_fail('G1', v_rows || ' rows updated (graded: ' || v_graded
                              || '); mismatches now: ' || v_count2);
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            report_fail('G1', SQLERRM);
    END;

    -- --------------------------------------------------------
    -- G2: a messy student is cleaned up
    -- --------------------------------------------------------
    BEGIN
        INSERT INTO students (student_id, first_name, last_name, email)
        VALUES (student_seq.NEXTVAL, ' jane ', ' DOE', 'Jane.Doe@Email.com');

        SELECT first_name, last_name, email, status
        INTO   v_first, v_last, v_email, v_status
        FROM   students
        WHERE  email = 'jane.doe@email.com';

        IF v_first = 'Jane' AND v_last = 'Doe' AND v_email = 'jane.doe@email.com'
           AND v_status = reg_constants_pkg.c_student_active THEN
            report_pass('G2', 'Stored as ' || v_first || ' / ' || v_last || ' / '
                              || v_email || ' / ' || v_status);
        ELSE
            report_fail('G2', 'Stored as ' || v_first || ' / ' || v_last || ' / '
                              || v_email || ' / ' || v_status);
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            report_fail('G2', SQLERRM);
    END;

    -- --------------------------------------------------------
    -- G3: invalid e-mail
    -- --------------------------------------------------------
    BEGIN
        INSERT INTO students (student_id, first_name, last_name, email)
        VALUES (student_seq.NEXTVAL, 'Test', 'User', 'jane.doe-at-email');

        report_fail('G3', 'no error was raised');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
                report_pass('G3', SQLERRM);
            ELSE
                report_fail('G3', SQLERRM);
            END IF;
    END;

    -- --------------------------------------------------------
    -- G4: invalid status
    -- --------------------------------------------------------
    BEGIN
        UPDATE students SET status = 'Expelled' WHERE student_id = 1001;

        report_fail('G4', 'no error was raised');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
                report_pass('G4', SQLERRM);
            ELSE
                report_fail('G4', SQLERRM);
            END IF;
    END;

    -- --------------------------------------------------------
    -- G5: enrollment without date and status
    -- --------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE('--- G5 to G11: enrollments and courses');
    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (enrollment_seq.NEXTVAL, 1010, 103)
        RETURNING enrollment_id INTO v_g5_id;

        SELECT enrollment_date, status
        INTO   v_date, v_estatus
        FROM   enrollments
        WHERE  enrollment_id = v_g5_id;

        IF TRUNC(v_date) = TRUNC(SYSDATE)
           AND v_estatus = reg_constants_pkg.c_enrollment_active THEN
            report_pass('G5', 'Inserted (enrollment ' || v_g5_id || ') with date '
                              || TO_CHAR(v_date, 'YYYY-MM-DD') || ' and status ' || v_estatus);
        ELSE
            report_fail('G5', 'date ' || TO_CHAR(v_date, 'YYYY-MM-DD') || ', status ' || v_estatus);
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            report_fail('G5', SQLERRM);
    END;

    -- --------------------------------------------------------
    -- G6: GPA too low for a 500-level course
    -- --------------------------------------------------------
    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (enrollment_seq.NEXTVAL, 1016, 110);

        report_fail('G6', 'no error was raised');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_gpa_too_low THEN
                report_pass('G6', SQLERRM);
            ELSE
                report_fail('G6', SQLERRM);
            END IF;
    END;

    -- --------------------------------------------------------
    -- G7: a student stops being Active: the enrollments are dropped
    -- --------------------------------------------------------
    BEGIN
        SELECT COUNT(*)
        INTO   v_count
        FROM   enrollments
        WHERE  student_id = 1049
        AND    status     = reg_constants_pkg.c_enrollment_active;

        UPDATE students SET status = 'Suspended' WHERE student_id = 1049;

        SELECT COUNT(*)
        INTO   v_count2
        FROM   enrollments
        WHERE  student_id = 1049
        AND    status     = trg_support_pkg.c_enrollment_dropped;

        IF v_count > 0 AND v_count2 = v_count THEN
            report_pass('G7', v_count2 || ' enrollment(s) set to Dropped');
        ELSE
            report_fail('G7', v_count2 || ' dropped (Active before: ' || v_count || ')');
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            report_fail('G7', SQLERRM);
    END;

    -- --------------------------------------------------------
    -- G8: a student who is not Active cannot be enrolled
    -- --------------------------------------------------------
    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (enrollment_seq.NEXTVAL, 1049, 105);

        report_fail('G8', 'no error was raised');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_student_not_active THEN
                report_pass('G8', SQLERRM);
            ELSE
                report_fail('G8', SQLERRM);
            END IF;
    END;

    -- --------------------------------------------------------
    -- G9: capacity equal to the Active enrollments is allowed
    -- --------------------------------------------------------
    BEGIN
        UPDATE courses SET max_students = 3 WHERE course_id = 115;

        SELECT COUNT(*)
        INTO   v_count
        FROM   enrollments
        WHERE  course_id = 115
        AND    status    = reg_constants_pkg.c_enrollment_active;

        report_pass('G9', 'Allowed (' || v_count || ' Active enrollments)');
    EXCEPTION
        WHEN OTHERS THEN
            report_fail('G9', SQLERRM);
    END;

    -- --------------------------------------------------------
    -- G10: the course is full, the insert is undone
    -- --------------------------------------------------------
    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (enrollment_seq.NEXTVAL, 1020, 115);

        report_fail('G10', 'no error was raised');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_course_full THEN
                SELECT COUNT(*)
                INTO   v_count
                FROM   enrollments
                WHERE  student_id = 1020
                AND    course_id  = 115;

                IF v_count = 0 THEN
                    report_pass('G10', SQLERRM || ' (insert undone)');
                ELSE
                    report_fail('G10', 'the insert was not undone');
                END IF;
            ELSE
                report_fail('G10', SQLERRM);
            END IF;
    END;

    -- --------------------------------------------------------
    -- G11: capacity below the Active enrollments
    -- --------------------------------------------------------
    BEGIN
        UPDATE courses SET max_students = 2 WHERE course_id = 115;

        report_fail('G11', 'no error was raised');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_capacity_too_low THEN
                report_pass('G11', SQLERRM);
            ELSE
                report_fail('G11', SQLERRM);
            END IF;
    END;

    -- --------------------------------------------------------
    -- G12: the score is rounded and the grade follows
    -- --------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE('--- G12 to G16: scores, grades and protection');
    BEGIN
        UPDATE enrollments SET score = 87.3 WHERE enrollment_id = v_g5_id;

        SELECT score, grade
        INTO   v_score, v_grade
        FROM   enrollments
        WHERE  enrollment_id = v_g5_id;

        IF v_score = 87.5 AND v_grade = reg_constants_pkg.c_letter_b THEN
            report_pass('G12', 'Stored as ' || v_score || ', grade ' || v_grade);
        ELSE
            report_fail('G12', 'Stored as ' || v_score || ', grade ' || v_grade);
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            report_fail('G12', SQLERRM);
    END;

    -- --------------------------------------------------------
    -- G13: invalid score
    -- --------------------------------------------------------
    BEGIN
        UPDATE enrollments SET score = 105 WHERE enrollment_id = 5;

        report_fail('G13', 'no error was raised');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_invalid_score THEN
                report_pass('G13', SQLERRM);
            ELSE
                report_fail('G13', SQLERRM);
            END IF;
    END;

    -- --------------------------------------------------------
    -- G14: the grade cannot be changed on its own
    -- --------------------------------------------------------
    BEGIN
        UPDATE enrollments SET grade = 'A' WHERE enrollment_id = 5;

        report_fail('G14', 'no error was raised');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_grade_change THEN
                report_pass('G14', SQLERRM);
            ELSE
                report_fail('G14', SQLERRM);
            END IF;
    END;

    -- --------------------------------------------------------
    -- G15: a course that is in use cannot be deleted
    -- --------------------------------------------------------
    BEGIN
        DELETE FROM courses WHERE course_id = 101;

        report_fail('G15', 'no error was raised');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_course_in_use THEN
                report_pass('G15', SQLERRM);
            ELSE
                report_fail('G15', SQLERRM);
            END IF;
    END;

    -- --------------------------------------------------------
    -- G16: maintenance mode on, then off again
    -- --------------------------------------------------------
    trg_support_pkg.set_maintenance_mode(TRUE);
    BEGIN
        DELETE FROM enrollments WHERE enrollment_id = 75;

        report_fail('G16', 'no error was raised');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_maintenance_mode THEN
                report_pass('G16', SQLERRM);
            ELSE
                report_fail('G16', SQLERRM);
            END IF;
    END;
    trg_support_pkg.set_maintenance_mode(FALSE);

    -- --------------------------------------------------------
    -- G17: the audit rows of this run, by action
    -- --------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE('--- G17: audit rows of this run');
    BEGIN
        SELECT NVL(SUM(CASE WHEN action = 'I' THEN 1 END), 0),
               NVL(SUM(CASE WHEN action = 'U' THEN 1 END), 0),
               NVL(SUM(CASE WHEN action = 'D' THEN 1 END), 0)
        INTO   v_ins, v_upd, v_del
        FROM   enrollment_audit
        WHERE  changed_at >= v_start;

        IF v_ins = 1 AND v_upd = 73 AND v_del = 0 THEN
            report_pass('G17', 'I = ' || v_ins || ', U = ' || v_upd || ', D = ' || v_del);
        ELSE
            report_fail('G17', 'I = ' || v_ins || ', U = ' || v_upd || ', D = ' || v_del);
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            report_fail('G17', SQLERRM);
    END;

    -- --------------------------------------------------------
    -- The audit report, called before the end of the test
    -- --------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE('--- report_pkg.audit_report');
    report_pkg.audit_report(v_start);

    -- --------------------------------------------------------
    -- G18: ROLLBACK, then prove with SQL that the data is back
    -- --------------------------------------------------------
    ROLLBACK;
    DBMS_OUTPUT.PUT_LINE('--- ROLLBACK done');

    BEGIN
        SELECT COUNT(*) INTO v_count FROM enrollments;
        SELECT COUNT(*) INTO v_rows  FROM students;
        SELECT max_students INTO v_score FROM courses WHERE course_id = 115;
        SELECT COUNT(*) INTO v_count2 FROM enrollment_audit WHERE changed_at >= v_start;

        IF v_count = v_enr_before AND v_rows = v_stu_before
           AND v_score = v_cap_before AND v_count2 = 0 THEN
            report_pass('G18', v_count || ' enrollments, ' || v_rows || ' students, course 115 back to '
                               || v_score || ' seats, ' || v_count2 || ' audit rows from the test');
        ELSE
            report_fail('G18', v_count || ' enrollments, ' || v_rows || ' students, course 115 has '
                               || v_score || ' seats, ' || v_count2 || ' audit rows from the test');
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            report_fail('G18', SQLERRM);
    END;

    DBMS_OUTPUT.PUT_LINE('===== RESULT: ' || v_pass || ' PASS, ' || v_fail || ' FAIL =====');
END;
/
