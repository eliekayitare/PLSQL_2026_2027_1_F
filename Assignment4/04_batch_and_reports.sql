-- ===========================================
-- SCRIPT  : 04_batch_and_reports.sql
-- Phase   : 3 - Batch Processing and Reports with Cursors (20 pts)
-- Purpose : bulk GPA recalculation and the department course report
-- Rules   : R7, R8
-- Author  : GIRUMUGISHA UWURUKUNDO Leonce | ID: 20251SEN473
-- ===========================================
-- R9: nothing here COMMITs or ROLLBACKs inside a procedure. The
-- test blocks at the bottom do ROLLBACK, because the caller is
-- allowed to decide and the baseline must survive the test.
-- ===========================================

SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200
SET PAGESIZE 400
SET FEEDBACK ON
SET VERIFY OFF

COLUMN object_name FORMAT A24 HEADING 'OBJECT'
COLUMN status      FORMAT A10 HEADING 'STATUS'


-- ===========================================
-- PROCEDURE: pr_recalculate_all_gpas
-- Purpose : recalculates the GPA of every Active student who has
--           at least p_min_graded graded courses
-- Params  : p_min_graded IN  NUMBER  DEFAULT 1
--           p_changed    OUT NUMBER  (GPAs that changed)
--           p_unchanged  OUT NUMBER  (GPAs that did not)
-- Rules   : R7, R8 (through pr_recalculate_gpa)
-- Author  : GIRUMUGISHA UWURUKUNDO Leonce | ID: 20251SEN473
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_recalculate_all_gpas (
    p_min_graded IN  NUMBER DEFAULT 1,
    p_changed    OUT NUMBER,
    p_unchanged  OUT NUMBER
)
IS
    v_old_gpa students.gpa%TYPE;
    v_new_gpa students.gpa%TYPE;
BEGIN
    p_changed   := 0;
    p_unchanged := 0;

    FOR r IN (SELECT s.student_id,
                     (SELECT COUNT(*)
                      FROM   enrollments e
                      WHERE  e.student_id = s.student_id
                      AND    e.score IS NOT NULL) AS graded
              FROM   students s
              WHERE  UPPER(s.status) = 'ACTIVE')
    LOOP
        IF r.graded >= p_min_graded THEN
            pr_recalculate_gpa(r.student_id, v_old_gpa, v_new_gpa);

            IF NVL(v_old_gpa, -1) <> NVL(v_new_gpa, -1) THEN
                p_changed := p_changed + 1;
            ELSE
                p_unchanged := p_unchanged + 1;
            END IF;
        END IF;
    END LOOP;
END pr_recalculate_all_gpas;
/


-- ===========================================
-- PROCEDURE: pr_course_report
-- Purpose : prints a course-by-course report for one department
-- Params  : p_department IN VARCHAR2 DEFAULT NULL (NULL = all)
-- Rules   : R3 (seats via fn_seats_left), R6 (grades via fn_letter_grade)
-- Author  : GIRUMUGISHA UWURUKUNDO Leonce | ID: 20251SEN473
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_course_report (
    p_department IN VARCHAR2 DEFAULT NULL
)
IS
    CURSOR c_course IS
        SELECT course_id, course_code, course_name, instructor
        FROM   courses
        WHERE  p_department IS NULL
        OR     UPPER(department) = UPPER(p_department)
        ORDER  BY course_code;

    CURSOR c_enr (p_course_id courses.course_id%TYPE) IS
        SELECT score
        FROM   enrollments
        WHERE  course_id = p_course_id
        AND    UPPER(status) = 'ACTIVE';

    v_course_id  courses.course_id%TYPE;
    v_code       courses.course_code%TYPE;
    v_name       courses.course_name%TYPE;
    v_instructor courses.instructor%TYPE;
    v_score      enrollments.score%TYPE;
    v_seats      NUMBER;

    v_course_enr    NUMBER;
    v_course_graded NUMBER;
    v_course_sum    NUMBER;
    v_a NUMBER;
    v_b NUMBER;
    v_c NUMBER;
    v_d NUMBER;
    v_f NUMBER;

    v_tot_courses NUMBER := 0;
    v_tot_enr     NUMBER := 0;
    v_tot_graded  NUMBER := 0;
    v_tot_sum     NUMBER := 0;
BEGIN
    DBMS_OUTPUT.PUT_LINE('Course report: ' || NVL(p_department, 'ALL DEPARTMENTS'));
    DBMS_OUTPUT.PUT_LINE(RPAD('COURSE', 9) || ' ' || RPAD('NAME', 30) || ' ' ||
                         RPAD('INSTRUCTOR', 18) ||
                         ' SEATS  ENR  GRD    AVG   A  B  C  D  F');
    DBMS_OUTPUT.PUT_LINE(RPAD('-', 110, '-'));

    OPEN c_course;
    LOOP
        FETCH c_course INTO v_course_id, v_code, v_name, v_instructor;
        EXIT WHEN c_course%NOTFOUND;

        v_course_enr    := 0;
        v_course_graded := 0;
        v_course_sum    := 0;
        v_a := 0;
        v_b := 0;
        v_c := 0;
        v_d := 0;
        v_f := 0;

        OPEN c_enr(v_course_id);
        LOOP
            FETCH c_enr INTO v_score;
            EXIT WHEN c_enr%NOTFOUND;

            v_course_enr := v_course_enr + 1;

            IF v_score IS NOT NULL THEN
                v_course_graded := v_course_graded + 1;
                v_course_sum    := v_course_sum + v_score;

                CASE fn_letter_grade(v_score)
                    WHEN 'A' THEN v_a := v_a + 1;
                    WHEN 'B' THEN v_b := v_b + 1;
                    WHEN 'C' THEN v_c := v_c + 1;
                    WHEN 'D' THEN v_d := v_d + 1;
                    WHEN 'F' THEN v_f := v_f + 1;
                    ELSE NULL;
                END CASE;
            END IF;
        END LOOP;
        CLOSE c_enr;

        v_seats := fn_seats_left(v_course_id);

        DBMS_OUTPUT.PUT_LINE(
            RPAD(v_code, 9) || ' ' ||
            RPAD(SUBSTR(v_name, 1, 30), 30) || ' ' ||
            RPAD(NVL(v_instructor, '(none)'), 18) ||
            LPAD(NVL(TO_CHAR(v_seats), '--'), 6) ||
            LPAD(v_course_enr, 5) ||
            LPAD(v_course_graded, 5) ||
            LPAD(NVL(TO_CHAR(ROUND(v_course_sum / NULLIF(v_course_graded, 0), 2)), 'n/a'), 7) ||
            LPAD(v_a, 4) || LPAD(v_b, 3) || LPAD(v_c, 3) ||
            LPAD(v_d, 3) || LPAD(v_f, 3));

        v_tot_courses := v_tot_courses + 1;
        v_tot_enr     := v_tot_enr + v_course_enr;
        v_tot_graded  := v_tot_graded + v_course_graded;
        v_tot_sum     := v_tot_sum + v_course_sum;
    END LOOP;
    CLOSE c_course;

    DBMS_OUTPUT.PUT_LINE(RPAD('-', 110, '-'));
    DBMS_OUTPUT.PUT_LINE(
        'TOTAL ' || NVL(p_department, 'ALL DEPARTMENTS') ||
        ': courses ' || v_tot_courses ||
        ', enrollments ' || v_tot_enr ||
        ', graded ' || v_tot_graded ||
        ', avg ' || NVL(TO_CHAR(ROUND(v_tot_sum / NULLIF(v_tot_graded, 0), 2)), 'n/a'));
END pr_course_report;
/


-- ---------------------------------------------------------------
-- 3.3  Test: pr_recalculate_all_gpas, twice
-- ---------------------------------------------------------------
-- Each call ends in ROLLBACK. Without it the first call would fix
-- every drifting GPA and the second call would have nothing left
-- to change, making the two counts incomparable.

DECLARE
    v_changed   NUMBER;
    v_unchanged NUMBER;
BEGIN
    pr_recalculate_all_gpas(p_changed   => v_changed,
                            p_unchanged => v_unchanged);

    DBMS_OUTPUT.PUT_LINE('default p_min_graded: changed ' || v_changed ||
                         ', unchanged ' || v_unchanged);
    ROLLBACK;
END;
/

DECLARE
    v_changed   NUMBER;
    v_unchanged NUMBER;
BEGIN
    pr_recalculate_all_gpas(p_min_graded => 3,
                            p_changed    => v_changed,
                            p_unchanged  => v_unchanged);

    DBMS_OUTPUT.PUT_LINE('p_min_graded = 3: changed ' || v_changed ||
                         ', unchanged ' || v_unchanged);
    ROLLBACK;
END;
/


-- ---------------------------------------------------------------
-- 3.4  Test: pr_course_report, three notations
-- ---------------------------------------------------------------
BEGIN
    pr_course_report('Computer Science');          -- positional
END;
/

BEGIN
    pr_course_report(p_department => 'English');   -- named
END;
/

BEGIN
    pr_course_report;                              -- no argument
END;
/


-- Both procedures must report VALID.
SELECT object_name, status
FROM   user_objects
WHERE  object_type = 'PROCEDURE'
AND    object_name IN ('PR_RECALCULATE_ALL_GPAS', 'PR_COURSE_REPORT')
ORDER  BY object_name;
