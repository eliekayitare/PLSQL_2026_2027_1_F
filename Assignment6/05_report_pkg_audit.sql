-- ===========================================
-- PACKAGE : report_pkg
-- Purpose : tuition (R10), student transcript, course report
--           and audit report (R7)
-- Public  : tuition_for_credits, tuition_for_student,
--           student_transcript, course_report, audit_report
-- Author  : Nsabimana Gervais | ID: 29193
-- ===========================================
SET SERVEROUTPUT ON
SET LINESIZE 200
SET PAGESIZE 60

CREATE OR REPLACE PACKAGE report_pkg AS

    FUNCTION tuition_for_credits (p_credits IN NUMBER) RETURN NUMBER;

    FUNCTION tuition_for_student (p_student_id IN NUMBER) RETURN NUMBER;

    PROCEDURE student_transcript (p_student_id IN NUMBER);

    PROCEDURE course_report (p_department IN VARCHAR2 DEFAULT NULL);

    PROCEDURE audit_report (p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP));

END report_pkg;
/
SHOW ERRORS

CREATE OR REPLACE PACKAGE BODY report_pkg AS

    -- ---------------------------------------------------------------
    -- FUNCTION tuition_for_credits
    -- Purpose : credits multiplied by the tuition rate (NULL counts as 0)
    -- Params  : p_credits IN NUMBER
    -- Rules   : R10
    -- ---------------------------------------------------------------
    FUNCTION tuition_for_credits (p_credits IN NUMBER) RETURN NUMBER IS
    BEGIN
        RETURN NVL(p_credits, 0) * reg_constants_pkg.c_tuition_per_credit;
    END tuition_for_credits;

    -- ---------------------------------------------------------------
    -- FUNCTION tuition_for_student
    -- Purpose : tuition of one student, from the credits of the Active
    --           enrollments (0 if none); calls tuition_for_credits
    -- Params  : p_student_id IN NUMBER
    -- Rules   : R10
    -- ---------------------------------------------------------------
    FUNCTION tuition_for_student (p_student_id IN NUMBER) RETURN NUMBER IS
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

    -- ---------------------------------------------------------------
    -- PROCEDURE student_transcript
    -- Purpose : prints one line per enrollment of the student, then the
    --           GPA, the credits of the Active enrollments and the tuition
    -- Params  : p_student_id IN NUMBER
    -- Rules   : R6, R7, R10
    -- ---------------------------------------------------------------
    PROCEDURE student_transcript (p_student_id IN NUMBER) IS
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
                DBMS_OUTPUT.PUT_LINE('Student ' || p_student_id || ' not found');
                RETURN;
        END;

        DBMS_OUTPUT.PUT_LINE('--Transcript: ' || reg_util_pkg.student_name(p_student_id)
                             || ' (ID ' || p_student_id || ') ---');
        DBMS_OUTPUT.PUT_LINE(RPAD('Code', 8) || RPAD('Course', 32) || LPAD('Cr', 3) || '  '
                             || RPAD('Score', 12) || RPAD('Grade', 7) || 'Status');

        FOR r IN (SELECT c.course_code, c.course_name, c.credits, e.score, e.status
                  FROM   enrollments e
                         JOIN courses c ON c.course_id = e.course_id
                  WHERE  e.student_id = p_student_id
                  ORDER  BY c.course_code)
        LOOP
            v_lines := v_lines + 1;
            IF r.status = reg_constants_pkg.c_enrollment_active THEN
                v_credits := v_credits + NVL(r.credits, 0);
            END IF;
            DBMS_OUTPUT.PUT_LINE(RPAD(r.course_code, 8)
                                 || RPAD(SUBSTR(r.course_name, 1, 30), 32)
                                 || LPAD(r.credits, 3) || '  '
                                 || RPAD(NVL(TO_CHAR(r.score, 'FM990.0'), 'Not graded'), 12)
                                 || RPAD(NVL(reg_util_pkg.letter_grade(r.score), '-'), 7)
                                 || r.status);
        END LOOP;

        IF v_lines = 0 THEN
            DBMS_OUTPUT.PUT_LINE('No enrollments.');
        END IF;

        DBMS_OUTPUT.PUT_LINE('GPA: ' || NVL(TO_CHAR(v_gpa, 'FM0.00'), 'none'));
        DBMS_OUTPUT.PUT_LINE('Total credits (Active) : ' || v_credits);
        DBMS_OUTPUT.PUT_LINE('Tuition : '
                             || reg_util_pkg.format_rwf(tuition_for_student(p_student_id)));
    END student_transcript;

    -- ---------------------------------------------------------------
    -- PROCEDURE course_report
    -- Purpose : for each course of a department (all when NULL) prints
    --           the seats left and the grade distribution of its enrollments
    -- Params  : p_department IN VARCHAR2 DEFAULT NULL
    -- Rules   : R3, R6
    -- ---------------------------------------------------------------
    PROCEDURE course_report (p_department IN VARCHAR2 DEFAULT NULL) IS
        CURSOR c_courses IS
            SELECT course_id, course_code, course_name, department, credits, max_students
            FROM   courses
            WHERE  p_department IS NULL
            OR     UPPER(department) = UPPER(p_department)
            ORDER  BY department, course_code;

        CURSOR c_enr (p_course_id IN NUMBER) IS
            SELECT score
            FROM   enrollments
            WHERE  course_id = p_course_id;

        v_course   c_courses%ROWTYPE;
        v_dept     courses.department%TYPE;
        v_found    NUMBER := 0;
        v_total    NUMBER;
        v_a        NUMBER;
        v_b        NUMBER;
        v_c        NUMBER;
        v_d        NUMBER;
        v_f        NUMBER;
        v_ungraded NUMBER;
    BEGIN
        OPEN c_courses;
        LOOP
            FETCH c_courses INTO v_course;
            EXIT WHEN c_courses%NOTFOUND;

            v_found    := v_found + 1;
            v_total    := 0;
            v_a        := 0;
            v_b        := 0;
            v_c        := 0;
            v_d        := 0;
            v_f        := 0;
            v_ungraded := 0;

            FOR r IN c_enr(v_course.course_id) LOOP
                v_total := v_total + 1;
                CASE reg_util_pkg.letter_grade(r.score)
                    WHEN 'A' THEN v_a := v_a + 1;
                    WHEN 'B' THEN v_b := v_b + 1;
                    WHEN 'C' THEN v_c := v_c + 1;
                    WHEN 'D' THEN v_d := v_d + 1;
                    WHEN 'F' THEN v_f := v_f + 1;
                    ELSE v_ungraded := v_ungraded + 1;
                END CASE;
            END LOOP;

            IF v_found = 1 OR NVL(v_dept, '~') <> NVL(v_course.department, '~') THEN
                v_dept := v_course.department;
                DBMS_OUTPUT.PUT_LINE('==== Department: ' || v_dept || ' ====');
            END IF;

            DBMS_OUTPUT.PUT_LINE(v_course.course_code || ' - ' || v_course.course_name
                                 || ' (' || v_course.credits || ' credits)');
            DBMS_OUTPUT.PUT_LINE('    Max students: ' || v_course.max_students
                                 || ' | Seats left: ' || reg_util_pkg.seats_left(v_course.course_id)
                                 || ' | Enrollments: ' || v_total);
            DBMS_OUTPUT.PUT_LINE('    Grades: A=' || v_a || ' B=' || v_b || ' C=' || v_c
                                 || ' D=' || v_d || ' F=' || v_f || ' | Ungraded=' || v_ungraded);
        END LOOP;
        CLOSE c_courses;

        IF v_found = 0 THEN
            DBMS_OUTPUT.PUT_LINE('No courses found for department: ' || p_department);
        END IF;
    END course_report;

    -- ---------------------------------------------------------------
    -- PROCEDURE audit_report
    -- Purpose : prints, for each enrollment with audit rows since
    --           p_since, the student, the course and one line per change,
    --           then the number of inserts, updates and deletes reported
    -- Params  : p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)
    -- Rules   : R7
    -- ---------------------------------------------------------------
    PROCEDURE audit_report (p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)) IS
        CURSOR c_enr IS
            SELECT DISTINCT a.enrollment_id,
                   NVL(s.first_name || ' ' || s.last_name, 'unknown student') AS student_name,
                   NVL(c.course_code, 'unknown course')                       AS course_code
            FROM   enrollment_audit a
                   LEFT JOIN students s ON s.student_id = a.student_id
                   LEFT JOIN courses  c ON c.course_id  = a.course_id
            WHERE  a.changed_at >= p_since
            ORDER  BY a.enrollment_id;

        CURSOR c_aud (p_enrollment_id IN NUMBER) IS
            SELECT audit_id, action, old_score, new_score, old_grade, new_grade,
                   changed_by, changed_at
            FROM   enrollment_audit
            WHERE  enrollment_id = p_enrollment_id
            AND    changed_at   >= p_since
            ORDER  BY changed_at, audit_id;

        v_enr      c_enr%ROWTYPE;
        v_inserts  PLS_INTEGER := 0;
        v_updates  PLS_INTEGER := 0;
        v_deletes  PLS_INTEGER := 0;
    BEGIN
        DBMS_OUTPUT.PUT_LINE('Audit report since ' || TO_CHAR(p_since, 'YYYY-MM-DD HH24:MI:SS'));

        OPEN c_enr;
        LOOP
            FETCH c_enr INTO v_enr;
            EXIT WHEN c_enr%NOTFOUND;

            DBMS_OUTPUT.PUT_LINE('Enrollment ' || v_enr.enrollment_id || ' | '
                                 || v_enr.student_name || ' | ' || v_enr.course_code);

            FOR r IN c_aud(v_enr.enrollment_id) LOOP
                v_inserts := v_inserts + CASE r.action WHEN 'I' THEN 1 ELSE 0 END;
                v_updates := v_updates + CASE r.action WHEN 'U' THEN 1 ELSE 0 END;
                v_deletes := v_deletes + CASE r.action WHEN 'D' THEN 1 ELSE 0 END;

                DBMS_OUTPUT.PUT_LINE('  ' || r.action
                    || ' | score ' || NVL(TO_CHAR(r.old_score), '-') || ' -> ' || NVL(TO_CHAR(r.new_score), '-')
                    || ' | grade ' || NVL(r.old_grade, '-')          || ' -> ' || NVL(r.new_grade, '-')
                    || ' | by '    || r.changed_by
                    || ' at '      || TO_CHAR(r.changed_at, 'HH24:MI:SS'));
            END LOOP;
        END LOOP;
        CLOSE c_enr;

        DBMS_OUTPUT.PUT_LINE('Reported: ' || v_inserts || ' insert(s), '
                             || v_updates || ' update(s), ' || v_deletes || ' delete(s)');
    END audit_report;

END report_pkg;
/
SHOW ERRORS

SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name = 'REPORT_PKG'
ORDER  BY object_type;

BEGIN
    DBMS_OUTPUT.PUT_LINE('Tuition for 3 credits: ' || report_pkg.tuition_for_credits(3));
    report_pkg.student_transcript(1010);
END;
/
