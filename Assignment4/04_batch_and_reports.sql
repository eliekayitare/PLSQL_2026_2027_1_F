-- ===========================================
-- PHASE 3: Batch Processing and Reports with Cursors
-- Script : 04_batch_and_reports.sql
-- Author : Nsabimana Gervais | ID: 29193
-- ===========================================
SET SERVEROUTPUT ON;
SET LINESIZE 200;
SET PAGESIZE 100;
-- ===========================================
-- PROCEDURE: pr_recalculate_all_gpas
-- Purpose  : Iterates over active students and recalculates GPAs in batch
-- Params   : p_min_graded IN NUMBER DEFAULT 1, p_changed OUT NUMBER, p_unchanged OUT NUMBER
-- Rules    : R7, R8, R9
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_recalculate_all_gpas(
        p_min_graded IN NUMBER DEFAULT 1,
        p_changed OUT NUMBER,
        p_unchanged OUT NUMBER
    ) IS v_old NUMBER;
v_new NUMBER;
v_graded_count NUMBER;
BEGIN p_changed := 0;
p_unchanged := 0;
-- Explicit cursor loop over all active students
FOR r IN (
    SELECT student_id
    FROM students
    WHERE status = 'Active'
) LOOP -- Check if student has at least p_min_graded graded courses
SELECT COUNT(*) INTO v_graded_count
FROM enrollments
WHERE student_id = r.student_id
    AND score IS NOT NULL;
IF v_graded_count >= p_min_graded THEN v_old := 0;
v_new := 0;
-- Call Phase 2 procedure to recalculate GPA
pr_recalculate_gpa(r.student_id, v_old, v_new);
IF v_old = v_new THEN p_unchanged := p_unchanged + 1;
ELSE p_changed := p_changed + 1;
END IF;
END IF;
END LOOP;
END pr_recalculate_all_gpas;
/ -- ===========================================
-- PROCEDURE: pr_course_report
-- Purpose  : Prints course details, instructor, seats left, and grade distributions
-- Params   : p_department IN VARCHAR2 DEFAULT NULL
-- Rules    : R3, R6, R8
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_course_report(p_department IN VARCHAR2 DEFAULT NULL) IS -- Explicit outer cursor over courses
    CURSOR c_courses IS
SELECT course_id,
    course_code,
    course_name,
    instructor,
    department
FROM courses
WHERE p_department IS NULL
    OR department = p_department;
-- Explicit inner cursor with a parameter over enrollments for a specific course
CURSOR c_enrollments(p_cid NUMBER) IS
SELECT score,
    grade
FROM enrollments
WHERE course_id = p_cid;
v_seats NUMBER;
v_graded_count NUMBER;
v_avg_score NUMBER;
v_cnt_a NUMBER;
v_cnt_b NUMBER;
v_cnt_c NUMBER;
v_cnt_d NUMBER;
v_cnt_f NUMBER;
v_dept_total NUMBER := 0;
BEGIN DBMS_OUTPUT.PUT_LINE(RPAD('=', 80, '='));
DBMS_OUTPUT.PUT_LINE('AUCA REGISTRAR MODULE - COURSE REPORT');
DBMS_OUTPUT.PUT_LINE(
    'Department Filter: ' || NVL(p_department, 'ALL DEPARTMENTS')
);
DBMS_OUTPUT.PUT_LINE(RPAD('=', 80, '='));
FOR rec IN c_courses LOOP v_seats := fn_seats_left(rec.course_id);
v_graded_count := 0;
v_avg_score := 0;
v_cnt_a := 0;
v_cnt_b := 0;
v_cnt_c := 0;
v_cnt_d := 0;
v_cnt_f := 0;
-- Get aggregate stats for the course
SELECT COUNT(score),
    AVG(score) INTO v_graded_count,
    v_avg_score
FROM enrollments
WHERE course_id = rec.course_id
    AND score IS NOT NULL;
-- Inner cursor loop for letter grade distributions
FOR enr IN c_enrollments(rec.course_id) LOOP IF enr.grade = 'A' THEN v_cnt_a := v_cnt_a + 1;
ELSIF enr.grade = 'B' THEN v_cnt_b := v_cnt_b + 1;
ELSIF enr.grade = 'C' THEN v_cnt_c := v_cnt_c + 1;
ELSIF enr.grade = 'D' THEN v_cnt_d := v_cnt_d + 1;
ELSIF enr.grade = 'F' THEN v_cnt_f := v_cnt_f + 1;
END IF;
END LOOP;
-- Print formatted course summary line
DBMS_OUTPUT.PUT_LINE(
    'Course     : ' || rec.course_code || ' - ' || rec.course_name
);
DBMS_OUTPUT.PUT_LINE(
    'Instructor : ' || NVL(rec.instructor, 'TBA') || ' | Seats Left: ' || v_seats
);
DBMS_OUTPUT.PUT_LINE(
    'Graded     : ' || v_graded_count || ' | Avg Score : ' || ROUND(NVL(v_avg_score, 0), 2)
);
DBMS_OUTPUT.PUT_LINE(
    'Grades     : A:' || v_cnt_a || ' | B:' || v_cnt_b || ' | C:' || v_cnt_c || ' | D:' || v_cnt_d || ' | F:' || v_cnt_f
);
DBMS_OUTPUT.PUT_LINE(RPAD('-', 80, '-'));
v_dept_total := v_dept_total + 1;
END LOOP;
DBMS_OUTPUT.PUT_LINE('Total Courses Reported: ' || v_dept_total);
DBMS_OUTPUT.PUT_LINE(RPAD('=', 80, '='));
END pr_course_report;
/ -- ===========================================
-- TEST BLOCK FOR PHASE 3
-- ===========================================
DECLARE v_chg NUMBER;
v_unchg NUMBER;
BEGIN DBMS_OUTPUT.PUT_LINE('--- TESTING BATCH GPA RECALCULATION ---');
pr_recalculate_all_gpas(
    p_min_graded => 1,
    p_changed => v_chg,
    p_unchanged => v_unchg
);
DBMS_OUTPUT.PUT_LINE(
    'Batch GPA (min 1 graded) - Changed: ' || v_chg || ', Unchanged: ' || v_unchg
);
DBMS_OUTPUT.PUT_LINE(CHR(10) || '--- TESTING COURSE REPORT ---');
pr_course_report('Computer Science');
END;
/