-- =====================================================================
-- Phase 0: Setup and SQL Baseline
-- AUCA Registrar Module - Procedures and Functions
-- Author: Umwali Karima Belyse | ID: 28963
-- =====================================================================
-- 0.1: Create REGISTRAR_LOG table and sequence
CREATE SEQUENCE registrar_log_seq 
    START WITH 1 
    INCREMENT BY 1;

CREATE TABLE registrar_log (
    log_id      NUMBER PRIMARY KEY,
    action      VARCHAR2(30) NOT NULL 
                CONSTRAINT chk_registrar_action CHECK (action IN ('ENROLL', 'ENROLL_REJECTED', 'SCORE', 'SCORE_REJECTED', 'GPA_UPDATE')),
    student_id  NUMBER,
    course_id   NUMBER,
    details     VARCHAR2(400),
    logged_by   VARCHAR2(30) DEFAULT USER,
    logged_at   DATE DEFAULT SYSDATE
);

-- 0.2: SQL Baseline Queries (Snapshots)

-- Query 1: Capacity Overview
-- Lists every course, course code, name, max students, active enrollments, seats left, and fill rate %.
-- Ordered by fill rate, highest first.
SELECT 
    c.course_code,
    c.course_name,
    c.max_students,
    NVL(e_active.active_count, 0) AS active_enrollments,
    c.max_students - NVL(e_active.active_count, 0) AS seats_left,
    ROUND( (NVL(e_active.active_count, 0) * 100.0) / c.max_students, 1 ) AS fill_rate_pct
FROM courses c
LEFT JOIN (
    SELECT course_id, COUNT(*) AS active_count
    FROM enrollments
    WHERE status = 'Active'
    GROUP BY course_id
) e_active ON c.course_id = e_active.course_id
ORDER BY fill_rate_pct DESC;


-- Query 2: GPA Check
-- Students whose stored GPA differs by more than 0.5 from the calculated GPA (graded scores / 25).
SELECT 
    s.student_id,
    s.first_name,
    s.last_name,
    s.gpa AS stored_gpa,
    ROUND(g.avg_score / 25, 2) AS calculated_gpa,
    ABS(s.gpa - ROUND(g.avg_score / 25, 2)) AS diff
FROM students s
JOIN (
    SELECT student_id, AVG(score) AS avg_score
    FROM enrollments
    WHERE score IS NOT NULL
    GROUP BY student_id
) g ON s.student_id = g.student_id
WHERE ABS(s.gpa - ROUND(g.avg_score / 25, 2)) > 0.5;


-- Query 3: Waiting for Grades
-- Students who have at least one enrollment without a score, along with the count of ungraded courses.
SELECT 
    s.student_id,
    s.first_name,
    s.last_name,
    (
        SELECT COUNT(*) 
        FROM enrollments e 
        WHERE e.student_id = s.student_id 
          AND e.score IS NULL
    ) AS ungraded_count
FROM students s
WHERE EXISTS (
    SELECT 1 
    FROM enrollments e 
    WHERE e.student_id = s.student_id 
      AND e.score IS NULL
);

-- =====================================================================
-- Phase 1: Helper Functions
-- AUCA Registrar Module - Procedures and Functions
-- Author: Umwali Karima Belyse | ID: 28963
-- =====================================================================

-- 1.1: fn_letter_grade
CREATE OR REPLACE FUNCTION fn_letter_grade (
    p_score IN NUMBER
) RETURN VARCHAR2 IS
/*
========================================================================
FUNCTION: fn_letter_grade
Purpose : Converts a score to a letter grade
Params  : p_score IN NUMBER
Returns : VARCHAR2 (A-F), or NULL when p_score is NULL
Rules   : R6
Author  : Umwali Karima Belyse ID: 28963
========================================================================
*/
BEGIN
    IF p_score IS NULL THEN
        RETURN NULL;
    ELSIF p_score >= 90 THEN
        RETURN 'A';
    ELSIF p_score >= 80 THEN
        RETURN 'B';
    ELSIF p_score >= 70 THEN
        RETURN 'C';
    ELSIF p_score >= 60 THEN
        RETURN 'D';
    ELSE
        RETURN 'F';
    END IF;
END fn_letter_grade;
/


-- 1.2: fn_student_name
CREATE OR REPLACE FUNCTION fn_student_name (
    p_student_id IN students.student_id%TYPE
) RETURN VARCHAR2 IS
/*
========================================================================
FUNCTION: fn_student_name
Purpose : Returns first and last name; 'Unknown student' if non-existent
Params  : p_student_id IN students.student_id%TYPE
Returns : VARCHAR2
Author  : Umwali Karima Belyse  ID: 28963
========================================================================
*/
    v_name VARCHAR2(100);
BEGIN
    SELECT first_name || ' ' || last_name
    INTO v_name
    FROM students
    WHERE student_id = p_student_id;
    
    RETURN v_name;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RETURN 'Unknown student';
END fn_student_name;
/


-- 1.3: fn_seats_left
CREATE OR REPLACE FUNCTION fn_seats_left (
    p_course_id IN courses.course_id%TYPE
) RETURN NUMBER IS
/*
========================================================================
FUNCTION: fn_seats_left
Purpose : Max students minus active enrollments; NULL if course non-existent
Params  : p_course_id IN courses.course_id%TYPE
Returns : NUMBER
Rules   : R3
Author  : Umwali Karima Belyse  ID: 28963
========================================================================
*/
    v_max_students courses.max_students%TYPE;
    v_active_count NUMBER;
BEGIN
    SELECT max_students
    INTO v_max_students
    FROM courses
    WHERE course_id = p_course_id;

    SELECT COUNT(*)
    INTO v_active_count
    FROM enrollments
    WHERE course_id = p_course_id
      AND status = 'Active';

    RETURN v_max_students - v_active_count;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RETURN NULL;
END fn_seats_left;
/


-- 1.4: fn_student_average
CREATE OR REPLACE FUNCTION fn_student_average (
    p_student_id IN students.student_id%TYPE
) RETURN NUMBER IS
/*
========================================================================
FUNCTION: fn_student_average
Purpose : Average of graded scores rounded to 2 decimals; NULL if none
Params  : p_student_id IN students.student_id%TYPE
Returns : NUMBER
Author  : Umwali Karima Belyse ID: 28963
========================================================================
*/
    v_avg NUMBER;
BEGIN
    SELECT ROUND(AVG(score), 2)
    INTO v_avg
    FROM enrollments
    WHERE student_id = p_student_id
      AND score IS NOT NULL;

    RETURN v_avg;
END fn_student_average;
/


-- 1.5: fn_can_enroll
CREATE OR REPLACE FUNCTION fn_can_enroll (
    p_student_id IN students.student_id%TYPE,
    p_course_id  IN courses.course_id%TYPE
) RETURN VARCHAR2 IS
/*
========================================================================
FUNCTION: fn_can_enroll
Purpose : Validates enrollment rules sequentially
Params  : p_student_id IN, p_course_id IN
Returns : VARCHAR2 ('OK' or specific rejection code)
Rules   : R1, R2, R3, R4
Author  : Umwali Karima Belyse ID: 28963
========================================================================
*/
    v_status       students.status%TYPE;
    v_gpa          students.gpa%TYPE;
    v_course_code  courses.course_code%TYPE;
    v_dummy        NUMBER;
    v_seats        NUMBER;
BEGIN
    -- 1. Check if student exists and get status & GPA
    BEGIN
        SELECT status, gpa
        INTO v_status, v_gpa
        FROM students
        WHERE student_id = p_student_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'STUDENT NOT FOUND';
    END;

    -- 2. Check if student is Active (R1)
    IF v_status <> 'Active' THEN
        RETURN 'STUDENT NOT ACTIVE';
    END IF;

    -- 3. Check if course exists and get course code
    BEGIN
        SELECT course_code
        INTO v_course_code
        FROM courses
        WHERE course_id = p_course_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'COURSE NOT FOUND';
    END;

    -- 4. Check if already enrolled in the same course (R2)
    BEGIN
        SELECT 1
        INTO v_dummy
        FROM enrollments
        WHERE student_id = p_student_id
          AND course_id = p_course_id;
        
        RETURN 'ALREADY ENROLLED';
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            NULL; -- Not enrolled, continue checking
    END;

    -- 5. Check if course is full using fn_seats_left (R3)
    v_seats := fn_seats_left(p_course_id);
    IF v_seats IS NOT NULL AND v_seats <= 0 THEN
        RETURN 'COURSE FULL';
    END IF;

    -- 6. Check 500-level course GPA requirement >= 3.0 (R4)
    -- The first digit of the number in the course code is 5 (e.g., CS501)
    IF SUBSTR(TRIM(REPLACE(v_course_code, ' ', '')), -4, 1) = '5' THEN
        IF v_gpa < 3.0 THEN
            RETURN 'GPA TOO LOW';
        END IF;
    END IF;

    RETURN 'OK';
END fn_can_enroll;
/


-- Test Query: Calling helper functions from a SELECT statement
SELECT 
    c.course_code,
    c.course_name,
    fn_seats_left(c.course_id) AS seats_left
FROM courses c
WHERE ROWNUM <= 5;
-- =====================================================================
-- Phase 2: Core Procedures
-- AUCA Registrar Module - Procedures and Functions
-- Author: Umwali Karima Belyse | ID: 28963
-- =====================================================================
-- 2.1: pr_log_action
CREATE OR REPLACE PROCEDURE pr_log_action (
    p_action     IN registrar_log.action%TYPE,
    p_student_id IN registrar_log.student_id%TYPE,
    p_course_id  IN registrar_log.course_id%TYPE DEFAULT NULL,
    p_details    IN registrar_log.details%TYPE DEFAULT NULL
) IS
/*
========================================================================
PROCEDURE: pr_log_action
Purpose  : Inserts an audit log record into REGISTRAR_LOG
Params   : p_action IN, p_student_id IN, p_course_id IN DEFAULT NULL, p_details IN DEFAULT NULL
Rules    : R8
Author   : Umwali Karima Belyse  ID: 28963
========================================================================
*/
BEGIN
    INSERT INTO registrar_log (
        log_id,
        action,
        student_id,
        course_id,
        details
    ) VALUES (
        registrar_log_seq.NEXTVAL,
        p_action,
        p_student_id,
        p_course_id,
        p_details
    );
END pr_log_action;
/


-- 2.2: pr_round_score
CREATE OR REPLACE PROCEDURE pr_round_score (
    p_score IN OUT NUMBER
) IS
/*
========================================================================
PROCEDURE: pr_round_score
Purpose  : Rounds a score to the nearest 0.5
Params   : p_score IN OUT NUMBER
Rules    : R5
Author   : Umwali Karima Belyse ID: 28963
========================================================================
*/
BEGIN
    IF p_score IS NOT NULL THEN
        p_score := ROUND(p_score * 2) / 2;
    END IF;
END pr_round_score;
/


-- 2.3: pr_enroll_student
CREATE OR REPLACE PROCEDURE pr_enroll_student (
    p_student_id IN students.student_id%TYPE,
    p_course_id  IN courses.course_id%TYPE,
    p_message    OUT VARCHAR2
) IS
/*
========================================================================
PROCEDURE: pr_enroll_student
Purpose  : Enrolls student if eligible; logs and rejects otherwise
Params   : p_student_id IN, p_course_id IN, p_message OUT VARCHAR2
Rules    : R1, R2, R3, R8
Author   : Umwali Karima Belyse  ID: 28963
========================================================================
*/
    v_check       VARCHAR2(100);
    v_student_name VARCHAR2(100);
    v_course_code  courses.course_code%TYPE;
    v_enroll_id    NUMBER;
BEGIN
    v_check := fn_can_enroll(p_student_id, p_course_id);
    
    IF v_check = 'OK' THEN
        -- Get student name and course code for logging & messages
        v_student_name := fn_student_name(p_student_id);
        
        SELECT course_code INTO v_course_code 
        FROM courses WHERE course_id = p_course_id;
        
        -- Insert enrollment (status 'Active', no score/grade yet)
        -- Assuming an enrollment sequence exists or we use a subquery/sequence. 
        -- If an enrollment_seq exists, we use it; otherwise generate ID.
        SELECT NVL(MAX(enrollment_id), 0) + 1 INTO v_enroll_id FROM enrollments;
        
        INSERT INTO enrollments (
            enrollment_id,
            student_id,
            course_id,
            enrollment_date,
            status
        ) VALUES (
            v_enroll_id,
            p_student_id,
            p_course_id,
            SYSDATE,
            'Active'
        );
        
        pr_log_action('ENROLL', p_student_id, p_course_id, 'Enrolled successfully');
        p_message := 'Enrolled: ' || v_student_name || ' in ' || v_course_code;
    ELSE
        pr_log_action('ENROLL_REJECTED', p_student_id, p_course_id, v_check);
        p_message := 'Rejected: ' || v_check;
    END IF;
END pr_enroll_student;
/


-- 2.4: pr_record_score
CREATE OR REPLACE PROCEDURE pr_record_score (
    p_enrollment_id IN enrollments.enrollment_id%TYPE,
    p_score         IN NUMBER,
    p_message       OUT VARCHAR2
) IS
/*
========================================================================
PROCEDURE: pr_record_score
Purpose  : Records and rounds score, updates grade, logs changes
Params   : p_enrollment_id IN, p_score IN, p_message OUT VARCHAR2
Rules    : R5, R6, R8
Author   : Umwali Karima Belyse  ID: 28963
========================================================================
*/
    v_rounded_score NUMBER := p_score;
    v_grade         VARCHAR2(2);
    v_student_id    enrollments.student_id%TYPE;
    v_course_id     enrollments.course_id%TYPE;
    v_old_score     enrollments.score%TYPE;
BEGIN
    -- Check if score is outside 0 to 100
    IF p_score IS NULL OR p_score < 0 OR p_score > 100 THEN
        -- Get student/course if enrollment exists for logging rejection
        BEGIN
            SELECT student_id, course_id, score 
            INTO v_student_id, v_course_id, v_old_score
            FROM enrollments WHERE enrollment_id = p_enrollment_id;
            
            pr_log_action('SCORE_REJECTED', v_student_id, v_course_id, 'Invalid score: ' || p_score);
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                pr_log_action('SCORE_REJECTED', NULL, NULL, 'Invalid enrollment ID: ' || p_enrollment_id);
        END;
        
        p_message := 'Rejected, score unchanged';
        RETURN;
    END IF;

    -- Round the score using pr_round_score
    pr_round_score(v_rounded_score);
    v_grade := fn_letter_grade(v_rounded_score);

    -- Get current details before update and update record
    SELECT student_id, course_id, score
    INTO v_student_id, v_course_id, v_old_score
    FROM enrollments
    WHERE enrollment_id = p_enrollment_id;

    UPDATE enrollments
    SET score = v_rounded_score,
        grade = v_grade
    WHERE enrollment_id = p_enrollment_id;

    IF SQL%ROWCOUNT = 0 THEN
        pr_log_action('SCORE_REJECTED', NULL, NULL, 'Enrollment ID not found: ' || p_enrollment_id);
        p_message := 'Rejected, enrollment not found';
    ELSE
        pr_log_action('SCORE', v_student_id, v_course_id, 'Score updated from ' || NVL(TO_CHAR(v_old_score), 'None') || ' to ' || v_rounded_score);
        p_message := 'Score saved: ' || v_rounded_score || ' (' || v_grade || ')';
    END IF;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        pr_log_action('SCORE_REJECTED', NULL, NULL, 'Enrollment ID not found: ' || p_enrollment_id);
        p_message := 'Rejected, enrollment not found';
END pr_record_score;
/


-- 2.5: pr_recalculate_gpa
CREATE OR REPLACE PROCEDURE pr_recalculate_gpa (
    p_student_id IN students.student_id%TYPE,
    p_old_gpa    OUT students.gpa%TYPE,
    p_new_gpa    OUT students.gpa%TYPE
) IS
/*
========================================================================
PROCEDURE: pr_recalculate_gpa
Purpose  : Recalculates GPA based on R7 and logs changes
Params   : p_student_id IN, p_old_gpa OUT, p_new_gpa OUT
Rules    : R7, R8
Author   : Umwali Karima Belyse  ID: 28963
========================================================================
*/
    v_avg_score NUMBER;
    v_calc_gpa  students.gpa%TYPE;
BEGIN
    -- Get current GPA from students table
    SELECT gpa INTO p_old_gpa
    FROM students
    WHERE student_id = p_student_id;

    -- Get student average using fn_student_average
    v_avg_score := fn_student_average(p_student_id);

    IF v_avg_score IS NULL THEN
        -- No graded course, GPA unchanged
        p_new_gpa := p_old_gpa;
    else
        -- Calculate GPA = average / 25, rounded to 2 decimals, max 4.00
        v_calc_gpa := LEAST(ROUND(v_avg_score / 25, 2), 4.00);
        p_new_gpa := v_calc_gpa;

        IF p_new_gpa <> p_old_gpa THEN
            UPDATE students
            SET gpa = p_new_gpa
            WHERE student_id = p_student_id;

            pr_log_action('GPA_UPDATE', p_student_id, NULL, 'GPA changed from ' || p_old_gpa || ' to ' || p_new_gpa);
        END IF;
    END IF;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        p_old_gpa := NULL;
        p_new_gpa := NULL;
END pr_recalculate_gpa;
/


SELECT object_name, object_type, status 
FROM user_objects 
WHERE object_type IN ('TABLE', 'SEQUENCE', 'FUNCTION', 'PROCEDURE')
ORDER BY object_type, object_name;


-- =====================================================================
-- Phase 3: Batch Processing and Reports with Cursors
-- AUCA Registrar Module - Procedures and Functions
-- Author: Umwali Karima Belyse | ID: 28963
-- =====================================================================

SET SERVEROUTPUT ON;

-- 3.1: pr_recalculate_all_gpas
CREATE OR REPLACE PROCEDURE pr_recalculate_all_gpas (
    p_min_graded IN NUMBER DEFAULT 1,
    p_changed    OUT NUMBER,
    p_unchanged  OUT NUMBER
) IS
/*
========================================================================
PROCEDURE: pr_recalculate_all_gpas
Purpose  : Recalculates GPAs for active students with min graded threshold
Params   : p_min_graded IN DEFAULT 1, p_changed OUT NUMBER, p_unchanged OUT NUMBER
Author   : Umwali Karima Belyse ID: 28963
========================================================================
*/
    v_old_gpa students.gpa%TYPE;
    v_new_gpa students.gpa%TYPE;
    v_graded_count NUMBER;
BEGIN
    p_changed := 0;
    p_unchanged := 0;

    -- Cursor FOR loop over all Active students
    FOR r_student IN (
        SELECT student_id 
        FROM students 
        WHERE status = 'Active'
    ) LOOP
        -- Check how many graded courses this student has
        SELECT COUNT(*)
        INTO v_graded_count
        FROM enrollments
        WHERE student_id = r_student.student_id
          AND score IS NOT NULL;

        -- Process only if student has at least p_min_graded courses
        IF v_graded_count >= p_min_graded THEN
            -- Call pr_recalculate_gpa
            pr_recalculate_gpa(r_student.student_id, v_old_gpa, v_new_gpa);
            
            IF v_old_gpa <> v_new_gpa THEN
                p_changed := p_changed + 1;
            ELSE
                p_unchanged := p_unchanged + 1;
            END IF;
        END IF;
    END LOOP;
END pr_recalculate_all_gpas;
/


-- 3.2: pr_course_report
CREATE OR REPLACE PROCEDURE pr_course_report (
    p_department IN VARCHAR2 DEFAULT NULL
) IS
/*
========================================================================
PROCEDURE: pr_course_report
Purpose  : Formatted departmental course reporting using cursors
Params   : p_department IN VARCHAR2 DEFAULT NULL
Author   : Umwali Karima Belyse ID: 28963
========================================================================
*/
    -- Explicit outer cursor over courses filtered by department (if provided)
    CURSOR c_courses IS
        SELECT c.course_id, c.course_code, c.course_name, c.instructor, c.department
        FROM courses c
        WHERE p_department IS NULL OR c.department = p_department;

    -- Inner parameterized cursor over enrollments for a given course
    CURSOR c_enrollments (cp_course_id courses.course_id%TYPE) IS
        SELECT score, grade
        FROM enrollments
        WHERE course_id = cp_course_id;

    v_seats_left     NUMBER;
    v_graded_count   NUMBER;
    v_total_score    NUMBER;
    v_avg_score      NUMBER;
    v_count_a        NUMBER;
    v_count_b        NUMBER;
    v_count_c        NUMBER;
    v_count_d        NUMBER;
    v_count_f        NUMBER;
    
    v_dept_total_courses NUMBER := 0;
    v_dept_total_graded  NUMBER := 0;
BEGIN
    DBMS_OUTPUT.PUT_LINE('====================================================================');
    DBMS_OUTPUT.PUT_LINE('REGISTRAR COURSE REPORT - ' || NVL(p_department, 'ALL DEPARTMENTS'));
    DBMS_OUTPUT.PUT_LINE('====================================================================');

    FOR r_course IN c_courses LOOP
        v_dept_total_courses := v_dept_total_courses + 1;
        v_seats_left := fn_seats_left(r_course.course_id);
        
        -- Reset counters for this course
        v_graded_count := 0;
        v_total_score := 0;
        v_count_a := 0;
        v_count_b := 0;
        v_count_c := 0;
        v_count_d := 0;
        v_count_f := 0;

        -- Inner loop over enrollments
        FOR r_enr IN c_enrollments(r_course.course_id) LOOP
            IF r_enr.score IS NOT NULL THEN
                v_graded_count := v_graded_count + 1;
                v_total_score := v_total_score + r_enr.score;
                
                -- Count grade distributions using CASE logic or conditional checks
                IF r_enr.grade = 'A' THEN v_count_a := v_count_a + 1;
                ELSIF r_enr.grade = 'B' THEN v_count_b := v_count_b + 1;
                ELSIF r_enr.grade = 'C' THEN v_count_c := v_count_c + 1;
                ELSIF r_enr.grade = 'D' THEN v_count_d := v_count_d + 1;
                ELSIF r_enr.grade = 'F' THEN v_count_f := v_count_f + 1;
                END IF;
            END IF;
        END LOOP;

        IF v_graded_count > 0 THEN
            v_avg_score := ROUND(v_total_score / v_graded_count, 2);
        ELSE
            v_avg_score := NULL;
        END IF;

        v_dept_total_graded := v_dept_total_graded + v_graded_count;

        -- Print course details
        DBMS_OUTPUT.PUT_LINE('Course: ' || r_course.course_code || ' - ' || r_course.course_name);
        DBMS_OUTPUT.PUT_LINE('Instructor: ' || r_course.instructor || ' | Seats Left: ' || NVL(TO_CHAR(v_seats_left), 'N/A'));
        DBMS_OUTPUT.PUT_LINE('Graded Students: ' || v_graded_count || ' | Avg Score: ' || NVL(TO_CHAR(v_avg_score), 'None'));
        DBMS_OUTPUT.PUT_LINE('Distribution -> A: ' || v_count_a || ', B: ' || v_count_b || ', C: ' || v_count_c || ', D: ' || v_count_d || ', F: ' || v_count_f);
        DBMS_OUTPUT.PUT_LINE('--------------------------------------------------------------------');
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('DEPARTMENT SUMMARY: Total Courses: ' || v_dept_total_courses || ' | Total Graded Scores Processed: ' || v_dept_total_graded);
    DBMS_OUTPUT.PUT_LINE('====================================================================');
END pr_course_report;
/


-- Test Execution Blocks (Task 3.1 & 3.2 requirements)
DECLARE
    v_changed_def   NUMBER;
    v_unchanged_def NUMBER;
    v_changed_named NUMBER;
    v_unchanged_named NUMBER;
BEGIN
    -- Call 1: Default parameter (p_min_graded => 1)
    pr_recalculate_all_gpas(p_changed => v_changed_def, p_unchanged => v_unchanged_def);
    DBMS_OUTPUT.PUT_LINE('Default (min=1) -> Changed: ' || v_changed_def || ', Unchanged: ' || v_unchanged_def);

    -- Call 2: Named notation with p_min_graded => 3
    pr_recalculate_all_gpas(p_min_graded => 3, p_changed => v_changed_named, p_unchanged => v_unchanged_named);
    DBMS_OUTPUT.PUT_LINE('Named (min=3)   -> Changed: ' || v_changed_named || ', Unchanged: ' || v_unchanged_named);
END;
/

-- Test course report calls
BEGIN
    -- Positional notation for 'Computer Science'
    pr_course_report('Computer Science');
    
    -- Named notation for 'English'
    pr_course_report(p_department => 'English');
    
    -- No argument (all departments)
    pr_course_report();
END;
/

-- =====================================================================
-- Phase 4: Registration Day Integration Test
-- AUCA Registrar Module - Procedures and Functions
-- Author: Umwali Karima Belyse | ID: 28963
-- =====================================================================
SET SERVEROUTPUT ON;

DECLARE
    v_msg        VARCHAR2(200);
    v_old_gpa    NUMBER;
    v_new_gpa    NUMBER;
    v_enr_id     NUMBER;
BEGIN
    DBMS_OUTPUT.PUT_LINE('====================================================');
    DBMS_OUTPUT.PUT_LINE('STARTING REGISTRATION DAY INTEGRATION TEST');
    DBMS_OUTPUT.PUT_LINE('====================================================');

    -- Step 1: Test conditions
    UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
    UPDATE courses SET max_students = 3 WHERE course_id = 115;
    COMMIT; -- Commit test conditions so subsequent calls evaluate them correctly

    -- Step 2: Enrollment requests processed via cursor loop over union data
    FOR r IN (
        SELECT 1010 AS s_id, 103 AS c_id FROM dual UNION ALL
        SELECT 1001, 101 FROM dual UNION ALL
        SELECT 1016, 110 FROM dual UNION ALL
        SELECT 1049, 104 FROM dual UNION ALL
        SELECT 1020, 115 FROM dual UNION ALL
        SELECT 9999, 101 FROM dual UNION ALL
        SELECT 1030, 999 FROM dual
    ) LOOP
        pr_enroll_student(r.s_id, r.c_id, v_msg);
        DBMS_OUTPUT.PUT_LINE('T-Enrollment -> ' || v_msg);
    END LOOP;

    -- Step 3: Record scores
    -- T8: Score 87.3 for student 1010 in course 103 (dynamically found)
    BEGIN
        SELECT enrollment_id INTO v_enr_id 
        FROM enrollments 
        WHERE student_id = 1010 AND course_id = 103 AND ROWNUM = 1;
        
        pr_record_score(v_enr_id, 87.3, v_msg);
        DBMS_OUTPUT.PUT_LINE('T8 Score (1010 in 103): ' || v_msg);
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            DBMS_OUTPUT.PUT_LINE('T8 Score (1010 in 103): Enrollment not found');
    END;

    -- T9: Score 91.2 for enrollment 3
    pr_record_score(3, 91.2, v_msg);
    DBMS_OUTPUT.PUT_LINE('T9 Score (ID 3): ' || v_msg);

    -- T10: Score 105 for enrollment 5
    pr_record_score(5, 105, v_msg);
    DBMS_OUTPUT.PUT_LINE('T10 Score (ID 5): ' || v_msg);

    -- T11: Score 80 for enrollment 9999
    pr_record_score(9999, 80, v_msg);
    DBMS_OUTPUT.PUT_LINE('T11 Score (ID 9999): ' || v_msg);

    -- Step 4: GPA Recalculation for students 1001 and 1010
    pr_recalculate_gpa(1001, v_old_gpa, v_new_gpa);
    DBMS_OUTPUT.PUT_LINE('T12 GPA Recalc 1001 -> Old: ' || v_old_gpa || ', New: ' || v_new_gpa);

    pr_recalculate_gpa(1010, v_old_gpa, v_new_gpa);
    DBMS_OUTPUT.PUT_LINE('T13 GPA Recalc 1010 -> Old: ' || v_old_gpa || ', New: ' || v_new_gpa);

    -- Step 5: Departmental Report for Computer Science
    pr_course_report('Computer Science');

    -- Step 6: Verification - Log summary for this run
    DBMS_OUTPUT.PUT_LINE('====================================================');
    DBMS_OUTPUT.PUT_LINE('T14 REGISTRAR LOG ACTION COUNTS FOR THIS RUN:');
    FOR r_log IN (
        SELECT action, COUNT(*) AS cnt 
        FROM registrar_log 
        GROUP BY action 
        ORDER BY action
    ) LOOP
        DBMS_OUTPUT.PUT_LINE('Action: ' || r_log.action || ' | Count: ' || r_log.cnt);
    END LOOP;
    DBMS_OUTPUT.PUT_LINE('====================================================');

    -- Step 7: Clean up with ROLLBACK
    ROLLBACK;
    DBMS_OUTPUT.PUT_LINE('T15 Integration test completed and rolled back successfully.');
END;
/
