-- =========================================================
-- Assignment 4: Registrar Module
-- Script  : 04_batch_and_reports.sql (Phase 3: batch and reports)
-- Author  : Kamikazi Carmen Mignonne | ID: 28848
-- =========================================================

-- ===========================================
-- PROCEDURE: pr_recalculate_all_gpas
-- Purpose : recalculates the GPA of every Active student who has
--           at least p_min_graded graded courses
-- Params  : p_min_graded IN  NUMBER DEFAULT 1
--           p_changed    OUT NUMBER (how many GPAs changed)
--           p_unchanged  OUT NUMBER (how many stayed the same)
-- Rules   : R7, R8 (through pr_recalculate_gpa)
--           (R9: no COMMIT or ROLLBACK here)
-- Author  : Kamikazi Carmen Mignonne | ID: 28848
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_recalculate_all_gpas (
    p_min_graded IN  NUMBER DEFAULT 1,
    p_changed    OUT NUMBER,
    p_unchanged  OUT NUMBER
)
IS
    v_old students.gpa%TYPE;
    v_new students.gpa%TYPE;
BEGIN
    p_changed   := 0;
    p_unchanged := 0;

    FOR rec IN (SELECT s.student_id,
                       (SELECT COUNT(*)
                        FROM   enrollments e
                        WHERE  e.student_id = s.student_id
                        AND    e.score IS NOT NULL) AS graded_count
                FROM   students s
                WHERE  s.status = 'Active'
                ORDER  BY s.student_id)
    LOOP
        IF rec.graded_count >= p_min_graded THEN
            pr_recalculate_gpa(rec.student_id, v_old, v_new);

            IF NVL(v_old, -1) <> NVL(v_new, -1) THEN
                p_changed := p_changed + 1;
            ELSE
                p_unchanged := p_unchanged + 1;
            END IF;
        END IF;
    END LOOP;
END pr_recalculate_all_gpas;
/
-- Test: default call, then named notation. Each run is rolled back
-- so both calls start from the same data.
SET SERVEROUTPUT ON

-- Call 1: default p_min_graded (=1), OUT parameters by name
DECLARE
    v_changed   NUMBER;
    v_unchanged NUMBER;
BEGIN
    pr_recalculate_all_gpas(p_changed   => v_changed,
                            p_unchanged => v_unchanged);
    DBMS_OUTPUT.PUT_LINE('Default (min 1): changed=' || v_changed
                         || ', unchanged=' || v_unchanged);
END;
/

SELECT log_id, action, student_id, details
FROM   registrar_log
ORDER  BY log_id;

ROLLBACK;

-- Call 2: named notation with p_min_graded => 3
DECLARE
    v_changed   NUMBER;
    v_unchanged NUMBER;
BEGIN
    pr_recalculate_all_gpas(p_min_graded => 3,
                            p_changed    => v_changed,
                            p_unchanged  => v_unchanged);
    DBMS_OUTPUT.PUT_LINE('Named (min 3)  : changed=' || v_changed
                         || ', unchanged=' || v_unchanged);
END;
/

SELECT log_id, action, student_id, details
FROM   registrar_log
ORDER  BY log_id;

ROLLBACK;

SELECT (SELECT COUNT(*) FROM registrar_log)                  AS log_rows_after_rollback,
       (SELECT gpa FROM students WHERE student_id = 1050)    AS gpa_1050_after_rollback
FROM   dual;


-- ===========================================
-- PROCEDURE: pr_course_report
-- Purpose : prints a report per course (instructor, seats left,
--           graded count, average score, grade distribution)
--           and a department total
-- Params  : p_department IN VARCHAR2 DEFAULT NULL
--           (NULL means all departments)
-- Rules   : R3 (through fn_seats_left), R6 (through fn_letter_grade)
--           (R9: no COMMIT or ROLLBACK here; the report reads data only)
-- Author  : Kamikazi Carmen Mignonne | ID: 28848
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_course_report (
    p_department IN VARCHAR2 DEFAULT NULL
)
IS
    -- Outer cursor: courses of the department (or all)
    CURSOR c_courses IS
        SELECT course_id, course_code, course_name, instructor
        FROM   courses
        WHERE  p_department IS NULL
           OR  department = p_department
        ORDER  BY course_code;

    -- Inner cursor with a parameter: enrollments of one course
    CURSOR c_enr (p_course_id courses.course_id%TYPE) IS
        SELECT score
        FROM   enrollments
        WHERE  course_id = p_course_id;

    v_course  c_courses%ROWTYPE;

    v_graded  NUMBER;
    v_sum     NUMBER;
    v_a       NUMBER;
    v_b       NUMBER;
    v_c       NUMBER;
    v_d       NUMBER;
    v_f       NUMBER;

    v_tot_courses NUMBER := 0;
    v_tot_graded  NUMBER := 0;
    v_tot_sum     NUMBER := 0;
BEGIN
    DBMS_OUTPUT.PUT_LINE('===== COURSE REPORT: '
                         || NVL(p_department, 'ALL DEPARTMENTS') || ' =====');

    OPEN c_courses;
    LOOP
        FETCH c_courses INTO v_course;
        EXIT WHEN c_courses%NOTFOUND;

        v_graded := 0; v_sum := 0;
        v_a := 0; v_b := 0; v_c := 0; v_d := 0; v_f := 0;

        FOR e IN c_enr(v_course.course_id) LOOP
            IF e.score IS NOT NULL THEN
                v_graded := v_graded + 1;
                v_sum    := v_sum + e.score;

                CASE fn_letter_grade(e.score)
                    WHEN 'A' THEN v_a := v_a + 1;
                    WHEN 'B' THEN v_b := v_b + 1;
                    WHEN 'C' THEN v_c := v_c + 1;
                    WHEN 'D' THEN v_d := v_d + 1;
                    WHEN 'F' THEN v_f := v_f + 1;
                    ELSE NULL;
                END CASE;
            END IF;
        END LOOP;

        DBMS_OUTPUT.PUT_LINE(v_course.course_code || ' - ' || v_course.course_name
                             || ' | Instructor: ' || NVL(v_course.instructor, 'n/a'));
        DBMS_OUTPUT.PUT_LINE('   Seats left: ' || fn_seats_left(v_course.course_id)
                             || ' | Graded: ' || v_graded
                             || ' | Average: ' ||
                             CASE WHEN v_graded > 0
                                  THEN TO_CHAR(ROUND(v_sum / v_graded, 2), 'FM990.00')
                                  ELSE 'n/a' END);
        DBMS_OUTPUT.PUT_LINE('   Grades -> A:' || v_a || ' B:' || v_b
                             || ' C:' || v_c || ' D:' || v_d || ' F:' || v_f);

        v_tot_courses := v_tot_courses + 1;
        v_tot_graded  := v_tot_graded + v_graded;
        v_tot_sum     := v_tot_sum + v_sum;
    END LOOP;
    CLOSE c_courses;

    DBMS_OUTPUT.PUT_LINE('-----');
    DBMS_OUTPUT.PUT_LINE('TOTAL ' || NVL(p_department, 'ALL DEPARTMENTS')
                         || ': ' || v_tot_courses || ' courses, '
                         || v_tot_graded || ' graded enrollments, average '
                         || CASE WHEN v_tot_graded > 0
                                 THEN TO_CHAR(ROUND(v_tot_sum / v_tot_graded, 2), 'FM990.00')
                                 ELSE 'n/a' END);
END pr_course_report;
/
-- Test: positional, named and no-argument calls
SET SERVEROUTPUT ON

BEGIN
    pr_course_report('Computer Science');          
END;
/

BEGIN
    pr_course_report(p_department => 'English');  
END;
/

BEGIN
    pr_course_report;                              
END;
/
--all gpas summary
SET SERVEROUTPUT ON

DECLARE
    v_changed   NUMBER;
    v_unchanged NUMBER;
BEGIN
    pr_recalculate_all_gpas(p_changed => v_changed, p_unchanged => v_unchanged);
    DBMS_OUTPUT.PUT_LINE('Default (min 1): changed=' || v_changed
                         || ', unchanged=' || v_unchanged);
    ROLLBACK;

    pr_recalculate_all_gpas(p_min_graded => 3,
                            p_changed    => v_changed,
                            p_unchanged  => v_unchanged);
    DBMS_OUTPUT.PUT_LINE('Named (min 3)  : changed=' || v_changed
                         || ', unchanged=' || v_unchanged);
    ROLLBACK;
END;
/