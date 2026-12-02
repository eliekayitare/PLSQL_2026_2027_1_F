-- ===========================================
-- Phase 5: Go-Live Test
-- Author: [Your Name] | ID: [Your ID]
-- ===========================================

SET SERVEROUTPUT ON SIZE UNLIMITED;
SET LINESIZE 200;

PROMPT ========================================
PROMPT Go-Live Test - Direct SQL Statements
PROMPT ========================================
PROMPT

-- Start transaction
SAVEPOINT go_live_start;

PROMPT
PROMPT === Test G1: Update all scores (should fix grade mismatches) ===
BEGIN
    UPDATE ENROLLMENTS 
    SET score = score 
    WHERE score IS NOT NULL;
    
    DBMS_OUTPUT.PUT_LINE('✓ PASS: ' || SQL%ROWCOUNT || ' rows updated');
    
    -- Check grade mismatches
    DECLARE
        v_mismatch_count NUMBER;
    BEGIN
        SELECT COUNT(*) INTO v_mismatch_count
        FROM ENROLLMENTS
        WHERE score IS NOT NULL
        AND grade != CASE 
            WHEN score >= 90 THEN 'A'
            WHEN score >= 80 THEN 'B'
            WHEN score >= 70 THEN 'C'
            WHEN score >= 60 THEN 'D'
            ELSE 'F'
        END;
        
        DBMS_OUTPUT.PUT_LINE('Grade mismatches after update: ' || v_mismatch_count);
    END;
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('✗ FAIL: ' || SQLERRM);
END;
/

PROMPT
PROMPT === Test G2: Insert student with messy data (should clean it) ===
BEGIN
    INSERT INTO STUDENTS (student_id, first_name, last_name, email, dob, major)
    VALUES (9001, ' jane ', ' DOE', 'Jane.Doe@Email.com', DATE '2000-01-01', 'Computer Science');
    
    -- Check the cleaned values
    DECLARE
        v_first VARCHAR2(50);
        v_last VARCHAR2(50);
        v_email VARCHAR2(100);
        v_status VARCHAR2(20);
    BEGIN
        SELECT first_name, last_name, email, status
        INTO v_first, v_last, v_email, v_status
        FROM STUDENTS WHERE student_id = 9001;
        
        IF v_first = 'Jane' AND v_last = 'Doe' AND 
           v_email = 'jane.doe@email.com' AND v_status = 'Active' THEN
            DBMS_OUTPUT.PUT_LINE('✓ PASS: Stored as Jane / Doe / jane.doe@email.com / Active');
        ELSE
            DBMS_OUTPUT.PUT_LINE('✗ FAIL: Got ' || v_first || ' / ' || v_last || ' / ' || v_email || ' / ' || v_status);
        END IF;
    END;
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('✗ FAIL: ' || SQLERRM);
END;
/

PROMPT
PROMPT === Test G3: Insert student with invalid email ===
BEGIN
    BEGIN
        INSERT INTO STUDENTS (student_id, first_name, last_name, email, dob, major)
        VALUES (9002, 'John', 'Smith', 'jane.doe-at-email', DATE '2000-01-01', 'IT');
        DBMS_OUTPUT.PUT_LINE('✗ FAIL: Should have rejected invalid email');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
                DBMS_OUTPUT.PUT_LINE('✓ PASS: ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('✗ FAIL: Wrong error code: ' || SQLCODE || ' - ' || SQLERRM);
            END IF;
    END;
END;
/

PROMPT
PROMPT === Test G4: Update student with invalid status ===
BEGIN
    BEGIN
        UPDATE STUDENTS SET status = 'Expelled' WHERE student_id = 1001;
        DBMS_OUTPUT.PUT_LINE('✗ FAIL: Should have rejected invalid status');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
                DBMS_OUTPUT.PUT_LINE('✓ PASS: ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('✗ FAIL: Wrong error code: ' || SQLCODE || ' - ' || SQLERRM);
            END IF;
    END;
END;
/

PROMPT
PROMPT === Test G5: Insert enrollment with no date/status (should default) ===
DECLARE
    v_new_enrollment_id NUMBER;
BEGIN
    INSERT INTO ENROLLMENTS (enrollment_id, student_id, course_id)
    VALUES (ENROLLMENTS_SEQ.NEXTVAL, 1010, 103)
    RETURNING enrollment_id INTO v_new_enrollment_id;
    
    -- Check defaults
    DECLARE
        v_date DATE;
        v_status VARCHAR2(20);
    BEGIN
        SELECT enrollment_date, status
        INTO v_date, v_status
        FROM ENROLLMENTS WHERE enrollment_id = v_new_enrollment_id;
        
        IF v_date = TRUNC(SYSDATE) AND v_status = 'Active' THEN
            DBMS_OUTPUT.PUT_LINE('✓ PASS: Inserted with today''s date and status Active');
        ELSE
            DBMS_OUTPUT.PUT_LINE('✗ FAIL: Got date=' || v_date || ', status=' || v_status);
        END IF;
    END;
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('✗ FAIL: ' || SQLERRM);
END;
/

PROMPT
PROMPT === Test G6: Insert enrollment for student with low GPA in 500-level ===
BEGIN
    BEGIN
        INSERT INTO ENROLLMENTS (enrollment_id, student_id, course_id)
        VALUES (ENROLLMENTS_SEQ.NEXTVAL, 1016, 110);
        DBMS_OUTPUT.PUT_LINE('✗ FAIL: Should have rejected low GPA');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_gpa_too_low THEN
                DBMS_OUTPUT.PUT_LINE('✓ PASS: ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('✗ FAIL: Wrong error code: ' || SQLCODE || ' - ' || SQLERRM);
            END IF;
    END;
END;
/

PROMPT
PROMPT === Test G7: Update student status (should cascade to enrollments) ===
BEGIN
    UPDATE STUDENTS 
    SET status = 'Suspended' 
    WHERE student_id = 1049;
    
    DBMS_OUTPUT.PUT_LINE('✓ PASS: Status updated, check output for cascaded enrollments');
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('✗ FAIL: ' || SQLERRM);
END;
/

PROMPT
PROMPT === Test G8: Insert enrollment for inactive student ===
BEGIN
    BEGIN
        INSERT INTO ENROLLMENTS (enrollment_id, student_id, course_id)
        VALUES (ENROLLMENTS_SEQ.NEXTVAL, 1049, 105);
        DBMS_OUTPUT.PUT_LINE('✗ FAIL: Should have rejected inactive student');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_student_not_active THEN
                DBMS_OUTPUT.PUT_LINE('✓ PASS: ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('✗ FAIL: Wrong error code: ' || SQLCODE || ' - ' || SQLERRM);
            END IF;
    END;
END;
/

PROMPT
PROMPT === Test G9: Update course capacity to current enrollment count ===
BEGIN
    UPDATE COURSES 
    SET max_students = 3 
    WHERE course_id = 115;
    
    DBMS_OUTPUT.PUT_LINE('✓ PASS: Allowed (capacity matches active enrollments)');
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('✗ FAIL: ' || SQLERRM);
END;
/

PROMPT
PROMPT === Test G10: Insert enrollment into full course ===
BEGIN
    BEGIN
        INSERT INTO ENROLLMENTS (enrollment_id, student_id, course_id)
        VALUES (ENROLLMENTS_SEQ.NEXTVAL, 1020, 115);
        DBMS_OUTPUT.PUT_LINE('✗ FAIL: Should have rejected full course');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_course_full THEN
                DBMS_OUTPUT.PUT_LINE('✓ PASS: ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('✗ FAIL: Wrong error code: ' || SQLCODE || ' - ' || SQLERRM);
            END IF;
    END;
END;
/

PROMPT
PROMPT === Test G11: Update capacity below active enrollment count ===
BEGIN
    BEGIN
        UPDATE COURSES 
        SET max_students = 2 
        WHERE course_id = 115;
        DBMS_OUTPUT.PUT_LINE('✗ FAIL: Should have rejected low capacity');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_capacity_too_low THEN
                DBMS_OUTPUT.PUT_LINE('✓ PASS: ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('✗ FAIL: Wrong error code: ' || SQLCODE || ' - ' || SQLERRM);
            END IF;
    END;
END;
/

PROMPT
PROMPT === Test G12: Update score (should round and set grade) ===
DECLARE
    v_enrollment_id NUMBER;
BEGIN
    -- Find the enrollment from G5
    SELECT enrollment_id INTO v_enrollment_id
    FROM ENROLLMENTS
    WHERE student_id = 1010 AND course_id = 103
    AND ROWNUM = 1;
    
    UPDATE ENROLLMENTS 
    SET score = 87.3 
    WHERE enrollment_id = v_enrollment_id;
    
    -- Check result
    DECLARE
        v_score NUMBER;
        v_grade CHAR(1);
    BEGIN
        SELECT score, grade INTO v_score, v_grade
        FROM ENROLLMENTS WHERE enrollment_id = v_enrollment_id;
        
        IF v_score = 87.5 AND v_grade = 'B' THEN
            DBMS_OUTPUT.PUT_LINE('✓ PASS: Stored as 87.5, grade B');
        ELSE
            DBMS_OUTPUT.PUT_LINE('✗ FAIL: Got score=' || v_score || ', grade=' || v_grade);
        END IF;
    END;
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('✗ FAIL: ' || SQLERRM);
END;
/

PROMPT
PROMPT === Test G13: Update with invalid score ===
BEGIN
    BEGIN
        UPDATE ENROLLMENTS 
        SET score = 105 
        WHERE enrollment_id = 5;
        DBMS_OUTPUT.PUT_LINE('✗ FAIL: Should have rejected invalid score');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_invalid_score THEN
                DBMS_OUTPUT.PUT_LINE('✓ PASS: ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('✗ FAIL: Wrong error code: ' || SQLCODE || ' - ' || SQLERRM);
            END IF;
    END;
END;
/

PROMPT
PROMPT === Test G14: Update grade without changing score ===
BEGIN
    BEGIN
        UPDATE ENROLLMENTS 
        SET grade = 'A' 
        WHERE enrollment_id = 5;
        DBMS_OUTPUT.PUT_LINE('✗ FAIL: Should have rejected grade change');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_grade_change THEN
                DBMS_OUTPUT.PUT_LINE('✓ PASS: ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('✗ FAIL: Wrong error code: ' || SQLCODE || ' - ' || SQLERRM);
            END IF;
    END;
END;
/

PROMPT
PROMPT === Test G15: Delete course with enrollments ===
BEGIN
    BEGIN
        DELETE FROM COURSES WHERE course_id = 101;
        DBMS_OUTPUT.PUT_LINE('✗ FAIL: Should have rejected deletion');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_course_in_use THEN
                DBMS_OUTPUT.PUT_LINE('✓ PASS: ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('✗ FAIL: Wrong error code: ' || SQLCODE || ' - ' || SQLERRM);
            END IF;
    END;
END;
/

PROMPT
PROMPT === Test G16: Maintenance mode test ===
BEGIN
    -- Turn on maintenance mode
    trg_support_pkg.set_maintenance_mode(TRUE);
    
    -- Try to delete
    BEGIN
        DELETE FROM ENROLLMENTS WHERE enrollment_id = 75;
        DBMS_OUTPUT.PUT_LINE('✗ FAIL: Should have rejected in maintenance mode');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_maintenance_mode THEN
                DBMS_OUTPUT.PUT_LINE('✓ PASS: ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('✗ FAIL: Wrong error code: ' || SQLCODE || ' - ' || SQLERRM);
            END IF;
    END;
    
    -- Turn off maintenance mode
    trg_support_pkg.set_maintenance_mode(FALSE);
END;
/

PROMPT
PROMPT === Test G17: Count audit records ===
DECLARE
    v_insert_count NUMBER;
    v_update_count NUMBER;
    v_delete_count NUMBER;
BEGIN
    SELECT 
        COUNT(CASE WHEN action = 'I' THEN 1 END),
        COUNT(CASE WHEN action = 'U' THEN 1 END),
        COUNT(CASE WHEN action = 'D' THEN 1 END)
    INTO v_insert_count, v_update_count, v_delete_count
    FROM ENROLLMENT_AUDIT
    WHERE changed_at >= TRUNC(SYSTIMESTAMP);
    
    DBMS_OUTPUT.PUT_LINE('Audit counts: I=' || v_insert_count || 
                        ', U=' || v_update_count || 
                        ', D=' || v_delete_count);
END;
/

PROMPT
PROMPT === Calling audit_report ===
BEGIN
    report_pkg.audit_report(TRUNC(SYSTIMESTAMP));
END;
/

PROMPT
PROMPT === Test G18: Rollback and verify ===
ROLLBACK TO go_live_start;

DECLARE
    v_enrollment_count NUMBER;
    v_student_count NUMBER;
    v_course_115_capacity NUMBER;
    v_audit_count NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_enrollment_count FROM ENROLLMENTS;
    SELECT COUNT(*) INTO v_student_count FROM STUDENTS;
    SELECT max_students INTO v_course_115_capacity FROM COURSES WHERE course_id = 115;
    SELECT COUNT(*) INTO v_audit_count 
    FROM ENROLLMENT_AUDIT 
    WHERE changed_at >= TRUNC(SYSTIMESTAMP);
    
    DBMS_OUTPUT.PUT_LINE('After ROLLBACK:');
    DBMS_OUTPUT.PUT_LINE('  Enrollments: ' || v_enrollment_count || ' (expected: 75)');
    DBMS_OUTPUT.PUT_LINE('  Students: ' || v_student_count || ' (expected: 50)');
    DBMS_OUTPUT.PUT_LINE('  Course 115 capacity: ' || v_course_115_capacity || ' (expected: 35)');
    DBMS_OUTPUT.PUT_LINE('  Audit rows: ' || v_audit_count || ' (expected: 0)');
    
    IF v_enrollment_count = 75 AND v_student_count = 50 AND 
       v_course_115_capacity = 35 AND v_audit_count = 0 THEN
        DBMS_OUTPUT.PUT_LINE('✓ PASS: All data rolled back successfully');
    ELSE
        DBMS_OUTPUT.PUT_LINE('✗ FAIL: Data not fully rolled back');
    END IF;
END;
/

PROMPT
PROMPT ========================================
PROMPT Go-Live Test Completed
PROMPT ========================================
