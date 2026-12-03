-- =============================================================================
-- File: 05_report_pkg.sql
-- Phase 4: report_pkg - Reports and Tuition (INSY 8311 - Assignment 5)
--
-- PACKAGE: report_pkg
-- Purpose: Tuition calculation functions, student transcript, and course reports
-- Public : tuition_for_student, tuition_for_credits, student_transcript,
--          course_report
-- Author : INEZA ANGE PROMISE  ID: 29803
-- =============================================================================

CREATE OR REPLACE PACKAGE report_pkg IS

    -- tuition of one student (Active enrollments only)
    FUNCTION tuition_for_student(p_student_id NUMBER) RETURN NUMBER;

    -- tuition for a number of credits
    FUNCTION tuition_for_credits(p_credits NUMBER) RETURN NUMBER;

    -- one line per course, then GPA, credits and tuition
    PROCEDURE student_transcript(p_student_id IN NUMBER);

    -- seats left and grade distribution per course
    PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL);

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

END report_pkg;
/

-- ===========================================
-- VERIFICATION (Phase 4)
-- ===========================================
SET SERVEROUTPUT ON;

-- 4.1 package tuition vs Phase 0 baseline (must be equal)
SELECT s.student_id,
       NVL(SUM(c.credits), 0) * 150000                AS baseline,
       report_pkg.tuition_for_student(s.student_id)   AS from_package,
       reg_util_pkg.format_rwf(report_pkg.tuition_for_student(s.student_id)) AS formatted
FROM students s
LEFT JOIN enrollments e ON e.student_id = s.student_id AND e.status = 'Active'
LEFT JOIN courses c     ON c.course_id  = e.course_id
WHERE s.student_id BETWEEN 1001 AND 1010
GROUP BY s.student_id
ORDER BY s.student_id;

-- 4.2 transcript
EXEC report_pkg.student_transcript(1001);

-- 4.3 course report (Computer Science must match the Phase 0 query)
EXEC report_pkg.course_report('Computer Science');

-- all departments
EXEC report_pkg.course_report;