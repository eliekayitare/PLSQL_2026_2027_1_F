-- ===========================================
-- Phase 4: Add audit_report to report_pkg
-- Author: [Your Name] | ID: [Your ID]
-- ===========================================

SET SERVEROUTPUT ON;

PROMPT ============================================
PROMPT Adding audit_report to report_pkg
PROMPT ============================================
PROMPT

-- Recreate report_pkg specification with new procedure
CREATE OR REPLACE PACKAGE report_pkg AS
    FUNCTION tuition_for_credits(p_credits NUMBER) RETURN NUMBER;
    FUNCTION tuition_for_student(p_student_id NUMBER) RETURN NUMBER;
    PROCEDURE student_transcript(p_student_id IN NUMBER);
    PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL);
    
    -- New procedure for Assignment 6
    PROCEDURE audit_report(p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP));
END report_pkg;
/

CREATE OR REPLACE PACKAGE BODY report_pkg AS

    FUNCTION tuition_for_credits(p_credits NUMBER) RETURN NUMBER IS
    BEGIN
        RETURN p_credits * reg_constants_pkg.c_tuition_per_credit;
    END tuition_for_credits;

    FUNCTION tuition_for_student(p_student_id NUMBER) RETURN NUMBER IS
        v_total_credits NUMBER := 0;
    BEGIN
        SELECT NVL(SUM(c.credits), 0) INTO v_total_credits
        FROM ENROLLMENTS e
        JOIN COURSES c ON e.course_id = c.course_id
        WHERE e.student_id = p_student_id
        AND e.status = reg_constants_pkg.c_status_active;
        
        RETURN tuition_for_credits(v_total_credits);
    EXCEPTION
        WHEN NO_DATA_FOUND THEN RETURN 0;
    END tuition_for_student;

    PROCEDURE student_transcript(p_student_id IN NUMBER) IS
        v_student_name VARCHAR2(100);
        v_total_credits NUMBER := 0;
        v_gpa NUMBER;
        v_tuition NUMBER;
        
        CURSOR enrollment_cur IS
            SELECT c.course_code, c.course_name, c.credits, e.score, e.grade
            FROM ENROLLMENTS e
            JOIN COURSES c ON e.course_id = c.course_id
            WHERE e.student_id = p_student_id
            ORDER BY c.course_code;
    BEGIN
        SELECT first_name || ' ' || last_name, gpa
        INTO v_student_name, v_gpa
        FROM STUDENTS WHERE student_id = p_student_id;
        
        DBMS_OUTPUT.PUT_LINE('========================================');
        DBMS_OUTPUT.PUT_LINE('TRANSCRIPT FOR: ' || v_student_name);
        DBMS_OUTPUT.PUT_LINE('========================================');
        DBMS_OUTPUT.PUT_LINE(RPAD('Code', 10) || RPAD('Course', 30) || RPAD('Credits', 10) || RPAD('Score', 10) || 'Grade');
        DBMS_OUTPUT.PUT_LINE('----------------------------------------');
        
        FOR enr IN enrollment_cur LOOP
            v_total_credits := v_total_credits + enr.credits;
            DBMS_OUTPUT.PUT_LINE(
                RPAD(enr.course_code, 10) ||
                RPAD(enr.course_name, 30) ||
                RPAD(enr.credits, 10) ||
                RPAD(NVL(TO_CHAR(enr.score), 'Not graded'), 10) ||
                NVL(enr.grade, '-')
            );
        END LOOP;
        
        v_tuition := tuition_for_student(p_student_id);
        
        DBMS_OUTPUT.PUT_LINE('----------------------------------------');
        DBMS_OUTPUT.PUT_LINE('Total Credits: ' || v_total_credits);
        DBMS_OUTPUT.PUT_LINE('GPA: ' || NVL(TO_CHAR(v_gpa), 'N/A'));
        DBMS_OUTPUT.PUT_LINE('Tuition: ' || reg_util_pkg.format_rwf(v_tuition));
        DBMS_OUTPUT.PUT_LINE('========================================');
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            DBMS_OUTPUT.PUT_LINE('Student not found: ' || p_student_id);
    END student_transcript;

    PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL) IS
        CURSOR course_cur IS
            SELECT course_id, course_code, course_name, department, max_students
            FROM COURSES
            WHERE p_department IS NULL OR department = p_department
            ORDER BY course_code;
            
        CURSOR enrollment_cur(p_course_id NUMBER) IS
            SELECT score FROM ENROLLMENTS WHERE course_id = p_course_id;
            
        v_seats_available NUMBER;
        v_count_a NUMBER;
        v_count_b NUMBER;
        v_count_c NUMBER;
        v_count_d NUMBER;
        v_count_f NUMBER;
        v_count_ungraded NUMBER;
        v_grade VARCHAR2(1);
    BEGIN
        DBMS_OUTPUT.PUT_LINE('========================================');
        DBMS_OUTPUT.PUT_LINE('COURSE REPORT');
        IF p_department IS NOT NULL THEN
            DBMS_OUTPUT.PUT_LINE('Department: ' || p_department);
        ELSE
            DBMS_OUTPUT.PUT_LINE('All Departments');
        END IF;
        DBMS_OUTPUT.PUT_LINE('========================================');
        
        FOR course_rec IN course_cur LOOP
            v_count_a := 0;
            v_count_b := 0;
            v_count_c := 0;
            v_count_d := 0;
            v_count_f := 0;
            v_count_ungraded := 0;
            
            v_seats_available := reg_util_pkg.seats_left(course_rec.course_id);
            
            DBMS_OUTPUT.PUT_LINE('');
            DBMS_OUTPUT.PUT_LINE('Course: ' || course_rec.course_code || ' - ' || course_rec.course_name);
            DBMS_OUTPUT.PUT_LINE('Seats available: ' || NVL(TO_CHAR(v_seats_available), 'N/A'));
            
            FOR enr IN enrollment_cur(course_rec.course_id) LOOP
                IF enr.score IS NULL THEN
                    v_count_ungraded := v_count_ungraded + 1;
                ELSE
                    v_grade := reg_util_pkg.letter_grade(enr.score);
                    CASE v_grade
                        WHEN 'A' THEN v_count_a := v_count_a + 1;
                        WHEN 'B' THEN v_count_b := v_count_b + 1;
                        WHEN 'C' THEN v_count_c := v_count_c + 1;
                        WHEN 'D' THEN v_count_d := v_count_d + 1;
                        WHEN 'F' THEN v_count_f := v_count_f + 1;
                        ELSE NULL;
                    END CASE;
                END IF;
            END LOOP;
            
            DBMS_OUTPUT.PUT_LINE('Grade Distribution: A=' || v_count_a || 
                               ' B=' || v_count_b || 
                               ' C=' || v_count_c || 
                               ' D=' || v_count_d || 
                               ' F=' || v_count_f || 
                               ' Ungraded=' || v_count_ungraded);
        END LOOP;
        
        DBMS_OUTPUT.PUT_LINE('========================================');
    END course_report;
    
    -- ===========================================
    -- PROCEDURE: audit_report
    -- Purpose: Display audit trail for enrollments
    -- Parameters: p_since (IN) - show changes since this timestamp
    -- Rules: R7
    -- ===========================================
    PROCEDURE audit_report(p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)) IS
        
        -- Outer cursor: distinct enrollments that have audit records
        CURSOR enrollment_cur IS
            SELECT DISTINCT enrollment_id
            FROM ENROLLMENT_AUDIT
            WHERE changed_at >= p_since
            ORDER BY enrollment_id;
        
        -- Inner cursor: audit records for a specific enrollment
        CURSOR audit_cur(p_enrollment_id NUMBER) IS
            SELECT 
                a.action,
                a.old_status,
                a.new_status,
                a.old_score,
                a.new_score,
                a.old_grade,
                a.new_grade,
                a.changed_by,
                a.changed_at,
                s.first_name,
                s.last_name,
                c.course_code
            FROM ENROLLMENT_AUDIT a
            LEFT JOIN ENROLLMENTS e ON a.enrollment_id = e.enrollment_id
            LEFT JOIN STUDENTS s ON a.student_id = s.student_id
            LEFT JOIN COURSES c ON a.course_id = c.course_id
            WHERE a.enrollment_id = p_enrollment_id
            AND a.changed_at >= p_since
            ORDER BY a.changed_at;
        
        v_insert_count NUMBER := 0;
        v_update_count NUMBER := 0;
        v_delete_count NUMBER := 0;
        v_has_data BOOLEAN;
        
    BEGIN
        DBMS_OUTPUT.PUT_LINE('========================================');
        DBMS_OUTPUT.PUT_LINE('ENROLLMENT AUDIT REPORT');
        DBMS_OUTPUT.PUT_LINE('Since: ' || TO_CHAR(p_since, 'YYYY-MM-DD HH24:MI:SS'));
        DBMS_OUTPUT.PUT_LINE('========================================');
        DBMS_OUTPUT.PUT_LINE('');
        
        -- Use explicit cursor control for outer loop
        OPEN enrollment_cur;
        LOOP
            DECLARE
                v_enrollment_id NUMBER;
                v_first_record BOOLEAN := TRUE;
            BEGIN
                FETCH enrollment_cur INTO v_enrollment_id;
                EXIT WHEN enrollment_cur%NOTFOUND;
                
                -- Process audit records for this enrollment using FOR loop
                FOR audit_rec IN audit_cur(v_enrollment_id) LOOP
                    -- Print enrollment header on first record
                    IF v_first_record THEN
                        DBMS_OUTPUT.PUT_LINE(
                            'Enrollment ' || v_enrollment_id || ' | ' ||
                            audit_rec.first_name || ' ' || audit_rec.last_name || ' | ' ||
                            audit_rec.course_code
                        );
                        v_first_record := FALSE;
                    END IF;
                    
                    -- Count by action type
                    CASE audit_rec.action
                        WHEN 'I' THEN v_insert_count := v_insert_count + 1;
                        WHEN 'U' THEN v_update_count := v_update_count + 1;
                        WHEN 'D' THEN v_delete_count := v_delete_count + 1;
                    END CASE;
                    
                    -- Print audit details
                    DBMS_OUTPUT.PUT(  '  ' || audit_rec.action || ' | ');
                    
                    -- Show status change
                    IF audit_rec.old_status != audit_rec.new_status OR
                       (audit_rec.old_status IS NULL AND audit_rec.new_status IS NOT NULL) OR
                       (audit_rec.old_status IS NOT NULL AND audit_rec.new_status IS NULL) THEN
                        DBMS_OUTPUT.PUT('status ' || 
                            NVL(audit_rec.old_status, 'NULL') || ' -> ' || 
                            NVL(audit_rec.new_status, 'NULL') || ' | ');
                    END IF;
                    
                    -- Show score change
                    IF audit_rec.old_score != audit_rec.new_score OR
                       (audit_rec.old_score IS NULL AND audit_rec.new_score IS NOT NULL) OR
                       (audit_rec.old_score IS NOT NULL AND audit_rec.new_score IS NULL) THEN
                        DBMS_OUTPUT.PUT('score ' || 
                            NVL(TO_CHAR(audit_rec.old_score), 'NULL') || ' -> ' || 
                            NVL(TO_CHAR(audit_rec.new_score), 'NULL') || ' | ');
                    END IF;
                    
                    -- Show grade change
                    IF audit_rec.old_grade != audit_rec.new_grade OR
                       (audit_rec.old_grade IS NULL AND audit_rec.new_grade IS NOT NULL) OR
                       (audit_rec.old_grade IS NOT NULL AND audit_rec.new_grade IS NULL) THEN
                        DBMS_OUTPUT.PUT('grade ' || 
                            NVL(audit_rec.old_grade, 'NULL') || ' -> ' || 
                            NVL(audit_rec.new_grade, 'NULL') || ' | ');
                    END IF;
                    
                    DBMS_OUTPUT.PUT_LINE(
                        'by ' || audit_rec.changed_by || 
                        ' at ' || TO_CHAR(audit_rec.changed_at, 'HH24:MI:SS')
                    );
                END LOOP;
                
                DBMS_OUTPUT.PUT_LINE('');
            END;
        END LOOP;
        CLOSE enrollment_cur;
        
        -- Print summary
        DBMS_OUTPUT.PUT_LINE('========================================');
        DBMS_OUTPUT.PUT_LINE('Summary:');
        DBMS_OUTPUT.PUT_LINE('  Inserts: ' || v_insert_count);
        DBMS_OUTPUT.PUT_LINE('  Updates: ' || v_update_count);
        DBMS_OUTPUT.PUT_LINE('  Deletes: ' || v_delete_count);
        DBMS_OUTPUT.PUT_LINE('  Total: ' || (v_insert_count + v_update_count + v_delete_count));
        DBMS_OUTPUT.PUT_LINE('========================================');
    END audit_report;

END report_pkg;
/

SHOW ERRORS;

PROMPT
PROMPT report_pkg updated with audit_report procedure.
PROMPT
