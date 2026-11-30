-- ============================================================================
-- SCRIPT: 05_report_pkg_audit.sql
-- PHASE : Phase 4 - Audit report (report_pkg from Assignment 5 + audit_report)
-- ============================================================================

-- ===========================================
-- PACKAGE : report_pkg
-- Purpose : tuition calculation (R10), student transcript, course
--           report with grade distribution, and the audit report of
--           ENROLLMENT_AUDIT (R7)
-- Public  : tuition_for_student, tuition_for_credits,
--           student_transcript, course_report, audit_report
-- Author  : Hirwa Elysee | ID: 29058
-- ===========================================
CREATE OR REPLACE PACKAGE report_pkg IS

    FUNCTION tuition_for_student(p_student_id IN NUMBER) RETURN NUMBER;

    FUNCTION tuition_for_credits(p_credits IN NUMBER) RETURN NUMBER;

    PROCEDURE student_transcript(p_student_id IN NUMBER);

    PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL);

    PROCEDURE audit_report(p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP));

END report_pkg;
/

CREATE OR REPLACE PACKAGE BODY report_pkg IS

    -- ========================================================================
    -- FUNCTION: tuition_for_credits
    -- Purpose : applies the tuition rate to a number of credits
    -- Params  : p_credits IN NUMBER (NULL counts as 0)
    -- Returns : credits * tuition per credit
    -- Rules   : R10
    -- ========================================================================
    FUNCTION tuition_for_credits(p_credits IN NUMBER) RETURN NUMBER IS
    BEGIN
        RETURN NVL(p_credits, 0) * reg_constants_pkg.c_tuition_per_credit;
    END tuition_for_credits;

    -- ========================================================================
    -- FUNCTION: tuition_for_student
    -- Purpose : tuition of a student over the Active enrollments only
    -- Params  : p_student_id IN NUMBER
    -- Returns : tuition amount (0 when there is no Active enrollment)
    -- Rules   : R10
    -- ========================================================================
    FUNCTION tuition_for_student(p_student_id IN NUMBER) RETURN NUMBER IS
        v_credits NUMBER;
    BEGIN
        SELECT NVL(SUM(c.credits), 0)
          INTO v_credits
          FROM enrollments e
          JOIN courses c ON c.course_id = e.course_id
         WHERE e.student_id = p_student_id
           AND e.status = reg_constants_pkg.c_enroll_active;

        RETURN tuition_for_credits(v_credits);
    END tuition_for_student;

    -- ========================================================================
    -- PROCEDURE: student_transcript
    -- Purpose  : prints one line per course of the student, then the GPA,
    --            total credits and tuition
    -- Params   : p_student_id IN NUMBER
    -- Rules    : R6 (letter), R10 (tuition)
    -- ========================================================================
    PROCEDURE student_transcript(p_student_id IN NUMBER) IS
        v_gpa     students.gpa%TYPE;
        v_credits NUMBER := 0;
        v_courses NUMBER := 0;
        v_score   VARCHAR2(20);
    BEGIN
        BEGIN
            SELECT gpa
              INTO v_gpa
              FROM students
             WHERE student_id = p_student_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                DBMS_OUTPUT.PUT_LINE('Student ' || p_student_id || ' not found.');
                RETURN;
        END;

        DBMS_OUTPUT.PUT_LINE('================================================================');
        DBMS_OUTPUT.PUT_LINE('TRANSCRIPT: ' || reg_util_pkg.student_name(p_student_id)
                             || ' (' || p_student_id || ')');
        DBMS_OUTPUT.PUT_LINE('================================================================');

        FOR r IN (SELECT c.course_code, c.course_name, c.credits, e.score, e.status
                    FROM enrollments e
                    JOIN courses c ON c.course_id = e.course_id
                   WHERE e.student_id = p_student_id
                   ORDER BY c.course_code)
        LOOP
            v_courses := v_courses + 1;

            IF r.score IS NULL THEN
                v_score := 'Not graded';
            ELSE
                v_score := TO_CHAR(r.score);
            END IF;

            -- only Active enrollments count for credits and tuition (R10)
            IF r.status = reg_constants_pkg.c_enroll_active THEN
                v_credits := v_credits + r.credits;
            END IF;

            DBMS_OUTPUT.PUT_LINE(RPAD(r.course_code, 9) || RPAD(r.course_name, 30)
                                 || ' Credits: ' || r.credits
                                 || ' | Score: ' || RPAD(v_score, 10)
                                 || ' | Grade: ' || NVL(reg_util_pkg.letter_grade(r.score), '-'));
        END LOOP;

        IF v_courses = 0 THEN
            DBMS_OUTPUT.PUT_LINE('No enrollments.');
        END IF;

        DBMS_OUTPUT.PUT_LINE('----------------------------------------------------------------');
        DBMS_OUTPUT.PUT_LINE('GPA           : ' || NVL(TO_CHAR(v_gpa, 'FM0.00'), 'N/A'));
        DBMS_OUTPUT.PUT_LINE('Total credits : ' || v_credits);
        DBMS_OUTPUT.PUT_LINE('Tuition       : '
                             || reg_util_pkg.format_rwf(tuition_for_credits(v_credits)));
        DBMS_OUTPUT.PUT_LINE('================================================================');
    END student_transcript;

    -- ========================================================================
    -- PROCEDURE: course_report
    -- Purpose  : for each course of a department (all when NULL) prints
    --            seats left and the A-F grade distribution
    -- Params   : p_department IN VARCHAR2 DEFAULT NULL
    -- Rules    : R3 (seats), R6 (letters)
    -- ========================================================================
    PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL) IS
        -- explicit outer cursor over the courses
        CURSOR cur_courses IS
            SELECT course_id, course_code, course_name, department
              FROM courses
             WHERE p_department IS NULL
                OR department = p_department
             ORDER BY course_code;

        -- inner cursor with a parameter over the enrollments of one course
        CURSOR cur_enrollments(cp_course_id NUMBER) IS
            SELECT score
              FROM enrollments
             WHERE course_id = cp_course_id;

        r_course    cur_courses%ROWTYPE;
        v_a         NUMBER;
        v_b         NUMBER;
        v_c         NUMBER;
        v_d         NUMBER;
        v_f         NUMBER;
        v_ungraded  NUMBER;
        v_course_no NUMBER := 0;
    BEGIN
        DBMS_OUTPUT.PUT_LINE('================================================================');
        DBMS_OUTPUT.PUT_LINE('COURSE REPORT: ' || NVL(p_department, 'ALL DEPARTMENTS'));
        DBMS_OUTPUT.PUT_LINE('================================================================');

        OPEN cur_courses;
        LOOP
            FETCH cur_courses INTO r_course;
            EXIT WHEN cur_courses%NOTFOUND;

            v_course_no := v_course_no + 1;
            v_a := 0;
            v_b := 0;
            v_c := 0;
            v_d := 0;
            v_f := 0;
            v_ungraded := 0;

            FOR r_enr IN cur_enrollments(r_course.course_id) LOOP
                CASE reg_util_pkg.letter_grade(r_enr.score)
                    WHEN reg_constants_pkg.c_letter_a THEN v_a := v_a + 1;
                    WHEN reg_constants_pkg.c_letter_b THEN v_b := v_b + 1;
                    WHEN reg_constants_pkg.c_letter_c THEN v_c := v_c + 1;
                    WHEN reg_constants_pkg.c_letter_d THEN v_d := v_d + 1;
                    WHEN reg_constants_pkg.c_letter_f THEN v_f := v_f + 1;
                    ELSE v_ungraded := v_ungraded + 1;   -- NULL score
                END CASE;
            END LOOP;

            DBMS_OUTPUT.PUT_LINE(RPAD(r_course.course_code, 9) || RPAD(r_course.course_name, 30)
                                 || ' Seats left: ' || reg_util_pkg.seats_left(r_course.course_id));
            DBMS_OUTPUT.PUT_LINE('         A:' || v_a || '  B:' || v_b || '  C:' || v_c
                                 || '  D:' || v_d || '  F:' || v_f
                                 || '  Ungraded:' || v_ungraded);
        END LOOP;
        CLOSE cur_courses;

        IF v_course_no = 0 THEN
            DBMS_OUTPUT.PUT_LINE('No courses found for ' || p_department);
        END IF;
        DBMS_OUTPUT.PUT_LINE('================================================================');
    END course_report;


    -- ========================================================================
    -- PROCEDURE: audit_report
    -- Purpose  : prints every enrollment that has audit rows since p_since,
    --            then one line per change in the order they happened, and
    --            finally the number of inserts, updates and deletes
    -- Params   : p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP) (today)
    -- Rules    : R7
    -- ========================================================================
    PROCEDURE audit_report(p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)) IS
        -- explicit outer cursor: the distinct enrollments with audit rows
        CURSOR cur_enrollments IS
            SELECT DISTINCT a.enrollment_id, a.student_id, c.course_code
              FROM enrollment_audit a
              LEFT JOIN courses c ON c.course_id = a.course_id
             WHERE a.changed_at >= p_since
             ORDER BY a.enrollment_id;

        -- inner cursor with a parameter: the audit rows of one enrollment
        CURSOR cur_changes(p_enrollment_id NUMBER) IS
            SELECT action, old_status, new_status, old_score, new_score,
                   old_grade, new_grade, changed_by, changed_at
              FROM enrollment_audit
             WHERE enrollment_id = p_enrollment_id
               AND changed_at >= p_since
             ORDER BY changed_at, audit_id;

        r_enr      cur_enrollments%ROWTYPE;
        v_line     VARCHAR2(400);
        v_inserts  NUMBER := 0;
        v_updates  NUMBER := 0;
        v_deletes  NUMBER := 0;
    BEGIN
        DBMS_OUTPUT.PUT_LINE('================================================================');
        DBMS_OUTPUT.PUT_LINE('AUDIT REPORT since ' || TO_CHAR(p_since, 'DD-MON-YYYY HH24:MI:SS'));
        DBMS_OUTPUT.PUT_LINE('================================================================');

        OPEN cur_enrollments;
        LOOP
            FETCH cur_enrollments INTO r_enr;
            EXIT WHEN cur_enrollments%NOTFOUND;

            DBMS_OUTPUT.PUT_LINE('Enrollment ' || r_enr.enrollment_id
                                 || ' | ' || reg_util_pkg.student_name(r_enr.student_id)
                                 || ' | ' || r_enr.course_code);

            FOR r IN cur_changes(r_enr.enrollment_id) LOOP
                v_line := '  ' || r.action
                          || ' | score ' || NVL(TO_CHAR(r.old_score), '-') || ' -> ' || NVL(TO_CHAR(r.new_score), '-')
                          || ' | grade ' || NVL(r.old_grade, '-') || ' -> ' || NVL(r.new_grade, '-');

                -- show the status only when it changed
                IF NVL(r.old_status, '-') <> NVL(r.new_status, '-') THEN
                    v_line := v_line || ' | status ' || NVL(r.old_status, '-') || ' -> ' || NVL(r.new_status, '-');
                END IF;

                v_line := v_line || ' | by ' || r.changed_by || ' at ' || TO_CHAR(r.changed_at, 'HH24:MI:SS');
                DBMS_OUTPUT.PUT_LINE(v_line);

                CASE r.action
                    WHEN 'I' THEN v_inserts := v_inserts + 1;
                    WHEN 'U' THEN v_updates := v_updates + 1;
                    WHEN 'D' THEN v_deletes := v_deletes + 1;
                    ELSE NULL;
                END CASE;
            END LOOP;
        END LOOP;
        CLOSE cur_enrollments;

        DBMS_OUTPUT.PUT_LINE('----------------------------------------------------------------');
        DBMS_OUTPUT.PUT_LINE('Inserts: ' || v_inserts || ' | Updates: ' || v_updates
                             || ' | Deletes: ' || v_deletes);
        DBMS_OUTPUT.PUT_LINE('================================================================');
    END audit_report;

END report_pkg;
/

SELECT object_name, object_type, status
  FROM user_objects
 WHERE object_name = 'REPORT_PKG'
 ORDER BY object_type;

-- Quick test: one score update audited, report printed, then undone
SET SERVEROUTPUT ON SIZE UNLIMITED;
DECLARE
    v_start TIMESTAMP := SYSTIMESTAMP;
BEGIN
    UPDATE enrollments SET score = score WHERE enrollment_id = 1;
    report_pkg.audit_report(v_start);
    ROLLBACK;
END;
/
