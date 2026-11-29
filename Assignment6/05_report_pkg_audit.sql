-- =====================================================
-- 05_report_pkg_audit.sql  |  Phase 4
-- report_pkg from Assignment 5 + new audit_report (Assignment 6)
-- Author: Sharangabo Marvin Joseph | ID: 29729
-- =====================================================
SET SERVEROUTPUT ON

-- ===========================================
-- PACKAGE : report_pkg
-- Purpose : tuition and reports for the Finance Office (A5: R6, R10)
--           + audit report of ENROLLMENT_AUDIT (A6: R7)
-- Public  : tuition_for_student, tuition_for_credits,
--           student_transcript, course_report, audit_report
-- Author  : Sharangabo Marvin Joseph | ID: 29729
-- ===========================================
CREATE OR REPLACE PACKAGE report_pkg IS

    -- tuition of one student (Active enrollments only)
    FUNCTION tuition_for_student(p_student_id NUMBER) RETURN NUMBER;

    -- tuition for a number of credits
    FUNCTION tuition_for_credits(p_credits NUMBER) RETURN NUMBER;

    -- one line per course, then GPA, credits and tuition
    PROCEDURE student_transcript(p_student_id IN NUMBER);

    -- seats left and grade distribution per course
    PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL);

    -- NEW (A6): all audited changes since p_since (default: today)
    PROCEDURE audit_report(p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP));

END report_pkg;
/

CREATE OR REPLACE PACKAGE BODY report_pkg IS

    -- -------------------------------------------
    -- tuition_for_credits
    -- Purpose : tuition for a number of credits
    -- Params  : p_credits
    -- Rules   : R10 (credits * rate per credit)
    -- -------------------------------------------
    FUNCTION tuition_for_credits(p_credits NUMBER) RETURN NUMBER IS
    BEGIN
        RETURN NVL(p_credits, 0) * reg_constants_pkg.c_tuition_per_credit;
    END tuition_for_credits;

    -- -------------------------------------------
    -- tuition_for_student
    -- Purpose : tuition for one student
    -- Params  : p_student_id
    -- Rules   : R10 (Active enrollments only), calls tuition_for_credits
    -- -------------------------------------------
    FUNCTION tuition_for_student(p_student_id NUMBER) RETURN NUMBER IS
        v_credits NUMBER;
    BEGIN
        SELECT NVL(SUM(c.credits), 0) INTO v_credits
        FROM enrollments e
        JOIN courses c ON c.course_id = e.course_id
        WHERE e.student_id = p_student_id
          AND e.status = reg_constants_pkg.c_enroll_active;

        RETURN tuition_for_credits(v_credits);
    END tuition_for_student;

    -- -------------------------------------------
    -- student_transcript
    -- Purpose : print all courses of a student, then GPA,
    --           total credits and tuition
    -- Params  : p_student_id
    -- Rules   : R6 (grade), R10 (tuition) - cursor FOR loop
    -- -------------------------------------------
    PROCEDURE student_transcript(p_student_id IN NUMBER) IS
        v_gpa     students.gpa%TYPE;
        v_credits NUMBER := 0;
        v_lines   NUMBER := 0;
    BEGIN
        -- the student must exist
        BEGIN
            SELECT gpa INTO v_gpa
            FROM students
            WHERE student_id = p_student_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                DBMS_OUTPUT.PUT_LINE('Student ' || p_student_id || ' not found.');
                RETURN;
        END;

        DBMS_OUTPUT.PUT_LINE('Transcript: ' || reg_util_pkg.student_name(p_student_id)
                             || ' (' || p_student_id || ')');
        DBMS_OUTPUT.PUT_LINE('-------------------------------------------------------');

        -- one line per course (cursor FOR loop)
        FOR r IN (SELECT c.course_code, c.course_name, c.credits, e.score, e.status
                  FROM enrollments e
                  JOIN courses c ON c.course_id = e.course_id
                  WHERE e.student_id = p_student_id
                  ORDER BY c.course_code) LOOP

            DBMS_OUTPUT.PUT_LINE(RPAD(r.course_code, 8)
                                 || RPAD(r.course_name, 32)
                                 || r.credits || ' cr   '
                                 || RPAD(NVL(TO_CHAR(r.score), 'Not graded'), 12)
                                 || NVL(reg_util_pkg.letter_grade(r.score), '-'));

            -- only Active enrollments count for credits (R10)
            IF r.status = reg_constants_pkg.c_enroll_active THEN
                v_credits := v_credits + r.credits;
            END IF;

            v_lines := v_lines + 1;
        END LOOP;

        IF v_lines = 0 THEN
            DBMS_OUTPUT.PUT_LINE('No enrollments.');
        END IF;

        DBMS_OUTPUT.PUT_LINE('-------------------------------------------------------');
        DBMS_OUTPUT.PUT_LINE('GPA           : ' || NVL(TO_CHAR(v_gpa, 'FM0.00'), 'none'));
        DBMS_OUTPUT.PUT_LINE('Total credits : ' || v_credits);
        DBMS_OUTPUT.PUT_LINE('Tuition       : '
                             || reg_util_pkg.format_rwf(tuition_for_credits(v_credits)));
    END student_transcript;

    -- -------------------------------------------
    -- course_report
    -- Purpose : per course - seats left and grade distribution
    -- Params  : p_department (NULL = all departments)
    -- Rules   : R3 (seats), R6 (grades)
    --           explicit outer cursor + inner cursor with a parameter
    -- -------------------------------------------
    PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL) IS

        -- outer cursor: the courses
        CURSOR c_courses IS
            SELECT course_id, course_code, course_name, department
            FROM courses
            WHERE p_department IS NULL
               OR department = p_department
            ORDER BY department, course_code;

        -- inner cursor: the scores of ONE course
        CURSOR c_scores(p_course_id NUMBER) IS
            SELECT score
            FROM enrollments
            WHERE course_id = p_course_id;

        v_course   c_courses%ROWTYPE;
        v_grade    VARCHAR2(2);
        v_a        NUMBER;
        v_b        NUMBER;
        v_c        NUMBER;
        v_d        NUMBER;
        v_f        NUMBER;
        v_ungraded NUMBER;
        v_found    NUMBER := 0;
    BEGIN
        OPEN c_courses;
        LOOP
            FETCH c_courses INTO v_course;
            EXIT WHEN c_courses%NOTFOUND;

            v_found := v_found + 1;

            -- reset the counts for this course
            v_a := 0; v_b := 0; v_c := 0; v_d := 0; v_f := 0; v_ungraded := 0;

            -- count the grades of this course
            FOR s IN c_scores(v_course.course_id) LOOP
                v_grade := reg_util_pkg.letter_grade(s.score);

                CASE v_grade
                    WHEN 'A' THEN v_a := v_a + 1;
                    WHEN 'B' THEN v_b := v_b + 1;
                    WHEN 'C' THEN v_c := v_c + 1;
                    WHEN 'D' THEN v_d := v_d + 1;
                    WHEN 'F' THEN v_f := v_f + 1;
                    ELSE v_ungraded := v_ungraded + 1;   -- NULL score
                END CASE;
            END LOOP;

            DBMS_OUTPUT.PUT_LINE(v_course.course_code || ' - ' || v_course.course_name
                                 || ' (' || v_course.department || ')');
            DBMS_OUTPUT.PUT_LINE('   Seats left: ' || reg_util_pkg.seats_left(v_course.course_id));
            DBMS_OUTPUT.PUT_LINE('   A=' || v_a || '  B=' || v_b || '  C=' || v_c
                                 || '  D=' || v_d || '  F=' || v_f
                                 || '  Ungraded=' || v_ungraded);
        END LOOP;
        CLOSE c_courses;

        IF v_found = 0 THEN
            DBMS_OUTPUT.PUT_LINE('No courses found for department: ' || p_department);
        END IF;
    END course_report;

    -- -------------------------------------------
    -- show (private helper, NEW in A6)
    -- Purpose : print '-' instead of an empty value
    -- -------------------------------------------
    FUNCTION show(p_value IN VARCHAR2) RETURN VARCHAR2 IS
    BEGIN
        RETURN NVL(p_value, '-');
    END show;

    -- -------------------------------------------
    -- audit_report (NEW in A6)
    -- Purpose : print every audited change since p_since,
    --           grouped by enrollment, then I/U/D totals
    -- Params  : p_since (default = midnight today)
    -- Rules   : R7 - explicit outer cursor + inner cursor
    --           with a parameter (cursor FOR loop)
    -- -------------------------------------------
    PROCEDURE audit_report(p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)) IS

        -- outer cursor: each enrollment with audit rows since p_since
        CURSOR c_enrollments IS
            SELECT DISTINCT a.enrollment_id,
                   s.first_name || ' ' || s.last_name AS student_name,
                   c.course_code
            FROM enrollment_audit a
            LEFT JOIN students s ON s.student_id = a.student_id
            LEFT JOIN courses  c ON c.course_id  = a.course_id
            WHERE a.changed_at >= p_since
            ORDER BY a.enrollment_id;

        -- inner cursor: the changes of ONE enrollment, in order
        CURSOR c_changes(p_enrollment_id NUMBER) IS
            SELECT action, old_status, new_status, old_score, new_score,
                   old_grade, new_grade, changed_by, changed_at
            FROM enrollment_audit
            WHERE enrollment_id = p_enrollment_id
              AND changed_at >= p_since
            ORDER BY audit_id;

        v_enr      c_enrollments%ROWTYPE;
        v_inserts  NUMBER := 0;
        v_updates  NUMBER := 0;
        v_deletes  NUMBER := 0;
    BEGIN
        DBMS_OUTPUT.PUT_LINE('===== Audit report since '
                             || TO_CHAR(p_since, 'YYYY-MM-DD HH24:MI:SS') || ' =====');

        -- outer loop: explicit OPEN / FETCH / CLOSE
        OPEN c_enrollments;
        LOOP
            FETCH c_enrollments INTO v_enr;
            EXIT WHEN c_enrollments%NOTFOUND;

            DBMS_OUTPUT.PUT_LINE('Enrollment ' || v_enr.enrollment_id || ' | '
                                 || v_enr.student_name || ' | ' || v_enr.course_code);

            -- inner loop: cursor FOR loop with a parameter
            FOR r IN c_changes(v_enr.enrollment_id) LOOP
                DBMS_OUTPUT.PUT_LINE('  ' || r.action
                    || ' | status ' || show(r.old_status) || ' -> ' || show(r.new_status)
                    || ' | score '  || show(TO_CHAR(r.old_score)) || ' -> ' || show(TO_CHAR(r.new_score))
                    || ' | grade '  || show(r.old_grade) || ' -> ' || show(r.new_grade)
                    || ' | by ' || r.changed_by || ' at ' || TO_CHAR(r.changed_at, 'HH24:MI:SS'));

                -- count each type of change with CASE
                CASE r.action
                    WHEN 'I' THEN v_inserts := v_inserts + 1;
                    WHEN 'U' THEN v_updates := v_updates + 1;
                    WHEN 'D' THEN v_deletes := v_deletes + 1;
                    ELSE NULL;
                END CASE;
            END LOOP;
        END LOOP;
        CLOSE c_enrollments;

        DBMS_OUTPUT.PUT_LINE('-----');
        DBMS_OUTPUT.PUT_LINE('Inserts: ' || v_inserts
                             || ' | Updates: ' || v_updates
                             || ' | Deletes: ' || v_deletes);
    END audit_report;

END report_pkg;
/

SHOW ERRORS

-- ===========================================
-- VERIFICATION (Phase 4)
-- ===========================================

-- 4.0 package compiled
SELECT object_type, status
FROM   user_objects
WHERE  object_name = 'REPORT_PKG';

-- 4.1 audit report test: one update -> one audit row -> report -> undo
BEGIN
    UPDATE enrollments SET score = score WHERE enrollment_id = 16;
    report_pkg.audit_report;
END;
/
ROLLBACK;

-- 4.2 old Assignment 5 procedure still works
EXEC report_pkg.student_transcript(1001);
