 -- ============================================================================
-- FILE: 06_go_live_test.sql
-- Purpose: Plain-SQL Go-Live verification suite (G1-G18) in one transaction,
--          audit report execution, and ROLLBACK check.
-- Author : Dushimimana Rukundo Bless | ID: 20251SEN476
-- ============================================================================

SET SERVEROUTPUT ON;

DECLARE
    v_g5_enr_id NUMBER;
    v_g5_score  NUMBER;
    v_g5_grade  VARCHAR2(2);
    v_s_first   students.first_name%TYPE;
    v_s_last    students.last_name%TYPE;
    v_s_email   students.email%TYPE;
    v_s_status  students.status%TYPE;
    v_i_cnt     NUMBER;
    v_u_cnt     NUMBER;
    v_d_cnt     NUMBER;
BEGIN
    -- G1: Re-evaluate scores to fix any stored grade mismatches
    BEGIN
        UPDATE enrollments
           SET score = score
         WHERE score IS NOT NULL;
        DBMS_OUTPUT.PUT_LINE('G1 PASS: updated ' || SQL%ROWCOUNT || ' row(s)');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('G1 FAIL: ' || SQLERRM);
    END;

    -- G2: Insert valid student with mixed case and no status
    BEGIN
        INSERT INTO students (student_id, first_name, last_name, email)
        VALUES (9901, 'jane', 'DOE', 'Jane.Doe@Email.com');

        SELECT first_name, last_name, email, status
          INTO v_s_first, v_s_last, v_s_email, v_s_status
          FROM students
         WHERE student_id = 9901;

        DBMS_OUTPUT.PUT_LINE('G2 PASS: ' || v_s_first || ' / ' || v_s_last
                             || ' / ' || v_s_email || ' / ' || v_s_status);
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('G2 FAIL: ' || SQLERRM);
    END;

    -- G3: Invalid email -> -20101
    BEGIN
        INSERT INTO students (student_id, first_name, last_name, email)
        VALUES (9902, 'Jane', 'Doe', 'jane.doe-at-email');
        DBMS_OUTPUT.PUT_LINE('G3 FAIL: expected -20101');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
                DBMS_OUTPUT.PUT_LINE('G3 PASS: ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('G3 FAIL: ' || SQLERRM);
            END IF;
    END;

    -- G4: Invalid status 'Expelled' -> -20101
    BEGIN
        UPDATE students
           SET status = 'Expelled'
         WHERE student_id = 1001;
        DBMS_OUTPUT.PUT_LINE('G4 FAIL: expected -20101');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
                DBMS_OUTPUT.PUT_LINE('G4 PASS: ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('G4 FAIL: ' || SQLERRM);
            END IF;
    END;

    -- G5: Insert enrollment for student 1010, course 103, no date or status
    BEGIN
        SELECT NVL(MAX(enrollment_id), 0) + 1 INTO v_g5_enr_id FROM enrollments;
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (v_g5_enr_id, 1010, 103);
        DBMS_OUTPUT.PUT_LINE('G5 PASS: inserted enrollment_id=' || v_g5_enr_id);
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('G5 FAIL: ' || SQLERRM);
    END;

    -- G6: Insert enrollment for student 1016, course 110 -> -20109
    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (999001, 1016, 110);
        DBMS_OUTPUT.PUT_LINE('G6 FAIL: expected -20109');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_gpa_too_low THEN
                DBMS_OUTPUT.PUT_LINE('G6 PASS: ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('G6 FAIL: ' || SQLERRM);
            END IF;
    END;

    -- G7: Update student 1049 status to 'Suspended' -> cascade drops Active enrollments
    BEGIN
        UPDATE students
           SET status = 'Suspended'
         WHERE student_id = 1049;
        DBMS_OUTPUT.PUT_LINE('G7 PASS: student 1049 set to Suspended');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('G7 FAIL: ' || SQLERRM);
    END;

    -- G8: Insert enrollment for student 1049, course 105 -> -20102
    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (999002, 1049, 105);
        DBMS_OUTPUT.PUT_LINE('G8 FAIL: expected -20102');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_student_not_active THEN
                DBMS_OUTPUT.PUT_LINE('G8 PASS: ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('G8 FAIL: ' || SQLERRM);
            END IF;
    END;

    -- G9: Update course 115 max_students = 3
    BEGIN
        UPDATE courses
           SET max_students = 3
         WHERE course_id = 115;
        DBMS_OUTPUT.PUT_LINE('G9 PASS: course 115 max_students set to 3');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('G9 FAIL: ' || SQLERRM);
    END;

    -- G10: Insert enrollment for student 1020, course 115 -> -20103
    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (999003, 1020, 115);
        DBMS_OUTPUT.PUT_LINE('G10 FAIL: expected -20103');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_course_full THEN
                DBMS_OUTPUT.PUT_LINE('G10 PASS: ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('G10 FAIL: ' || SQLERRM);
            END IF;
    END;

    -- G11: Update course 115 max_students = 2 -> -20107
    BEGIN
        UPDATE courses
           SET max_students = 2
         WHERE course_id = 115;
        DBMS_OUTPUT.PUT_LINE('G11 FAIL: expected -20107');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_capacity_too_low THEN
                DBMS_OUTPUT.PUT_LINE('G11 PASS: ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('G11 FAIL: ' || SQLERRM);
            END IF;
    END;

    -- G12: Update G5 enrollment score = 87.3 -> 87.5, grade B
    BEGIN
        SELECT enrollment_id
          INTO v_g5_enr_id
          FROM enrollments
         WHERE student_id = 1010
           AND course_id = 103;

        UPDATE enrollments
           SET score = 87.3
         WHERE enrollment_id = v_g5_enr_id;

        SELECT score, grade
          INTO v_g5_score, v_g5_grade
          FROM enrollments
         WHERE enrollment_id = v_g5_enr_id;

        DBMS_OUTPUT.PUT_LINE('G12 PASS: score=' || v_g5_score || ', grade=' || v_g5_grade);
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('G12 FAIL: ' || SQLERRM);
    END;

    -- G13: Update enrollment 5 score = 105 -> -20104
    BEGIN
        UPDATE enrollments
           SET score = 105
         WHERE enrollment_id = 5;
        DBMS_OUTPUT.PUT_LINE('G13 FAIL: expected -20104');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_invalid_score THEN
                DBMS_OUTPUT.PUT_LINE('G13 PASS: ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('G13 FAIL: ' || SQLERRM);
            END IF;
    END;

    -- G14: Update enrollment 5 grade = 'A' -> -20105
    BEGIN
        UPDATE enrollments
           SET grade = 'A'
         WHERE enrollment_id = 5;
        DBMS_OUTPUT.PUT_LINE('G14 FAIL: expected -20105');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_grade_change THEN
                DBMS_OUTPUT.PUT_LINE('G14 PASS: ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('G14 FAIL: ' || SQLERRM);
            END IF;
    END;

    -- G15: Delete course 101 -> -20106
    BEGIN
        DELETE FROM courses
         WHERE course_id = 101;
        DBMS_OUTPUT.PUT_LINE('G15 FAIL: expected -20106');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_course_in_use THEN
                DBMS_OUTPUT.PUT_LINE('G15 PASS: ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('G15 FAIL: ' || SQLERRM);
            END IF;
    END;

    -- G16: Maintenance mode ON, delete enrollment 75 -> -20108, maintenance mode OFF
    BEGIN
        trg_support_pkg.set_maintenance_mode(TRUE);
        BEGIN
            DELETE FROM enrollments WHERE enrollment_id = 75;
            DBMS_OUTPUT.PUT_LINE('G16 FAIL: expected -20108');
        EXCEPTION
            WHEN OTHERS THEN
                IF SQLCODE = trg_support_pkg.c_err_maintenance_mode THEN
                    DBMS_OUTPUT.PUT_LINE('G16 PASS: ' || SQLERRM);
                ELSE
                    DBMS_OUTPUT.PUT_LINE('G16 FAIL: ' || SQLERRM);
                END IF;
        END;
        trg_support_pkg.set_maintenance_mode(FALSE);
    END;

    -- G17: Count ENROLLMENT_AUDIT rows by action
    SELECT COUNT(CASE WHEN action = 'I' THEN 1 END),
           COUNT(CASE WHEN action = 'U' THEN 1 END),
           COUNT(CASE WHEN action = 'D' THEN 1 END)
      INTO v_i_cnt, v_u_cnt, v_d_cnt
      FROM enrollment_audit;
    DBMS_OUTPUT.PUT_LINE('G17 Audit Counts -> I=' || v_i_cnt || ', U=' || v_u_cnt || ', D=' || v_d_cnt);

    -- Audit report before ROLLBACK
    report_pkg.audit_report;
END;
/

-- G18: ROLLBACK and verify counts
ROLLBACK;

SELECT (SELECT COUNT(*) FROM enrollments)     AS enrollments_cnt,
       (SELECT COUNT(*) FROM students)        AS students_cnt,
       (SELECT max_students FROM courses WHERE course_id = 115) AS course_115_max_students,
       (SELECT COUNT(*) FROM enrollment_audit) AS audit_rows_cnt
  FROM dual;