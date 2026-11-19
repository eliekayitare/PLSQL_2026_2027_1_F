-- ============================================================
-- Project : INSY 8311 - Assignment 5: Registrar Module 2.0
-- File    : 05_report_pkg.sql
-- Phase   : 4 - report_pkg: reports and tuition
-- Author  : Munana Leslie | ID: 29638
-- Run as  : lecturer, connected to XEPDB1
-- ============================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200
SET PAGESIZE 100

-- ============================================================
-- PACKAGE : report_pkg
-- Purpose : tuition (R10) and printed reports. Nothing here
--           changes data.
-- Public  : tuition_for_credits, tuition_for_student,
--           student_transcript, course_report
-- Author  : Munana Leslie | ID: 29638
-- ============================================================
CREATE OR REPLACE PACKAGE report_pkg
IS
    FUNCTION tuition_for_credits (
        p_credits IN NUMBER
    ) RETURN NUMBER;

    FUNCTION tuition_for_student (
        p_student_id IN NUMBER
    ) RETURN NUMBER;

    PROCEDURE student_transcript (
        p_student_id IN NUMBER
    );

    PROCEDURE course_report (
        p_department IN VARCHAR2 DEFAULT NULL
    );
END report_pkg;
/
SHOW ERRORS

CREATE OR REPLACE PACKAGE BODY report_pkg
IS
    -- ------------------------------------------------------------
    -- tuition_for_credits
    -- Purpose : tuition for a number of credits (rate from the
    --           constants package)
    -- Params  : p_credits IN NUMBER
    -- Returns : NUMBER (RWF); 0 for NULL credits
    -- Rules   : R10
    -- ------------------------------------------------------------
    FUNCTION tuition_for_credits (
        p_credits IN NUMBER
    ) RETURN NUMBER
    IS
    BEGIN
        RETURN NVL(p_credits, 0) * reg_constants_pkg.c_tuition_per_credit;
    END tuition_for_credits;

    -- ------------------------------------------------------------
    -- tuition_for_student
    -- Purpose : tuition of a student: credits of the Active
    --           enrollments, priced by tuition_for_credits
    -- Params  : p_student_id IN NUMBER
    -- Returns : NUMBER (RWF); 0 for a student with no enrollments
    -- Rules   : R10
    -- ------------------------------------------------------------
    FUNCTION tuition_for_student (
        p_student_id IN NUMBER
    ) RETURN NUMBER
    IS
        v_credits NUMBER;
    BEGIN
        SELECT NVL(SUM(c.credits), 0)
        INTO   v_credits
        FROM   enrollments e
               JOIN courses c ON c.course_id = e.course_id
        WHERE  e.student_id = p_student_id
        AND    e.status     = reg_constants_pkg.c_enrollment_active;

        RETURN tuition_for_credits(v_credits);
    END tuition_for_student;

    -- ------------------------------------------------------------
    -- student_transcript
    -- Purpose : prints one line per course of the student (code, name,
    --           credits, score or 'Not graded', grade), then the GPA,
    --           the total credits and the tuition
    -- Params  : p_student_id IN NUMBER
    -- Rules   : R6 (grade through reg_util_pkg), R10
    -- ------------------------------------------------------------
    PROCEDURE student_transcript (
        p_student_id IN NUMBER
    )
    IS
        v_gpa        students.gpa%TYPE;
        v_credits    NUMBER := 0;
        v_score_text VARCHAR2(20);
        v_grade_text VARCHAR2(5);
    BEGIN
        SELECT gpa
        INTO   v_gpa
        FROM   students
        WHERE  student_id = p_student_id;

        DBMS_OUTPUT.PUT_LINE('=== Transcript: ' || reg_util_pkg.student_name(p_student_id)
                             || ' (ID ' || p_student_id || ') ===');

        FOR r IN (SELECT c.course_code, c.course_name, c.credits, e.score, e.status
                  FROM   enrollments e
                         JOIN courses c ON c.course_id = e.course_id
                  WHERE  e.student_id = p_student_id
                  ORDER  BY c.course_code)
        LOOP
            v_score_text := CASE
                                WHEN r.score IS NULL THEN 'Not graded'
                                ELSE TO_CHAR(r.score, 'FM990.0')
                            END;
            v_grade_text := NVL(reg_util_pkg.letter_grade(r.score), '-');

            DBMS_OUTPUT.PUT_LINE(RPAD(r.course_code, 8) || ' | ' || RPAD(r.course_name, 28)
                                 || ' | credits: ' || r.credits
                                 || ' | score: ' || RPAD(v_score_text, 10)
                                 || ' | grade: ' || v_grade_text);

            IF r.status = reg_constants_pkg.c_enrollment_active THEN
                v_credits := v_credits + r.credits;
            END IF;
        END LOOP;

        DBMS_OUTPUT.PUT_LINE('GPA: ' || NVL(TO_CHAR(v_gpa, 'FM0.00'), 'n/a')
                             || ' | Total credits: ' || v_credits
                             || ' | Tuition: ' || reg_util_pkg.format_rwf(tuition_for_credits(v_credits)));
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            DBMS_OUTPUT.PUT_LINE('Unknown student: ' || p_student_id);
    END student_transcript;

    -- ------------------------------------------------------------
    -- course_report
    -- Purpose : prints one line per course (instructor, seats left,
    --           number graded, average, A/B/C/D/F distribution and
    --           number ungraded) and a total line
    -- Params  : p_department IN VARCHAR2 DEFAULT NULL
    --           (NULL means all departments)
    -- Rules   : R3 (reg_util_pkg.seats_left), R6 (reg_util_pkg.letter_grade)
    -- ------------------------------------------------------------
    PROCEDURE course_report (
        p_department IN VARCHAR2 DEFAULT NULL
    )
    IS
        -- Outer cursor: the courses of the department
        CURSOR c_courses IS
            SELECT course_id, course_code, instructor, department
            FROM   courses
            WHERE  p_department IS NULL
            OR     department = p_department
            ORDER  BY department, course_code;

        -- Inner cursor with a parameter: the enrollments of one course
        CURSOR c_enrollments (p_course_id NUMBER) IS
            SELECT score
            FROM   enrollments
            WHERE  course_id = p_course_id;

        v_course       c_courses%ROWTYPE;
        v_graded       NUMBER;
        v_ungraded     NUMBER;
        v_score_sum    NUMBER;
        v_a            NUMBER;
        v_b            NUMBER;
        v_c            NUMBER;
        v_d            NUMBER;
        v_f            NUMBER;
        v_average_text VARCHAR2(10);
        v_tot_courses  NUMBER := 0;
        v_tot_graded   NUMBER := 0;
        v_tot_ungraded NUMBER := 0;
        v_tot_sum      NUMBER := 0;
    BEGIN
        DBMS_OUTPUT.PUT_LINE('=== Course report: ' || NVL(p_department, 'ALL DEPARTMENTS') || ' ===');

        OPEN c_courses;
        LOOP
            FETCH c_courses INTO v_course;
            EXIT WHEN c_courses%NOTFOUND;

            v_graded    := 0;
            v_ungraded  := 0;
            v_score_sum := 0;
            v_a := 0;
            v_b := 0;
            v_c := 0;
            v_d := 0;
            v_f := 0;

            FOR r IN c_enrollments(v_course.course_id) LOOP
                IF r.score IS NULL THEN
                    v_ungraded := v_ungraded + 1;
                ELSE
                    v_graded    := v_graded + 1;
                    v_score_sum := v_score_sum + r.score;

                    CASE reg_util_pkg.letter_grade(r.score)
                        WHEN reg_constants_pkg.c_letter_a THEN v_a := v_a + 1;
                        WHEN reg_constants_pkg.c_letter_b THEN v_b := v_b + 1;
                        WHEN reg_constants_pkg.c_letter_c THEN v_c := v_c + 1;
                        WHEN reg_constants_pkg.c_letter_d THEN v_d := v_d + 1;
                        ELSE                                   v_f := v_f + 1;
                    END CASE;
                END IF;
            END LOOP;

            v_average_text := CASE
                                  WHEN v_graded > 0
                                  THEN TO_CHAR(ROUND(v_score_sum / v_graded, 2), 'FM990.00')
                                  ELSE 'n/a'
                              END;

            DBMS_OUTPUT.PUT_LINE(v_course.course_code
                || ' | ' || v_course.instructor
                || ' | seats left: ' || NVL(TO_CHAR(reg_util_pkg.seats_left(v_course.course_id)), 'n/a')
                || ' | graded: ' || v_graded
                || ' | avg: ' || v_average_text
                || ' | A=' || v_a || ' B=' || v_b || ' C=' || v_c
                || ' D=' || v_d || ' F=' || v_f
                || ' | ungraded: ' || v_ungraded);

            v_tot_courses  := v_tot_courses + 1;
            v_tot_graded   := v_tot_graded + v_graded;
            v_tot_ungraded := v_tot_ungraded + v_ungraded;
            v_tot_sum      := v_tot_sum + v_score_sum;
        END LOOP;
        CLOSE c_courses;

        v_average_text := CASE
                              WHEN v_tot_graded > 0
                              THEN TO_CHAR(ROUND(v_tot_sum / v_tot_graded, 2), 'FM990.00')
                              ELSE 'n/a'
                          END;

        DBMS_OUTPUT.PUT_LINE('TOTAL ' || NVL(p_department, 'ALL DEPARTMENTS')
            || ': ' || v_tot_courses || ' courses, ' || v_tot_graded || ' graded, '
            || v_tot_ungraded || ' ungraded, avg: ' || v_average_text);
    END course_report;
END report_pkg;
/
SHOW ERRORS

-- ------------------------------------------------------------
-- Test 4.1: tuition for students 1001 to 1010 in a SELECT, next to
-- the Phase 0 tuition baseline (rebuilt here with plain SQL).
-- ------------------------------------------------------------
COLUMN tuition_text FORMAT A16
COLUMN comparison   FORMAT A10

SELECT s.student_id,
       report_pkg.tuition_for_student(s.student_id)                      AS package_tuition,
       reg_util_pkg.format_rwf(report_pkg.tuition_for_student(s.student_id)) AS tuition_text,
       NVL(b.baseline_tuition, 0)                                         AS baseline_tuition,
       CASE
           WHEN report_pkg.tuition_for_student(s.student_id) = NVL(b.baseline_tuition, 0)
           THEN 'MATCH'
           ELSE 'DIFFERENT'
       END                                                                AS comparison
FROM   students s
       LEFT JOIN (SELECT e.student_id,
                         SUM(c.credits) * 150000 AS baseline_tuition
                  FROM   enrollments e
                         JOIN courses c ON c.course_id = e.course_id
                  WHERE  e.status = 'Active'
                  GROUP  BY e.student_id) b
              ON b.student_id = s.student_id
WHERE  s.student_id BETWEEN 1001 AND 1010
ORDER  BY s.student_id;

-- ------------------------------------------------------------
-- Test 4.2: student_transcript
-- ------------------------------------------------------------
BEGIN
    report_pkg.student_transcript(1001);
    report_pkg.student_transcript(1010);
END;
/

-- ------------------------------------------------------------
-- Test 4.3: course_report (compare the Computer Science output
-- with the grade distribution query of Phase 0)
-- ------------------------------------------------------------
BEGIN
    report_pkg.course_report('Computer Science');
    report_pkg.course_report(p_department => 'English');
    report_pkg.course_report;
END;
/
