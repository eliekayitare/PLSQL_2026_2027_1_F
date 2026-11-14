-- ===========================================
-- PHASE 3: BATCH PROCESSING AND REPORTS
-- Student: Cyuzuzo Lydivine | ID: 29670
-- ===========================================

SET SERVEROUTPUT ON;

-- ===========================================
-- PROCEDURE: pr_recalculate_all_gpas
-- Purpose : Recalculates GPAs for qualifying Active students
-- Params  : p_min_graded IN NUMBER DEFAULT 1,
--           p_changed OUT NUMBER, p_unchanged OUT NUMBER
-- Returns : Counts through OUT parameters
-- Rules   : R7, R8, R9
-- Author  : Cyuzuzo Lydivine | ID: 29670
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_recalculate_all_gpas (
    p_min_graded IN NUMBER DEFAULT 1,
    p_changed   OUT NUMBER,
    p_unchanged OUT NUMBER
)
IS
    CURSOR c_active_students IS
        SELECT s.student_id
        FROM students s
        WHERE s.status = 'Active'
          AND (SELECT COUNT(*)
               FROM enrollments e
               WHERE e.student_id = s.student_id
                 AND e.score IS NOT NULL) >= p_min_graded;

    v_old_gpa students.gpa%TYPE;
    v_new_gpa students.gpa%TYPE;
BEGIN
    p_changed := 0;
    p_unchanged := 0;

    FOR student_rec IN c_active_students LOOP
        pr_recalculate_gpa(student_rec.student_id, v_old_gpa, v_new_gpa);

        IF NVL(v_old_gpa, -1) <> NVL(v_new_gpa, -1) THEN
            p_changed := p_changed + 1;
        ELSE
            p_unchanged := p_unchanged + 1;
        END IF;
    END LOOP;
END;
/

-- Test the procedure with default and named notation.
DECLARE
    v_changed NUMBER;
    v_unchanged NUMBER;
BEGIN
    pr_recalculate_all_gpas(
        p_changed => v_changed,
        p_unchanged => v_unchanged
    );
    DBMS_OUTPUT.PUT_LINE('Default minimum: changed=' || v_changed ||
                         ', unchanged=' || v_unchanged);

    pr_recalculate_all_gpas(
        p_min_graded => 3,
        p_changed => v_changed,
        p_unchanged => v_unchanged
    );
    DBMS_OUTPUT.PUT_LINE('Minimum 3 graded courses: changed=' || v_changed ||
                         ', unchanged=' || v_unchanged);
END;
/

-- ===========================================
-- PROCEDURE: pr_course_report
-- Purpose : Prints course enrollment and grade statistics by department
-- Params  : p_department IN VARCHAR2 DEFAULT NULL
-- Returns : Report through DBMS_OUTPUT
-- Rules   : R3, R6, R9
-- Author  : Cyuzuzo Lydivine | ID: 29670
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_course_report (
    p_department IN VARCHAR2 DEFAULT NULL
)
IS
    -- Explicit outer cursor: courses in the selected department.
    CURSOR c_courses IS
        SELECT course_id, course_code, course_name, instructor
        FROM courses
        WHERE p_department IS NULL
           OR department = p_department
        ORDER BY course_code;

    -- Parameter cursor: enrollments belonging to one course.
    CURSOR c_enrollments (p_course_id courses.course_id%TYPE) IS
        SELECT score, grade
        FROM enrollments
        WHERE course_id = p_course_id;

    v_course_id courses.course_id%TYPE;
    v_course_code courses.course_code%TYPE;
    v_course_name courses.course_name%TYPE;
    v_instructor courses.instructor%TYPE;
    v_graded NUMBER;
    v_total_score NUMBER;
    v_average NUMBER;
    v_a NUMBER;
    v_b NUMBER;
    v_c NUMBER;
    v_d NUMBER;
    v_f NUMBER;
    v_course_count NUMBER := 0;
    v_department_graded_total NUMBER := 0;
BEGIN
    DBMS_OUTPUT.PUT_LINE('===========================================');
    DBMS_OUTPUT.PUT_LINE('COURSE REPORT: ' || NVL(p_department, 'ALL DEPARTMENTS'));
    DBMS_OUTPUT.PUT_LINE('===========================================');

    -- OPEN, FETCH and CLOSE are explicitly used for the outer cursor.
    OPEN c_courses;
    LOOP
        FETCH c_courses INTO
            v_course_id, v_course_code, v_course_name, v_instructor;
        EXIT WHEN c_courses%NOTFOUND;

        v_course_count := v_course_count + 1;
        v_graded := 0;
        v_total_score := 0;
        v_a := 0;
        v_b := 0;
        v_c := 0;
        v_d := 0;
        v_f := 0;

        -- Count graded enrollments and grade categories inside the inner loop.
        FOR enrollment_rec IN c_enrollments(v_course_id) LOOP
            IF enrollment_rec.score IS NOT NULL THEN
                v_graded := v_graded + 1;
                v_total_score := v_total_score + enrollment_rec.score;

                CASE enrollment_rec.grade
                    WHEN 'A' THEN v_a := v_a + 1;
                    WHEN 'B' THEN v_b := v_b + 1;
                    WHEN 'C' THEN v_c := v_c + 1;
                    WHEN 'D' THEN v_d := v_d + 1;
                    WHEN 'F' THEN v_f := v_f + 1;
                    ELSE NULL;
                END CASE;
            END IF;
        END LOOP;

        IF v_graded > 0 THEN
            v_average := ROUND(v_total_score / v_graded, 2);
        ELSE
            v_average := NULL;
        END IF;

        DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_code || ' - ' || v_course_name);
        DBMS_OUTPUT.PUT_LINE('Instructor: ' || NVL(v_instructor, 'Not assigned'));
        DBMS_OUTPUT.PUT_LINE('Seats left: ' || fn_seats_left(v_course_id));
        DBMS_OUTPUT.PUT_LINE('Number graded: ' || v_graded);
        DBMS_OUTPUT.PUT_LINE('Average score: ' || NVL(TO_CHAR(v_average), 'N/A'));
        DBMS_OUTPUT.PUT_LINE('Grades A=' || v_a || ', B=' || v_b ||
                             ', C=' || v_c || ', D=' || v_d || ', F=' || v_f);
        DBMS_OUTPUT.PUT_LINE('-------------------------------------------');

        v_department_graded_total := v_department_graded_total + v_graded;
    END LOOP;
    CLOSE c_courses;

    DBMS_OUTPUT.PUT_LINE('Courses listed: ' || v_course_count);
    DBMS_OUTPUT.PUT_LINE('Total graded enrollments: ' || v_department_graded_total);
    DBMS_OUTPUT.PUT_LINE('===========================================');
END;
/

-- Required calls: positional, named and default notation.
BEGIN
    pr_course_report('Computer Science');
    pr_course_report(p_department => 'English');
    pr_course_report;
END;
/
