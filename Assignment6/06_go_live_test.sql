-- ===========================================
-- Assignment 6 - Phase 5: Go-Live Test

-- ===========================================

SET SERVEROUTPUT ON SIZE 1000000

-- G1: Fix all grades
BEGIN
    UPDATE enrollments SET score = score WHERE score IS NOT NULL;
    DBMS_OUTPUT.PUT_LINE('G1 PASS: ' || SQL%ROWCOUNT || ' rows updated');
EXCEPTION WHEN OTHERS THEN
    DBMS_OUTPUT.PUT_LINE('G1 FAIL: ' || SQLERRM);
END;
/

-- G2: Insert valid student
DECLARE
    v_stored_info VARCHAR2(200);
BEGIN
    INSERT INTO students (student_id, first_name, last_name, email)
    VALUES (9999, 'jane', 'DOE', 'Jane.Doe@Email.com');
    
    -- Fetch the newly cleaned data into a variable first
    SELECT first_name || '/' || last_name || '/' || email || '/' || status
      INTO v_stored_info
      FROM students 
     WHERE student_id = 9999;
     
    -- Now print the variable
    DBMS_OUTPUT.PUT_LINE('G2 PASS: stored=' || v_stored_info);
EXCEPTION 
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('G2 FAIL: ' || SQLERRM);
END;
/
-- G3: invalid email
BEGIN
    INSERT INTO students (student_id, first_name, last_name, email)
    VALUES (9998, 'x', 'y', 'jane.doe-at-email');
    DBMS_OUTPUT.PUT_LINE('G3 FAIL: no error');
EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
        DBMS_OUTPUT.PUT_LINE('G3 PASS: ' || SQLERRM);
    ELSE
        DBMS_OUTPUT.PUT_LINE('G3 FAIL: ' || SQLERRM);
    END IF;
END;
/

-- G4: invalid status
BEGIN
    UPDATE students SET status = 'Expelled' WHERE student_id = 1001;
    DBMS_OUTPUT.PUT_LINE('G4 FAIL: no error');
EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
        DBMS_OUTPUT.PUT_LINE('G4 PASS');
    ELSE
        DBMS_OUTPUT.PUT_LINE('G4 FAIL: ' || SQLERRM);
    END IF;
END;
/

-- G5: enrollment defaults
DECLARE
    v_info VARCHAR2(200);
BEGIN
    INSERT INTO enrollments (enrollment_id, student_id, course_id)
    VALUES (9001, 1010, 103);
    
    SELECT TO_CHAR(enrollment_date,'DD-MON-YYYY') || '/' || status
      INTO v_info
      FROM enrollments WHERE enrollment_id=9001;
      
    DBMS_OUTPUT.PUT_LINE('G5 PASS: ' || v_info);
EXCEPTION WHEN OTHERS THEN
    DBMS_OUTPUT.PUT_LINE('G5 FAIL: ' || SQLERRM);
END;
/

-- G6: GPA too low for 500-level
BEGIN
    INSERT INTO enrollments (enrollment_id, student_id, course_id)
    VALUES (9002, 1016, 110);
    DBMS_OUTPUT.PUT_LINE('G6 FAIL: no error');
EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = trg_support_pkg.c_err_gpa_too_low THEN
        DBMS_OUTPUT.PUT_LINE('G6 PASS');
    ELSE
        DBMS_OUTPUT.PUT_LINE('G6 FAIL: ' || SQLERRM);
    END IF;
END;
/

-- G7: cascade
BEGIN
    UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
    DBMS_OUTPUT.PUT_LINE('G7 PASS: ' || SQL%ROWCOUNT || ' student(s) updated');
EXCEPTION WHEN OTHERS THEN
    DBMS_OUTPUT.PUT_LINE('G7 FAIL: ' || SQLERRM);
END;
/

-- G8: enroll non-active student
BEGIN
    INSERT INTO enrollments (enrollment_id, student_id, course_id)
    VALUES (9003, 1049, 105);
    DBMS_OUTPUT.PUT_LINE('G8 FAIL: no error');
EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = trg_support_pkg.c_err_student_not_active THEN
        DBMS_OUTPUT.PUT_LINE('G8 PASS');
    ELSE
        DBMS_OUTPUT.PUT_LINE('G8 FAIL: ' || SQLERRM);
    END IF;
END;
/

-- G9: allowed capacity
BEGIN
    UPDATE courses SET max_students = 3 WHERE course_id = 115;
    DBMS_OUTPUT.PUT_LINE('G9 PASS');
EXCEPTION WHEN OTHERS THEN
    DBMS_OUTPUT.PUT_LINE('G9 FAIL: ' || SQLERRM);
END;
/

-- G10: course full
BEGIN
    INSERT INTO enrollments (enrollment_id, student_id, course_id)
    VALUES (9004, 1020, 115);
    DBMS_OUTPUT.PUT_LINE('G10 FAIL: no error');
EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = trg_support_pkg.c_err_course_full THEN
        DBMS_OUTPUT.PUT_LINE('G10 PASS');
    ELSE
        DBMS_OUTPUT.PUT_LINE('G10 FAIL: ' || SQLERRM);
    END IF;
END;
/

-- G11: capacity too low
BEGIN
    UPDATE courses SET max_students = 2 WHERE course_id = 115;
    DBMS_OUTPUT.PUT_LINE('G11 FAIL: no error');
EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = trg_support_pkg.c_err_capacity_too_low THEN
        DBMS_OUTPUT.PUT_LINE('G11 PASS');
    ELSE
        DBMS_OUTPUT.PUT_LINE('G11 FAIL: ' || SQLERRM);
    END IF;
END;
/

-- G12: rounding
DECLARE
    v_info VARCHAR2(200);
BEGIN
    UPDATE enrollments SET score = 87.3 WHERE enrollment_id = 9001;
    
    SELECT 'score=' || score || ' grade=' || grade
      INTO v_info
      FROM enrollments WHERE enrollment_id=9001;
      
    DBMS_OUTPUT.PUT_LINE('G12 PASS: ' || v_info);
EXCEPTION WHEN OTHERS THEN
    DBMS_OUTPUT.PUT_LINE('G12 FAIL: ' || SQLERRM);
END;
/

-- G13: invalid score
BEGIN
    UPDATE enrollments SET score = 105 WHERE enrollment_id = 5;
    DBMS_OUTPUT.PUT_LINE('G13 FAIL: no error');
EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = trg_support_pkg.c_err_invalid_score THEN
        DBMS_OUTPUT.PUT_LINE('G13 PASS');
    ELSE
        DBMS_OUTPUT.PUT_LINE('G13 FAIL: ' || SQLERRM);
    END IF;
END;
/

-- G14: grade-only change
BEGIN
    UPDATE enrollments SET grade = 'A' WHERE enrollment_id = 5;
    DBMS_OUTPUT.PUT_LINE('G14 FAIL: no error');
EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = trg_support_pkg.c_err_grade_change THEN
        DBMS_OUTPUT.PUT_LINE('G14 PASS');
    ELSE
        DBMS_OUTPUT.PUT_LINE('G14 FAIL: ' || SQLERRM);
    END IF;
END;
/

-- G15: delete course in use
BEGIN
    DELETE FROM courses WHERE course_id = 101;
    DBMS_OUTPUT.PUT_LINE('G15 FAIL: no error');
EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = trg_support_pkg.c_err_course_in_use THEN
        DBMS_OUTPUT.PUT_LINE('G15 PASS');
    ELSE
        DBMS_OUTPUT.PUT_LINE('G15 FAIL: ' || SQLERRM);
    END IF;
END;
/

-- G16: maintenance mode
BEGIN
    trg_support_pkg.set_maintenance_mode(TRUE);
    BEGIN
        DELETE FROM enrollments WHERE enrollment_id = 75;
        DBMS_OUTPUT.PUT_LINE('G16 FAIL: no error');
    EXCEPTION WHEN OTHERS THEN
        IF SQLCODE = trg_support_pkg.c_err_maintenance_mode THEN
            DBMS_OUTPUT.PUT_LINE('G16 PASS');
        ELSE
            DBMS_OUTPUT.PUT_LINE('G16 FAIL: ' || SQLERRM);
        END IF;
    END;
    trg_support_pkg.set_maintenance_mode(FALSE);
END;
/

-- G17: audit counts
SELECT action, COUNT(*) FROM enrollment_audit GROUP BY action;

-- Audit report before rollback
BEGIN
    report_pkg.audit_report;
END;
/

-- G18: rollback and verify
ROLLBACK;

SELECT COUNT(*) AS enrollments_after_rollback FROM enrollments;
SELECT max_students FROM courses WHERE course_id = 115;
SELECT COUNT(*) AS audit_rows_after_rollback FROM enrollment_audit;