-- ===========================================
-- SCRIPT  : 05_report_pkg.sql
-- Phase   : 4 - Reporting package
-- Purpose : printable reports built on cursors; seats, letter grades
--           and tuition come from reg_util_pkg, never from repeated
--           logic
-- Objects : package REPORT_PKG (specification and body)
-- Rules   : R3, R6, R10 (read-only)
-- Author  : GIRUMUGISHA UWURUKUNDO Leonce | ID: 20251SEN473
-- ===========================================
-- No report writes to the database. The report package calls only
-- reg_util_pkg functions, all of which are DML-free.
-- ===========================================

SET ECHO ON
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200
SET PAGESIZE 300
SET FEEDBACK ON
SET VERIFY OFF


-- ===========================================
-- PACKAGE : report_pkg
-- Purpose : course capacity/grade report (R3, R6) and tuition
--           statement (R10)
-- Public  : course_report (p_department, default NULL = all),
--           tuition_report (no parameters)
-- Author  : GIRUMUGISHA UWURUKUNDO Leonce | ID: 20251SEN473
-- ===========================================
CREATE OR REPLACE PACKAGE report_pkg IS

    -- Capacity, instructor, graded count, average and A-F spread per
    -- course; NULL p_department means every department.
    PROCEDURE course_report (
        p_department IN VARCHAR2 DEFAULT NULL);

    -- R10 statement: Active credits and tuition per student, plus the
    -- institution total.
    PROCEDURE tuition_report;

END report_pkg;
/


CREATE OR REPLACE PACKAGE BODY report_pkg IS

    -- ---------------------------------------
    -- Purpose : prints one line per course of a department, then the
    --           department total
    -- Params  : p_department IN VARCHAR2 DEFAULT NULL (NULL = all)
    -- Rules   : R3 (seats via fn_seats_left), R6 (letters via
    --           fn_letter_grade); read-only
    -- ---------------------------------------
    PROCEDURE course_report (
        p_department IN VARCHAR2
    )
    IS
        -- Outer explicit cursor: the department's courses
        CURSOR c_courses IS
            SELECT course_id, course_code, course_name, instructor
            FROM   courses
            WHERE  p_department IS NULL
               OR  UPPER(department) = UPPER(p_department)
            ORDER  BY course_code;

        -- Inner cursor with a parameter: one course's Active rows
        CURSOR c_enrollments (p_course_id courses.course_id%TYPE) IS
            SELECT score
            FROM   enrollments
            WHERE  course_id = p_course_id
            AND    UPPER(status) =
                   UPPER(reg_constants_pkg.c_status_active);

        v_course       c_courses%ROWTYPE;
        v_score        enrollments.score%TYPE;
        v_grade        VARCHAR2(2);

        v_graded       NUMBER;
        v_sum          NUMBER;
        v_a            NUMBER;
        v_b            NUMBER;
        v_c            NUMBER;
        v_d            NUMBER;
        v_f            NUMBER;

        v_courses      NUMBER := 0;
        v_t_graded     NUMBER := 0;
        v_t_sum        NUMBER := 0;
        v_t_a          NUMBER := 0;
        v_t_b          NUMBER := 0;
        v_t_c          NUMBER := 0;
        v_t_d          NUMBER := 0;
        v_t_f          NUMBER := 0;
    BEGIN
        DBMS_OUTPUT.PUT_LINE(
            '=== Course report: ' ||
            NVL(p_department, 'ALL departments') || ' ===');
        DBMS_OUTPUT.PUT_LINE(
            RPAD('CODE', 10) || RPAD('COURSE', 34) ||
            RPAD('INSTRUCTOR', 26) || LPAD('SEATS', 7) ||
            LPAD('GRADED', 8) || LPAD('AVG', 8) || '  A/B/C/D/F');

        OPEN c_courses;
        LOOP
            FETCH c_courses INTO v_course;
            EXIT WHEN c_courses%NOTFOUND;

            v_courses := v_courses + 1;
            v_graded  := 0;
            v_sum     := 0;
            v_a       := 0;
            v_b       := 0;
            v_c       := 0;
            v_d       := 0;
            v_f       := 0;

            OPEN c_enrollments(v_course.course_id);
            LOOP
                FETCH c_enrollments INTO v_score;
                EXIT WHEN c_enrollments%NOTFOUND;

                IF v_score IS NOT NULL THEN
                    v_graded := v_graded + 1;
                    v_sum    := v_sum + v_score;
                    v_grade  := reg_util_pkg.fn_letter_grade(v_score);
                    CASE v_grade
                        WHEN 'A' THEN v_a := v_a + 1;
                        WHEN 'B' THEN v_b := v_b + 1;
                        WHEN 'C' THEN v_c := v_c + 1;
                        WHEN 'D' THEN v_d := v_d + 1;
                        ELSE          v_f := v_f + 1;
                    END CASE;
                END IF;
            END LOOP;
            CLOSE c_enrollments;

            DBMS_OUTPUT.PUT_LINE(
                RPAD(v_course.course_code, 10) ||
                RPAD(SUBSTR(v_course.course_name, 1, 32), 34) ||
                RPAD(NVL(v_course.instructor, '(none)'), 26) ||
                LPAD(TO_CHAR(reg_util_pkg.fn_seats_left(
                         v_course.course_id)), 7) ||
                LPAD(TO_CHAR(v_graded), 8) ||
                LPAD(NVL(TO_CHAR(v_sum / NULLIF(v_graded, 0),
                                 'FM990.00'), 'n/a'), 8) ||
                '  ' || v_a || '/' || v_b || '/' || v_c || '/' ||
                v_d || '/' || v_f);

            v_t_graded := v_t_graded + v_graded;
            v_t_sum    := v_t_sum + v_sum;
            v_t_a      := v_t_a + v_a;
            v_t_b      := v_t_b + v_b;
            v_t_c      := v_t_c + v_c;
            v_t_d      := v_t_d + v_d;
            v_t_f      := v_t_f + v_f;
        END LOOP;
        CLOSE c_courses;

        IF v_courses = 0 THEN
            DBMS_OUTPUT.PUT_LINE('No courses found for ' ||
                                 NVL(p_department, 'this filter') || '.');
        ELSE
            DBMS_OUTPUT.PUT_LINE(RPAD('-', 100, '-'));
            DBMS_OUTPUT.PUT_LINE(
                RPAD('TOTAL ' || v_courses || ' course(s)', 44) ||
                RPAD(' ', 26, ' ') ||
                LPAD(' ', 7, ' ') ||
                LPAD(TO_CHAR(v_t_graded), 8) ||
                LPAD(NVL(TO_CHAR(v_t_sum / NULLIF(v_t_graded, 0),
                                 'FM990.00'), 'n/a'), 8) ||
                '  ' || v_t_a || '/' || v_t_b || '/' || v_t_c || '/' ||
                v_t_d || '/' || v_t_f);
        END IF;
    END course_report;

    -- ---------------------------------------
    -- Purpose : prints one line per student with at least one Active
    --           enrollment, then the institution total
    -- Params  : none
    -- Rules   : R10 (rate in reg_constants_pkg, credits via
    --           fn_active_credits); read-only
    -- ---------------------------------------
    PROCEDURE tuition_report
    IS
        CURSOR c_students IS
            SELECT s.student_id,
                   s.first_name || ' ' || s.last_name AS student_name
            FROM   students s
            WHERE  EXISTS (SELECT 1
                           FROM   enrollments e
                           WHERE  e.student_id = s.student_id
                           AND    UPPER(e.status) =
                                  UPPER(reg_constants_pkg.c_status_active))
            ORDER  BY s.student_id;

        v_credits       NUMBER;
        v_tuition       NUMBER;
        v_students      NUMBER := 0;
        v_t_credits     NUMBER := 0;
        v_t_tuition     NUMBER := 0;
    BEGIN
        DBMS_OUTPUT.PUT_LINE('=== Tuition statement: RWF ' ||
            TO_CHAR(reg_constants_pkg.c_tuition_per_credit) ||
            ' per Active credit ===');
        DBMS_OUTPUT.PUT_LINE(
            RPAD('ID', 8) || RPAD('STUDENT', 28) ||
            LPAD('CREDITS', 9) || LPAD('TUITION_RWF', 16));

        FOR r IN c_students LOOP
            v_students := v_students + 1;
            v_credits  := reg_util_pkg.fn_active_credits(r.student_id);
            v_tuition  := reg_util_pkg.fn_tuition(r.student_id);

            DBMS_OUTPUT.PUT_LINE(
                RPAD(TO_CHAR(r.student_id), 8) ||
                RPAD(r.student_name, 28) ||
                LPAD(TO_CHAR(v_credits), 9) ||
                LPAD(TO_CHAR(v_tuition), 16));

            v_t_credits := v_t_credits + v_credits;
            v_t_tuition := v_t_tuition + v_tuition;
        END LOOP;

        DBMS_OUTPUT.PUT_LINE(RPAD('-', 61, '-'));
        DBMS_OUTPUT.PUT_LINE(
            RPAD('TOTAL ' || v_students || ' student(s)', 36) ||
            LPAD(TO_CHAR(v_t_credits), 9) ||
            LPAD(TO_CHAR(v_t_tuition), 16));
    END tuition_report;

END report_pkg;
/


-- ---------------------------------------------------------------
-- Proof: the reports print, the default parameter works, and both
-- positions in the package are VALID.
-- ---------------------------------------------------------------

-- Named notation for another department.
BEGIN
    report_pkg.course_report(p_department => 'English');
END;
/

-- No argument at all: the default makes it every department.
BEGIN
    report_pkg.course_report;
END;
/

-- R10 statement.
BEGIN
    report_pkg.tuition_report;
END;
/

SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name = 'REPORT_PKG'
ORDER  BY object_type;
