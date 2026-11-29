SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 220
SET PAGESIZE 60

SELECT (SELECT COUNT(*) FROM enrollments)       AS enrollments_before,
       (SELECT COUNT(*) FROM students)          AS students_before,
       (SELECT max_students FROM courses WHERE course_id = 115) AS seats_course_115,
       (SELECT COUNT(*) FROM enrollment_audit)  AS audit_rows_before
FROM   dual;

DECLARE
    v_rows       PLS_INTEGER;
    v_expected   PLS_INTEGER;
    v_mismatch   PLS_INTEGER;
    v_student    students.student_id%TYPE;
    v_first      students.first_name%TYPE;
    v_last       students.last_name%TYPE;
    v_email      students.email%TYPE;
    v_status     students.status%TYPE;
    v_g5         enrollments.enrollment_id%TYPE;
    v_date       enrollments.enrollment_date%TYPE;
    v_score      enrollments.score%TYPE;
    v_grade      enrollments.grade%TYPE;
    v_count      PLS_INTEGER;
    v_i          PLS_INTEGER;
    v_u          PLS_INTEGER;
    v_d          PLS_INTEGER;

    PROCEDURE print_result (p_test IN VARCHAR2, p_expected IN VARCHAR2,
                    p_actual IN VARCHAR2, p_pass IN BOOLEAN) IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE(RPAD(p_test, 4) || ' | expected: ' || RPAD(p_expected, 34)
                             || ' | actual: ' || p_actual
                             || ' | ' || CASE WHEN p_pass THEN 'PASS' ELSE 'FAIL' END);
    END print_result;
BEGIN
    BEGIN
        SELECT COUNT(*) INTO v_expected FROM enrollments WHERE score IS NOT NULL;

        UPDATE enrollments SET score = score WHERE score IS NOT NULL;
        v_rows := SQL%ROWCOUNT;

        SELECT COUNT(*) INTO v_mismatch
        FROM  (SELECT e.grade AS stored_grade,
                      CASE WHEN e.score >= 90 THEN 'A'
                           WHEN e.score >= 80 THEN 'B'
                           WHEN e.score >= 70 THEN 'C'
                           WHEN e.score >= 60 THEN 'D'
                           ELSE 'F'
                      END AS correct_grade
               FROM   enrollments e
               WHERE  e.score IS NOT NULL)
        WHERE  NVL(stored_grade, '-') <> correct_grade;

        print_result('G1', v_expected || ' rows updated, 0 mismatches',
             v_rows || ' rows updated, ' || v_mismatch || ' mismatches',
             v_rows = v_expected AND v_mismatch = 0);
    EXCEPTION
        WHEN OTHERS THEN print_result('G1', 'rows updated', SQLERRM, FALSE);
    END;

    BEGIN
        SELECT MAX(student_id) + 1 INTO v_student FROM students;
        INSERT INTO students (student_id, first_name, last_name, email)
        VALUES (v_student, ' jane ', ' DOE', 'Jane.Doe@Email.com');

        SELECT first_name, last_name, email, status
        INTO   v_first, v_last, v_email, v_status
        FROM   students
        WHERE  student_id = v_student;

        print_result('G2', 'Jane / Doe / jane.doe@email.com / Active',
             v_first || ' / ' || v_last || ' / ' || v_email || ' / ' || v_status,
             v_first = 'Jane' AND v_last = 'Doe'
             AND v_email = 'jane.doe@email.com' AND v_status = 'Active');
    EXCEPTION
        WHEN OTHERS THEN print_result('G2', 'student stored clean', SQLERRM, FALSE);
    END;

    BEGIN
        SELECT MAX(student_id) + 1 INTO v_student FROM students;
        INSERT INTO students (student_id, first_name, last_name, email)
        VALUES (v_student, 'Jane', 'Doe', 'jane.doe-at-email');
        print_result('G3', '-20101 (invalid student)', 'no error', FALSE);
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
                print_result('G3', '-20101 (invalid student)', SQLERRM, TRUE);
            ELSE
                print_result('G3', '-20101 (invalid student)', SQLERRM, FALSE);
            END IF;
    END;

    BEGIN
        UPDATE students SET status = 'Expelled' WHERE student_id = 1001;
        print_result('G4', '-20101 (invalid student)', 'no error', FALSE);
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
                print_result('G4', '-20101 (invalid student)', SQLERRM, TRUE);
            ELSE
                print_result('G4', '-20101 (invalid student)', SQLERRM, FALSE);
            END IF;
    END;

    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (enrollment_seq.NEXTVAL, 1010, 103)
        RETURNING enrollment_id INTO v_g5;

        SELECT enrollment_date, status INTO v_date, v_status
        FROM   enrollments WHERE enrollment_id = v_g5;

        print_result('G5', 'today''s date, status Active',
             TO_CHAR(v_date, 'YYYY-MM-DD') || ', status ' || v_status,
             TRUNC(v_date) = TRUNC(SYSDATE) AND v_status = 'Active');
    EXCEPTION
        WHEN OTHERS THEN print_result('G5', 'inserted with defaults', SQLERRM, FALSE);
    END;

    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (enrollment_seq.NEXTVAL, 1016, 110);
        print_result('G6', '-20109 (GPA too low)', 'no error', FALSE);
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_gpa_too_low THEN
                print_result('G6', '-20109 (GPA too low)', SQLERRM, TRUE);
            ELSE
                print_result('G6', '-20109 (GPA too low)', SQLERRM, FALSE);
            END IF;
    END;

    BEGIN
        UPDATE students SET status = 'Suspended' WHERE student_id = 1049;

        SELECT COUNT(*) INTO v_count
        FROM   enrollments
        WHERE  student_id = 1049 AND status = 'Dropped';

        print_result('G7', '1 enrollment set to Dropped',
             v_count || ' enrollment(s) Dropped', v_count = 1);
    EXCEPTION
        WHEN OTHERS THEN print_result('G7', '1 enrollment set to Dropped', SQLERRM, FALSE);
    END;

    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (enrollment_seq.NEXTVAL, 1049, 105);
        print_result('G8', '-20102 (student not active)', 'no error', FALSE);
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_student_not_active THEN
                print_result('G8', '-20102 (student not active)', SQLERRM, TRUE);
            ELSE
                print_result('G8', '-20102 (student not active)', SQLERRM, FALSE);
            END IF;
    END;

    BEGIN
        UPDATE courses SET max_students = 3 WHERE course_id = 115;
        print_result('G9', 'allowed (3 Active enrollments)',
             SQL%ROWCOUNT || ' course updated', SQL%ROWCOUNT = 1);
    EXCEPTION
        WHEN OTHERS THEN print_result('G9', 'allowed', SQLERRM, FALSE);
    END;

    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (enrollment_seq.NEXTVAL, 1020, 115);
        print_result('G10', '-20103 (course full)', 'no error', FALSE);
    EXCEPTION
        WHEN OTHERS THEN
            SELECT COUNT(*) INTO v_count
            FROM   enrollments
            WHERE  student_id = 1020 AND course_id = 115;
            IF SQLCODE = trg_support_pkg.c_err_course_full AND v_count = 0 THEN
                print_result('G10', '-20103, insert undone', SQLERRM, TRUE);
            ELSE
                print_result('G10', '-20103, insert undone', SQLERRM || ' (rows left: ' || v_count || ')', FALSE);
            END IF;
    END;

    BEGIN
        UPDATE courses SET max_students = 2 WHERE course_id = 115;
        print_result('G11', '-20107 (capacity too low)', 'no error', FALSE);
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_capacity_too_low THEN
                print_result('G11', '-20107 (capacity too low)', SQLERRM, TRUE);
            ELSE
                print_result('G11', '-20107 (capacity too low)', SQLERRM, FALSE);
            END IF;
    END;

    BEGIN
        UPDATE enrollments SET score = 87.3 WHERE enrollment_id = v_g5;

        SELECT score, grade INTO v_score, v_grade
        FROM   enrollments WHERE enrollment_id = v_g5;

        print_result('G12', 'stored as 87.5, grade B',
             'stored as ' || v_score || ', grade ' || v_grade,
             v_score = 87.5 AND v_grade = 'B');
    EXCEPTION
        WHEN OTHERS THEN print_result('G12', 'stored as 87.5, grade B', SQLERRM, FALSE);
    END;

    BEGIN
        UPDATE enrollments SET score = 105 WHERE enrollment_id = 5;
        print_result('G13', '-20104 (invalid score)', 'no error', FALSE);
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_invalid_score THEN
                print_result('G13', '-20104 (invalid score)', SQLERRM, TRUE);
            ELSE
                print_result('G13', '-20104 (invalid score)', SQLERRM, FALSE);
            END IF;
    END;

    BEGIN
        UPDATE enrollments SET grade = 'A' WHERE enrollment_id = 5;
        print_result('G14', '-20105 (grade change)', 'no error', FALSE);
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_grade_change THEN
                print_result('G14', '-20105 (grade change)', SQLERRM, TRUE);
            ELSE
                print_result('G14', '-20105 (grade change)', SQLERRM, FALSE);
            END IF;
    END;

    BEGIN
        DELETE FROM courses WHERE course_id = 101;
        print_result('G15', '-20106 (course in use)', 'no error', FALSE);
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_course_in_use THEN
                print_result('G15', '-20106 (course in use)', SQLERRM, TRUE);
            ELSE
                print_result('G15', '-20106 (course in use)', SQLERRM, FALSE);
            END IF;
    END;

    BEGIN
        trg_support_pkg.set_maintenance_mode(TRUE);
        DELETE FROM enrollments WHERE enrollment_id = 75;
        trg_support_pkg.set_maintenance_mode(FALSE);
        print_result('G16', '-20108 (maintenance mode)', 'no error', FALSE);
    EXCEPTION
        WHEN OTHERS THEN
            trg_support_pkg.set_maintenance_mode(FALSE);
            IF SQLCODE = trg_support_pkg.c_err_maintenance_mode THEN
                print_result('G16', '-20108 (maintenance mode)', SQLERRM, TRUE);
            ELSE
                print_result('G16', '-20108 (maintenance mode)', SQLERRM, FALSE);
            END IF;
    END;

    BEGIN
        SELECT NVL(SUM(CASE action WHEN 'I' THEN 1 ELSE 0 END), 0),
               NVL(SUM(CASE action WHEN 'U' THEN 1 ELSE 0 END), 0),
               NVL(SUM(CASE action WHEN 'D' THEN 1 ELSE 0 END), 0)
        INTO   v_i, v_u, v_d
        FROM   enrollment_audit;

        print_result('G17', 'I = 1, U = 73, D = 0',
             'I = ' || v_i || ', U = ' || v_u || ', D = ' || v_d,
             v_i = 1 AND v_u = 73 AND v_d = 0);
    EXCEPTION
        WHEN OTHERS THEN print_result('G17', 'I = 1, U = 73, D = 0', SQLERRM, FALSE);
    END;

    DBMS_OUTPUT.PUT_LINE('--- audit report for this run ---');
    report_pkg.audit_report;
END;
/

ROLLBACK;

SELECT (SELECT COUNT(*) FROM enrollments)       AS enrollments_after,
       (SELECT COUNT(*) FROM students)          AS students_after,
       (SELECT max_students FROM courses WHERE course_id = 115) AS seats_course_115,
       (SELECT COUNT(*) FROM enrollment_audit)  AS audit_rows_after,
       (SELECT status FROM students WHERE student_id = 1049) AS status_student_1049
FROM   dual;

COLUMN g18_result FORMAT A110

SELECT 'G18 | expected: 75 enrollments, 50 students, 35 seats, 0 audit rows | '
       || CASE WHEN (SELECT COUNT(*) FROM enrollments) = 75
                AND (SELECT COUNT(*) FROM students) = 50
                AND (SELECT max_students FROM courses WHERE course_id = 115) = 35
                AND (SELECT COUNT(*) FROM enrollment_audit) = 0
               THEN 'PASS' ELSE 'FAIL' END AS g18_result
FROM   dual;
