-- ===========================================
-- SCRIPT  : 05_report_pkg_audit.sql
-- Phase   : 4 - Reporting package
-- Purpose : re-creates report_pkg with the two Assignment 5 reports
--           plus audit_report for the ENROLLMENT_AUDIT trail
-- Objects : package REPORT_PKG (specification and body)
-- Rules   : R3, R6, R7, R10 (read-only)
-- Author  : GIRUMUGISHA UWURUKUNDO Leonce | ID: 20251SEN473
-- ===========================================
-- No report writes to the database. The report package calls only
-- reg_util_pkg functions, all of which are DML-free.
-- ===========================================

SET ECHO ON
SET SERVEROUTPUT ON SIZE UNLIMITED
SET SQLBLANKLINES ON
SET DEFINE OFF
SET LINESIZE 220
SET PAGESIZE 300
SET FEEDBACK ON
SET VERIFY OFF


-- ===========================================
-- PACKAGE : report_pkg
-- Purpose : course capacity/grade report (R3, R6), tuition
--           statement (R10) and audit trail report (R7)
-- Public  : course_report (p_department, default NULL = all),
--           tuition_report (no parameters),
--           audit_report (p_since, default start of today)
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

    -- R7 statement: every ENROLLMENT_AUDIT change at or after p_since,
    -- one block per enrollment, with insert/update/delete totals.
    PROCEDURE audit_report (
        p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP));

END report_pkg;
/


CREATE OR REPLACE PACKAGE BODY report_pkg IS

    -- ---------------------------------------
    -- Purpose : formats an audit score column, NULL as a dash
    -- Params  : p_score IN NUMBER
    -- Returns : VARCHAR2
    -- Rules   : presentation only; private, no DML
    -- ---------------------------------------
    FUNCTION fmt_score (
        p_score IN NUMBER
    ) RETURN VARCHAR2
    IS
    BEGIN
        RETURN NVL(TO_CHAR(p_score, 'FM990.00'), '-');
    END fmt_score;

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

    -- ---------------------------------------
    -- Purpose : prints every ENROLLMENT_AUDIT change at or after
    --           p_since, one block per enrollment, then the
    --           insert/update/delete totals
    -- Params  : p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)
    -- Rules   : R7 (read-only; reads what the audit trigger wrote)
    -- ---------------------------------------
    PROCEDURE audit_report (
        p_since IN TIMESTAMP
    )
    IS
        -- Outer explicit cursor: each enrollment that changed
        CURSOR c_enrollments IS
            SELECT DISTINCT a.enrollment_id
            FROM   enrollment_audit a
            WHERE  a.changed_at >= p_since
            ORDER  BY a.enrollment_id;

        -- Inner cursor with a parameter: that enrollment's changes,
        -- oldest first, ties broken by the audit key
        CURSOR c_changes (
            p_enrollment_id enrollment_audit.enrollment_id%TYPE
        ) IS
            SELECT a.audit_id, a.action,
                   a.old_status, a.new_status,
                   a.old_score,  a.new_score,
                   a.old_grade,  a.new_grade,
                   a.changed_by, a.changed_at
            FROM   enrollment_audit a
            WHERE  a.enrollment_id = p_enrollment_id
            AND    a.changed_at >= p_since
            ORDER  BY a.changed_at, a.audit_id;

        v_enrollment_id enrollment_audit.enrollment_id%TYPE;
        v_student_id    enrollment_audit.student_id%TYPE;
        v_course_id     enrollment_audit.course_id%TYPE;

        v_student_name  VARCHAR2(80);
        v_course_code   courses.course_code%TYPE;

        v_changes       NUMBER;
        v_ins           NUMBER := 0;
        v_upd           NUMBER := 0;
        v_del           NUMBER := 0;
    BEGIN
        DBMS_OUTPUT.PUT_LINE(
            '=== Audit report since ' ||
            TO_CHAR(p_since, 'YYYY-MM-DD HH24:MI:SS') || ' ===');
        DBMS_OUTPUT.PUT_LINE(
            'AUDIT  TIME      ACT  ' ||
            'STATUS                          ' ||
            'SCORE                GRADE');

        OPEN c_enrollments;
        LOOP
            FETCH c_enrollments INTO v_enrollment_id;
            EXIT WHEN c_enrollments%NOTFOUND;

            -- Who and what: the live row when it still exists,
            -- otherwise the ids the audit row kept for a DELETE.
            BEGIN
                SELECT student_id, course_id
                INTO   v_student_id, v_course_id
                FROM   enrollments
                WHERE  enrollment_id = v_enrollment_id;
            EXCEPTION
                WHEN NO_DATA_FOUND THEN
                    SELECT student_id, course_id
                    INTO   v_student_id, v_course_id
                    FROM   enrollment_audit
                    WHERE  enrollment_id = v_enrollment_id
                    AND    changed_at >= p_since
                    AND    ROWNUM = 1;
            END;

            BEGIN
                SELECT s.first_name || ' ' || s.last_name
                INTO   v_student_name
                FROM   students s
                WHERE  s.student_id = v_student_id;
            EXCEPTION
                WHEN NO_DATA_FOUND THEN
                    v_student_name := '(student ' || v_student_id || ')';
            END;

            BEGIN
                SELECT c.course_code
                INTO   v_course_code
                FROM   courses c
                WHERE  c.course_id = v_course_id;
            EXCEPTION
                WHEN NO_DATA_FOUND THEN
                    v_course_code := '(course ' || v_course_id || ')';
            END;

            DBMS_OUTPUT.PUT_LINE(
                '--- Enrollment ' || v_enrollment_id || ' : ' ||
                v_student_name || ' / ' || v_course_code || ' ---');

            v_changes := 0;
            FOR r IN c_changes(v_enrollment_id) LOOP
                v_changes := v_changes + 1;

                CASE r.action
                    WHEN 'I' THEN v_ins := v_ins + 1;
                    WHEN 'U' THEN v_upd := v_upd + 1;
                    WHEN 'D' THEN v_del := v_del + 1;
                END CASE;

                DBMS_OUTPUT.PUT_LINE(
                    RPAD(TO_CHAR(r.audit_id), 7) ||
                    TO_CHAR(r.changed_at, 'HH24:MI:SS') || '  ' ||
                    RPAD(r.action, 4) ||
                    'status ' || RPAD(NVL(r.old_status, '-'), 11) || '-> ' ||
                    RPAD(NVL(r.new_status, '-'), 11) ||
                    'score ' || RPAD(fmt_score(r.old_score), 7) || '-> ' ||
                    RPAD(fmt_score(r.new_score), 7) ||
                    'grade ' || RPAD(NVL(r.old_grade, '-'), 3) || '-> ' ||
                    NVL(r.new_grade, '-'));
            END LOOP;

            DBMS_OUTPUT.PUT_LINE(
                '        ' || v_changes ||
                ' change(s) on this enrollment');
        END LOOP;
        CLOSE c_enrollments;

        DBMS_OUTPUT.PUT_LINE(RPAD('-', 110, '-'));
        DBMS_OUTPUT.PUT_LINE(
            'TOTAL since window : ' ||
            'INSERT=' || v_ins || '  UPDATE=' || v_upd ||
            '  DELETE=' || v_del ||
            '  ALL=' || (v_ins + v_upd + v_del));

        IF v_ins + v_upd + v_del = 0 THEN
            DBMS_OUTPUT.PUT_LINE('No audit rows in this window.');
        END IF;
    END audit_report;

END report_pkg;
/


-- ---------------------------------------------------------------
-- Proof: the reports print, the default parameter works, and all
-- three positions in the package are VALID. The audit table is still
-- empty at this stage, so audit_report prints its empty-window line;
-- 06 calls it again after real changes exist.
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

-- R7 statement, default window (today).
BEGIN
    report_pkg.audit_report;
END;
/

-- Explicit window: everything the sequence has ever recorded.
BEGIN
    report_pkg.audit_report(p_since =>
        TO_TIMESTAMP('2000-01-01 00:00:00', 'YYYY-MM-DD HH24:MI:SS'));
END;
/

SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name = 'REPORT_PKG'
ORDER  BY object_type;
