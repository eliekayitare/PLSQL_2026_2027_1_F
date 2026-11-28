SET SERVEROUTPUT ON

-- ===========================================
-- PACKAGE : report_pkg
-- Purpose : tuition, student transcript, course report (Assignment 5)
--           plus the new audit_report (Assignment 6)
-- Public  : tuition_for_student, tuition_for_credits, student_transcript,
--           course_report, audit_report
-- Rules   : R6, R10 (A5), R7 (audit_report)
-- Author  : Kalisa Jedidia | ID: 29565
-- ===========================================
CREATE OR REPLACE PACKAGE report_pkg IS

    FUNCTION tuition_for_student (p_student_id IN NUMBER) RETURN NUMBER;

    FUNCTION tuition_for_credits (p_credits IN NUMBER) RETURN NUMBER;

    PROCEDURE student_transcript (p_student_id IN NUMBER);

    PROCEDURE course_report (p_department IN VARCHAR2 DEFAULT NULL);

    -- NEW: every change recorded in ENROLLMENT_AUDIT since p_since
    PROCEDURE audit_report (p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP));

END report_pkg;
/

CREATE OR REPLACE PACKAGE BODY report_pkg IS

    -- -------------------------------------------
    -- FUNCTION: tuition_for_credits
    -- Purpose : tuition for a number of credits (credits * rate)
    -- Params  : p_credits IN NUMBER
    -- Returns : NUMBER (RWF)
    -- -------------------------------------------
    FUNCTION tuition_for_credits (p_credits IN NUMBER) RETURN NUMBER
    IS
    BEGIN
        RETURN NVL(p_credits, 0) * reg_constants_pkg.c_tuition_per_credit;
    END tuition_for_credits;

    -- -------------------------------------------
    -- FUNCTION: tuition_for_student
    -- Purpose : tuition of a student over the Active enrollments
    -- Params  : p_student_id IN NUMBER
    -- Returns : NUMBER (RWF), 0 when there are no Active enrollments
    -- -------------------------------------------
    FUNCTION tuition_for_student (p_student_id IN NUMBER) RETURN NUMBER
    IS
        v_credits NUMBER;
    BEGIN
        SELECT NVL(SUM(c.credits), 0)
        INTO   v_credits
        FROM   enrollments e
        JOIN   courses c ON c.course_id = e.course_id
        WHERE  e.student_id = p_student_id
        AND    e.status     = reg_constants_pkg.c_enrollment_active;

        RETURN tuition_for_credits(v_credits);
    END tuition_for_student;

    -- -------------------------------------------
    -- PROCEDURE: student_transcript
    -- Purpose : one line per course of a student, then GPA, credits, tuition
    -- Params  : p_student_id IN NUMBER
    -- -------------------------------------------
    PROCEDURE student_transcript (p_student_id IN NUMBER)
    IS
        v_gpa     students.gpa%TYPE;
        v_credits NUMBER := 0;
        v_lines   NUMBER := 0;
    BEGIN
        BEGIN
            SELECT gpa
            INTO   v_gpa
            FROM   students
            WHERE  student_id = p_student_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                DBMS_OUTPUT.PUT_LINE('Unknown student: ' || p_student_id);
                RETURN;
        END;

        DBMS_OUTPUT.PUT_LINE('TRANSCRIPT - ' || reg_util_pkg.student_name(p_student_id)
                             || ' (ID ' || p_student_id || ')');
        DBMS_OUTPUT.PUT_LINE('==========================================');

        FOR r IN (SELECT c.course_code, c.course_name, c.credits, e.score, e.status
                  FROM   enrollments e
                  JOIN   courses c ON c.course_id = e.course_id
                  WHERE  e.student_id = p_student_id
                  ORDER  BY c.course_code)
        LOOP
            v_lines := v_lines + 1;
            DBMS_OUTPUT.PUT_LINE(RPAD(r.course_code, 9)
                || RPAD(r.course_name, 30)
                || LPAD(r.credits, 2) || ' cr  '
                || RPAD(CASE WHEN r.score IS NULL THEN 'Not graded'
                             ELSE RTRIM(TO_CHAR(r.score, 'FM990.9'), '.') END, 12)
                || NVL(reg_util_pkg.letter_grade(r.score), '-'));

            IF r.status = reg_constants_pkg.c_enrollment_active THEN
                v_credits := v_credits + r.credits;
            END IF;
        END LOOP;

        IF v_lines = 0 THEN
            DBMS_OUTPUT.PUT_LINE('No enrollments');
        END IF;

        DBMS_OUTPUT.PUT_LINE('------------------------------------------');
        DBMS_OUTPUT.PUT_LINE('GPA           : ' || NVL(TO_CHAR(v_gpa, 'FM0.00'), 'n/a'));
        DBMS_OUTPUT.PUT_LINE('Total credits : ' || v_credits);
        DBMS_OUTPUT.PUT_LINE('Tuition       : '
                             || reg_util_pkg.format_rwf(tuition_for_student(p_student_id)));
    END student_transcript;

    -- -------------------------------------------
    -- PROCEDURE: course_report
    -- Purpose : report for the courses of a department (all when NULL)
    -- Params  : p_department IN VARCHAR2 DEFAULT NULL
    -- -------------------------------------------
    PROCEDURE course_report (p_department IN VARCHAR2 DEFAULT NULL)
    IS
        CURSOR c_courses IS
            SELECT course_id, course_code, course_name, instructor
            FROM   courses
            WHERE  p_department IS NULL
            OR     department = p_department
            ORDER  BY course_code;

        CURSOR c_enrollments (p_course_id courses.course_id%TYPE) IS
            SELECT score
            FROM   enrollments
            WHERE  course_id = p_course_id;

        v_course   c_courses%ROWTYPE;

        v_graded   NUMBER;
        v_ungraded NUMBER;
        v_sum      NUMBER;
        v_a        NUMBER;
        v_b        NUMBER;
        v_c        NUMBER;
        v_d        NUMBER;
        v_f        NUMBER;

        t_courses  NUMBER := 0;
        t_graded   NUMBER := 0;
        t_ungraded NUMBER := 0;
        t_sum      NUMBER := 0;
        t_a        NUMBER := 0;
        t_b        NUMBER := 0;
        t_c        NUMBER := 0;
        t_d        NUMBER := 0;
        t_f        NUMBER := 0;
    BEGIN
        DBMS_OUTPUT.PUT_LINE('COURSE REPORT - ' || NVL(p_department, 'All departments'));
        DBMS_OUTPUT.PUT_LINE('==========================================');

        OPEN c_courses;
        LOOP
            FETCH c_courses INTO v_course;
            EXIT WHEN c_courses%NOTFOUND;

            v_graded := 0;  v_ungraded := 0;  v_sum := 0;
            v_a := 0;  v_b := 0;  v_c := 0;  v_d := 0;  v_f := 0;

            FOR r IN c_enrollments(v_course.course_id) LOOP
                IF r.score IS NULL THEN
                    v_ungraded := v_ungraded + 1;
                ELSE
                    v_graded := v_graded + 1;
                    v_sum    := v_sum + r.score;

                    CASE reg_util_pkg.letter_grade(r.score)
                        WHEN 'A' THEN v_a := v_a + 1;
                        WHEN 'B' THEN v_b := v_b + 1;
                        WHEN 'C' THEN v_c := v_c + 1;
                        WHEN 'D' THEN v_d := v_d + 1;
                        ELSE          v_f := v_f + 1;
                    END CASE;
                END IF;
            END LOOP;

            DBMS_OUTPUT.PUT_LINE(v_course.course_code || ' - ' || v_course.course_name);
            DBMS_OUTPUT.PUT_LINE('  Instructor : ' || NVL(v_course.instructor, 'Not assigned'));
            DBMS_OUTPUT.PUT_LINE('  Seats left : ' || reg_util_pkg.seats_left(v_course.course_id));
            DBMS_OUTPUT.PUT_LINE('  Graded     : ' || v_graded || '   Ungraded: ' || v_ungraded
                                 || '   Average: '
                                 || CASE WHEN v_graded = 0 THEN 'n/a'
                                         ELSE TO_CHAR(ROUND(v_sum / v_graded, 2), 'FM990.00') END);
            DBMS_OUTPUT.PUT_LINE('  Grades     : A=' || v_a || ' B=' || v_b || ' C=' || v_c
                                 || ' D=' || v_d || ' F=' || v_f);

            t_courses  := t_courses + 1;
            t_graded   := t_graded + v_graded;
            t_ungraded := t_ungraded + v_ungraded;
            t_sum      := t_sum + v_sum;
            t_a := t_a + v_a;  t_b := t_b + v_b;  t_c := t_c + v_c;
            t_d := t_d + v_d;  t_f := t_f + v_f;
        END LOOP;
        CLOSE c_courses;

        DBMS_OUTPUT.PUT_LINE('------------------------------------------');
        DBMS_OUTPUT.PUT_LINE('TOTAL (' || NVL(p_department, 'All departments') || '): '
                             || t_courses || ' courses, ' || t_graded || ' graded, '
                             || t_ungraded || ' ungraded, average '
                             || CASE WHEN t_graded = 0 THEN 'n/a'
                                     ELSE TO_CHAR(ROUND(t_sum / t_graded, 2), 'FM990.00') END
                             || ', A=' || t_a || ' B=' || t_b || ' C=' || t_c
                             || ' D=' || t_d || ' F=' || t_f);
    END course_report;

    -- -------------------------------------------
    -- FUNCTION: fmt_score (private)
    -- Purpose : a score as text without a trailing dot, '-' when NULL
    -- -------------------------------------------
    FUNCTION fmt_score (p_score IN NUMBER) RETURN VARCHAR2
    IS
    BEGIN
        RETURN NVL(RTRIM(TO_CHAR(p_score, 'FM990.9'), '.'), '-');
    END fmt_score;

    -- -------------------------------------------
    -- PROCEDURE: audit_report
    -- Purpose : prints, for every enrollment changed since p_since, the
    --           student and course, then one line per change in the order
    --           it happened, then the totals of inserts, updates, deletes
    -- Params  : p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)
    -- Rules   : R7
    -- -------------------------------------------
    PROCEDURE audit_report (p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP))
    IS
        -- outer cursor: the distinct enrollments that have audit rows since p_since
        CURSOR c_enrollments IS
            SELECT DISTINCT a.enrollment_id,
                            a.student_id,
                            c.course_code
            FROM   enrollment_audit a
            LEFT JOIN courses c ON c.course_id = a.course_id
            WHERE  a.changed_at >= p_since
            ORDER  BY a.enrollment_id;

        -- inner cursor with a parameter: the audit rows of one enrollment
        CURSOR c_changes (p_enrollment_id enrollment_audit.enrollment_id%TYPE) IS
            SELECT action, old_score, new_score, old_grade, new_grade,
                   changed_by, changed_at
            FROM   enrollment_audit
            WHERE  enrollment_id = p_enrollment_id
            AND    changed_at   >= p_since
            ORDER  BY changed_at, audit_id;

        v_enr       c_enrollments%ROWTYPE;
        v_enr_count NUMBER := 0;
        v_inserts   NUMBER := 0;
        v_updates   NUMBER := 0;
        v_deletes   NUMBER := 0;
    BEGIN
        DBMS_OUTPUT.PUT_LINE('AUDIT REPORT since '
                             || TO_CHAR(p_since, 'YYYY-MM-DD HH24:MI:SS'));
        DBMS_OUTPUT.PUT_LINE('==========================================');

        OPEN c_enrollments;
        LOOP
            FETCH c_enrollments INTO v_enr;
            EXIT WHEN c_enrollments%NOTFOUND;

            v_enr_count := v_enr_count + 1;
            DBMS_OUTPUT.PUT_LINE('Enrollment ' || v_enr.enrollment_id || ' | '
                                 || reg_util_pkg.student_name(v_enr.student_id) || ' | '
                                 || NVL(v_enr.course_code, '?'));

            FOR r IN c_changes(v_enr.enrollment_id) LOOP
                DBMS_OUTPUT.PUT_LINE('  ' || r.action
                    || ' | score ' || fmt_score(r.old_score) || ' -> ' || fmt_score(r.new_score)
                    || ' | grade ' || NVL(r.old_grade, '-') || ' -> ' || NVL(r.new_grade, '-')
                    || ' | by ' || r.changed_by
                    || ' at ' || TO_CHAR(r.changed_at, 'HH24:MI:SS'));

                CASE r.action
                    WHEN 'I' THEN v_inserts := v_inserts + 1;
                    WHEN 'U' THEN v_updates := v_updates + 1;
                    WHEN 'D' THEN v_deletes := v_deletes + 1;
                    ELSE NULL;
                END CASE;
            END LOOP;
        END LOOP;
        CLOSE c_enrollments;

        IF v_enr_count = 0 THEN
            DBMS_OUTPUT.PUT_LINE('No audit rows since that time.');
        END IF;

        DBMS_OUTPUT.PUT_LINE('------------------------------------------');
        DBMS_OUTPUT.PUT_LINE('Reported: ' || v_inserts || ' insert(s), '
                             || v_updates || ' update(s), '
                             || v_deletes || ' delete(s)');
    END audit_report;

END report_pkg;
/

-- -------------------------------------------
-- Test: change enrollment 16, print the report, then undo the change
-- -------------------------------------------
UPDATE enrollments SET score = score WHERE enrollment_id = 16;

BEGIN
    report_pkg.audit_report;
END;
/

ROLLBACK;

-- Check that the package compiled
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name = 'REPORT_PKG'
ORDER  BY object_type;