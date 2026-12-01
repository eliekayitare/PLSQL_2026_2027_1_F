-- ============================================================================
-- SCRIPT: 05_report_pkg_audit.sql
-- PHASE : Phase 4 - Audit Report (report_pkg from Assignment 5 plus audit_report)
-- Author: Nyakare Shania | ID: 29700
-- ============================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED;

-- ===========================================
-- PACKAGE : report_pkg
-- Purpose : tuition calculation and printed reports (R10 of Assignment 5), plus the audit report
-- Public  : tuition_for_student, tuition_for_credits,
--           student_transcript, course_report,
--           audit_report
-- Author  : Nyakare Shania | ID: 29700
-- ===========================================
-- The specification and the body are re-created with all the routines of Assignment 5 and the new audit_report.
CREATE OR REPLACE PACKAGE report_pkg AS
    FUNCTION tuition_for_student (p_student_id NUMBER) RETURN NUMBER;
    FUNCTION tuition_for_credits (p_credits NUMBER) RETURN NUMBER;

    PROCEDURE student_transcript (p_student_id IN NUMBER);
    PROCEDURE course_report (p_department IN VARCHAR2 DEFAULT NULL);
    PROCEDURE audit_report (p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP));
END report_pkg;
/

CREATE OR REPLACE PACKAGE BODY report_pkg AS

    -- ------------------------------------------------------------------------
    -- tuition_for_credits
    -- Purpose : tuition of a number of credits
    -- Params  : p_credits - number of credits
    -- Rules   : R10 of Assignment 5 (rate from reg_constants_pkg)
    -- ------------------------------------------------------------------------
    FUNCTION tuition_for_credits (p_credits NUMBER) RETURN NUMBER IS
    BEGIN
        RETURN NVL(p_credits, 0) * reg_constants_pkg.c_tuition_per_credit;
    END tuition_for_credits;

    -- ------------------------------------------------------------------------
    -- tuition_for_student
    -- Purpose : tuition of a student over the Active enrollments
    -- Params  : p_student_id - the student id
    -- Rules   : R10 of Assignment 5; calls tuition_for_credits
    -- ------------------------------------------------------------------------
    FUNCTION tuition_for_student (p_student_id NUMBER) RETURN NUMBER IS
        v_credits NUMBER;
    BEGIN
        SELECT NVL(SUM(c.credits), 0)
          INTO v_credits
          FROM enrollments e
          JOIN courses c ON c.course_id = e.course_id
         WHERE e.student_id = p_student_id
           AND e.status = reg_constants_pkg.c_status_active;

        RETURN tuition_for_credits(v_credits);
    END tuition_for_student;

    -- ------------------------------------------------------------------------
    -- student_transcript
    -- Purpose : one line per Active enrollment, then GPA, credits and tuition
    -- Params  : p_student_id - the student id
    -- Rules   : cursor FOR loop
    -- ------------------------------------------------------------------------
    PROCEDURE student_transcript (p_student_id IN NUMBER) IS
        v_credits NUMBER := 0;
        v_gpa     students.gpa%TYPE;
    BEGIN
        DBMS_OUTPUT.PUT_LINE('Transcript: ' || reg_util_pkg.student_name(p_student_id));

        FOR r IN (SELECT c.course_code, c.course_name, c.credits, e.score
                    FROM enrollments e
                    JOIN courses c ON c.course_id = e.course_id
                   WHERE e.student_id = p_student_id
                     AND e.status = reg_constants_pkg.c_status_active
                   ORDER BY c.course_code)
        LOOP
            DBMS_OUTPUT.PUT_LINE(RPAD(r.course_code, 8) || RPAD(r.course_name, 30)
                || LPAD(r.credits, 3) || '  '
                || RPAD(NVL(TO_CHAR(r.score, 'FM990.0'), 'Not graded'), 11)
                || NVL(reg_util_pkg.letter_grade(r.score), '-'));
            v_credits := v_credits + r.credits;
        END LOOP;

        SELECT MAX(gpa)
          INTO v_gpa
          FROM students
         WHERE student_id = p_student_id;

        DBMS_OUTPUT.PUT_LINE('GPA: ' || NVL(TO_CHAR(v_gpa, 'FM0.00'), 'n/a')
            || ' | Total credits: ' || v_credits
            || ' | Tuition: ' || reg_util_pkg.format_rwf(tuition_for_credits(v_credits)));
    END student_transcript;

    -- ------------------------------------------------------------------------
    -- course_report
    -- Purpose : seats left and grade distribution of each course
    -- Params  : p_department - department name, NULL means all departments
    -- Rules   : outer cursor (OPEN, FETCH, CLOSE) and inner cursor with a parameter
    -- ------------------------------------------------------------------------
    PROCEDURE course_report (p_department IN VARCHAR2 DEFAULT NULL) IS
        CURSOR c_courses IS
            SELECT course_id, course_code, course_name
              FROM courses
             WHERE p_department IS NULL
                OR department = p_department
             ORDER BY course_code;

        CURSOR c_enr (p_cid NUMBER) IS
            SELECT score
              FROM enrollments
             WHERE course_id = p_cid;

        v_course c_courses%ROWTYPE;
        v_enr    c_enr%ROWTYPE;
        v_a NUMBER; v_b NUMBER; v_c NUMBER; v_d NUMBER; v_f NUMBER; v_none NUMBER;
    BEGIN
        OPEN c_courses;
        LOOP
            FETCH c_courses INTO v_course;
            EXIT WHEN c_courses%NOTFOUND;

            v_a := 0; v_b := 0; v_c := 0; v_d := 0; v_f := 0; v_none := 0;

            OPEN c_enr(v_course.course_id);
            LOOP
                FETCH c_enr INTO v_enr;
                EXIT WHEN c_enr%NOTFOUND;

                CASE reg_util_pkg.letter_grade(v_enr.score)
                    WHEN 'A' THEN v_a := v_a + 1;
                    WHEN 'B' THEN v_b := v_b + 1;
                    WHEN 'C' THEN v_c := v_c + 1;
                    WHEN 'D' THEN v_d := v_d + 1;
                    WHEN 'F' THEN v_f := v_f + 1;
                    ELSE v_none := v_none + 1;
                END CASE;
            END LOOP;
            CLOSE c_enr;

            DBMS_OUTPUT.PUT_LINE(RPAD(v_course.course_code, 8)
                || RPAD(v_course.course_name, 28)
                || 'Seats left: ' || reg_util_pkg.seats_left(v_course.course_id)
                || ' | A:' || v_a || ' B:' || v_b || ' C:' || v_c
                || ' D:' || v_d || ' F:' || v_f || ' Ungraded:' || v_none);
        END LOOP;
        CLOSE c_courses;
    END course_report;

    -- ------------------------------------------------------------------------
    -- audit_report
    -- Purpose : prints every audited enrollment since a moment, with its changes
    -- Params  : p_since - only audit rows from this moment (default: start of today)
    -- Rules   : R7. Explicit outer cursor (OPEN, FETCH, CLOSE) over the distinct
    --           enrollments; inner cursor with a parameter (p_enrollment_id),
    --           processed with a cursor FOR loop, in the order the changes happened.
    --           The inserts, updates and deletes are counted with a CASE in the loop.
    -- ------------------------------------------------------------------------
    PROCEDURE audit_report (p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)) IS
        CURSOR c_enr IS
            SELECT DISTINCT
                   a.enrollment_id,
                   reg_util_pkg.student_name(a.student_id) AS student_name,
                   c.course_code
              FROM enrollment_audit a
              LEFT JOIN courses c ON c.course_id = a.course_id
             WHERE a.changed_at >= p_since
             ORDER BY a.enrollment_id;

        CURSOR c_aud (p_enrollment_id NUMBER) IS
            SELECT action, old_status, new_status, old_score, new_score,
                   old_grade, new_grade, changed_by, changed_at
              FROM enrollment_audit
             WHERE enrollment_id = p_enrollment_id
               AND changed_at >= p_since
             ORDER BY audit_id;

        v_enr       c_enr%ROWTYPE;
        v_inserts   NUMBER := 0;
        v_updates   NUMBER := 0;
        v_deletes   NUMBER := 0;
    BEGIN
        OPEN c_enr;
        LOOP
            FETCH c_enr INTO v_enr;
            EXIT WHEN c_enr%NOTFOUND;

            DBMS_OUTPUT.PUT_LINE('Enrollment ' || v_enr.enrollment_id || ' | '
                                 || v_enr.student_name || ' | ' || v_enr.course_code);

            FOR r IN c_aud(v_enr.enrollment_id)
            LOOP
                DBMS_OUTPUT.PUT_LINE('  ' || r.action
                    || ' | score ' || NVL(TO_CHAR(r.old_score, 'FM990.0'), '-')
                    || ' -> ' || NVL(TO_CHAR(r.new_score, 'FM990.0'), '-')
                    || ' | grade ' || NVL(r.old_grade, '-') || ' -> ' || NVL(r.new_grade, '-')
                    || ' | status ' || NVL(r.old_status, '-') || ' -> ' || NVL(r.new_status, '-')
                    || ' | by ' || r.changed_by
                    || ' at ' || TO_CHAR(r.changed_at, 'HH24:MI:SS'));

                CASE r.action
                    WHEN 'I' THEN v_inserts := v_inserts + 1;
                    WHEN 'U' THEN v_updates := v_updates + 1;
                    WHEN 'D' THEN v_deletes := v_deletes + 1;
                END CASE;
            END LOOP;
        END LOOP;
        CLOSE c_enr;

        DBMS_OUTPUT.PUT_LINE('Inserts: ' || v_inserts || ' | Updates: ' || v_updates
                             || ' | Deletes: ' || v_deletes);
    END audit_report;

END report_pkg;
/

-- Check: the Assignment 5 routines still work, then the new report
SELECT report_pkg.tuition_for_student(1001) AS tuition_1001 FROM dual;

BEGIN
    report_pkg.audit_report;
END;
/