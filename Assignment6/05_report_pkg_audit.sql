-- ============================================================
-- Project : INSY 8311 - Assignment 6: Triggers
-- File    : 05_report_pkg_audit.sql
-- Phase   : 4 - report_pkg with the new audit_report
-- Author  : Munana Leslie | ID: 29638
-- Run as  : lecturer, connected to XEPDB1
-- ============================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200
SET PAGESIZE 100

-- ============================================================
-- PACKAGE : report_pkg
-- Purpose : tuition (R10) and printed reports, now with the audit
--           report (R7). Nothing here changes data.
-- Public  : tuition_for_credits, tuition_for_student,
--           student_transcript, course_report, audit_report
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

    PROCEDURE audit_report (
        p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)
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

    -- ------------------------------------------------------------
    -- audit_report
    -- Purpose : prints the audit trail since p_since: for every enrollment
    --           that has audit rows, one header line (student and course)
    --           and one line per change, then the number of inserts,
    --           updates and deletes reported
    -- Params  : p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)
    --           (the start of today)
    -- Rules   : R7 (reads ENROLLMENT_AUDIT, changes nothing)
    -- ------------------------------------------------------------
    PROCEDURE audit_report (
        p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)
    )
    IS
        -- Outer cursor: the distinct enrollments with audit rows since p_since
        CURSOR c_enrollments IS
            SELECT a.enrollment_id,
                   MAX(a.student_id)  AS student_id,
                   MAX(c.course_code) AS course_code
            FROM   enrollment_audit a
                   LEFT JOIN courses c ON c.course_id = a.course_id
            WHERE  a.changed_at >= p_since
            GROUP  BY a.enrollment_id
            ORDER  BY a.enrollment_id;

        -- Inner cursor with a parameter: the audit rows of one enrollment,
        -- in the order they happened
        CURSOR c_changes (p_enrollment_id NUMBER) IS
            SELECT action, old_status, new_status, old_score, new_score,
                   old_grade, new_grade, changed_by, changed_at
            FROM   enrollment_audit
            WHERE  enrollment_id = p_enrollment_id
            AND    changed_at   >= p_since
            ORDER  BY changed_at, audit_id;

        v_enr         c_enrollments%ROWTYPE;
        v_status_text VARCHAR2(60);
        v_inserts     NUMBER := 0;
        v_updates     NUMBER := 0;
        v_deletes     NUMBER := 0;
    BEGIN
        DBMS_OUTPUT.PUT_LINE('=== Audit report since '
                             || TO_CHAR(p_since, 'YYYY-MM-DD HH24:MI:SS') || ' ===');

        OPEN c_enrollments;
        LOOP
            FETCH c_enrollments INTO v_enr;
            EXIT WHEN c_enrollments%NOTFOUND;

            DBMS_OUTPUT.PUT_LINE('Enrollment ' || v_enr.enrollment_id
                                 || ' | ' || reg_util_pkg.student_name(v_enr.student_id)
                                 || ' | ' || v_enr.course_code);

            FOR r IN c_changes(v_enr.enrollment_id) LOOP
                -- the status is only shown when it changed
                v_status_text := CASE
                                     WHEN NVL(r.old_status, '~') <> NVL(r.new_status, '~')
                                     THEN ' | status ' || NVL(r.old_status, '-')
                                          || ' -> ' || NVL(r.new_status, '-')
                                 END;

                DBMS_OUTPUT.PUT_LINE('  ' || r.action
                    || ' | score ' || NVL(TO_CHAR(r.old_score, 'FM990.0'), '-')
                    || ' -> ' || NVL(TO_CHAR(r.new_score, 'FM990.0'), '-')
                    || ' | grade ' || NVL(r.old_grade, '-') || ' -> ' || NVL(r.new_grade, '-')
                    || v_status_text
                    || ' | by ' || r.changed_by
                    || ' at ' || TO_CHAR(r.changed_at, 'HH24:MI:SS'));

                CASE r.action
                    WHEN 'I' THEN v_inserts := v_inserts + 1;
                    WHEN 'U' THEN v_updates := v_updates + 1;
                    ELSE          v_deletes := v_deletes + 1;
                END CASE;
            END LOOP;
        END LOOP;
        CLOSE c_enrollments;

        DBMS_OUTPUT.PUT_LINE('Inserts: ' || v_inserts || ', Updates: ' || v_updates
                             || ', Deletes: ' || v_deletes);
    END audit_report;
END report_pkg;
/
SHOW ERRORS

-- ------------------------------------------------------------
-- Test of audit_report: one update, the report, then ROLLBACK so the
-- data stays as it was. Enrollment 16 has a stored grade that does not
-- match its score, so the trigger corrects it (B -> C).
-- ------------------------------------------------------------
DECLARE
    v_start TIMESTAMP := SYSTIMESTAMP;
BEGIN
    UPDATE enrollments
    SET    score = score
    WHERE  enrollment_id = 16;

    report_pkg.audit_report(v_start);
    ROLLBACK;
END;
/
