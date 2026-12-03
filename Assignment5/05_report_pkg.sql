-- ============================================================
-- Assignment 5: Registrar Module 2.0 - Packages
-- Author : HABYARIMANA NSHUTI Remy
-- ID     : 20252SEN075
-- Course : INSY 8311 - Database Development with PL/SQL
-- University: Adventist University of Central Africa (AUCA)
-- Database: Oracle SQL / XEPDB1
-- ============================================================

-- PHASE 4: REPORTING AND TUITION PACKAGE

CREATE OR REPLACE PACKAGE report_pkg AS
    FUNCTION tuition_for_student(p_student_id NUMBER) RETURN NUMBER;
    FUNCTION tuition_for_credits(p_credits NUMBER) RETURN NUMBER;
    PROCEDURE student_transcript(p_student_id IN NUMBER);
    PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL);
END report_pkg;
/

CREATE OR REPLACE PACKAGE BODY report_pkg AS
    -- Tuition for credits applies the central rate constant (R10).
    FUNCTION tuition_for_credits(p_credits NUMBER) RETURN NUMBER IS
    BEGIN
        RETURN NVL(p_credits, 0) * reg_constants_pkg.c_tuition_rate;
    END tuition_for_credits;

    -- Sum credits over the student's Active enrollments; delegate calculation.
    FUNCTION tuition_for_student(p_student_id NUMBER) RETURN NUMBER IS
        v_credits NUMBER;
    BEGIN
        SELECT NVL(SUM(c.credits), 0)
        INTO v_credits
        FROM ENROLLMENTS e
        JOIN COURSES c ON c.course_id = e.course_id
        WHERE e.student_id = p_student_id
          AND e.status = reg_constants_pkg.c_enrollment_active;

        RETURN tuition_for_credits(v_credits);
    END tuition_for_student;

    -- Print one transcript line per enrollment, followed by GPA and tuition.
    PROCEDURE student_transcript(p_student_id IN NUMBER) IS
        v_name VARCHAR2(120);
        v_gpa NUMBER;
        v_total_credits NUMBER := 0;
    BEGIN
        v_name := reg_util_pkg.student_name(p_student_id);
        SELECT gpa INTO v_gpa FROM STUDENTS WHERE student_id = p_student_id;
        DBMS_OUTPUT.PUT_LINE('Transcript: ' || v_name);
        FOR r IN (
            SELECT c.course_code, c.course_name, c.credits, e.score, e.grade
            FROM ENROLLMENTS e
            JOIN COURSES c ON c.course_id = e.course_id
            WHERE e.student_id = p_student_id
            ORDER BY c.course_code
        ) LOOP
            v_total_credits := v_total_credits + NVL(r.credits, 0);
            DBMS_OUTPUT.PUT_LINE(
                r.course_code || ' | ' || r.course_name || ' | Credits: ' ||
                r.credits || ' | Score: ' || NVL(TO_CHAR(r.score), 'Not graded') ||
                ' | Grade: ' || NVL(r.grade, 'Not graded')
            );
        END LOOP;
        DBMS_OUTPUT.PUT_LINE('GPA: ' || NVL(TO_CHAR(v_gpa), 'N/A'));
        DBMS_OUTPUT.PUT_LINE('Total credits: ' || v_total_credits);
        DBMS_OUTPUT.PUT_LINE('Tuition: ' ||
            reg_util_pkg.format_rwf(tuition_for_student(p_student_id)));
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            DBMS_OUTPUT.PUT_LINE('Student not found.');
    END student_transcript;

    -- Explicit outer cursor and parameterized inner cursor for course enrollments.
    PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL) IS
        CURSOR c_courses IS
            SELECT c.course_id, c.course_code, c.course_name, d.department_name
            FROM COURSES c
            LEFT JOIN DEPARTMENTS d ON d.department_id = c.department_id
            WHERE p_department IS NULL
               OR UPPER(d.department_name) = UPPER(TRIM(p_department))
            ORDER BY c.course_code;

        CURSOR c_enrollments(p_course_id NUMBER) IS
            SELECT score FROM ENROLLMENTS
            WHERE course_id = p_course_id
              AND status = reg_constants_pkg.c_enrollment_active;

        v_a NUMBER;
        v_b NUMBER;
        v_c NUMBER;
        v_d NUMBER;
        v_f NUMBER;
        v_ungraded NUMBER;
        v_score NUMBER;
        v_course_id COURSES.course_id%TYPE;
        v_course_code COURSES.course_code%TYPE;
        v_course_name COURSES.course_name%TYPE;
        v_department_name DEPARTMENTS.department_name%TYPE;
    BEGIN
        OPEN c_courses;
        LOOP
            FETCH c_courses INTO
                -- record variables are declared below via a local record is not needed:
                v_course_id, v_course_code, v_course_name, v_department_name;
            EXIT WHEN c_courses%NOTFOUND;
            v_a := 0; v_b := 0; v_c := 0; v_d := 0; v_f := 0; v_ungraded := 0;
            OPEN c_enrollments(v_course_id);
            LOOP
                FETCH c_enrollments INTO v_score;
                EXIT WHEN c_enrollments%NOTFOUND;
                IF v_score IS NULL THEN
                    v_ungraded := v_ungraded + 1;
                ELSE
                    CASE reg_util_pkg.letter_grade(v_score)
                        WHEN 'A' THEN v_a := v_a + 1;
                        WHEN 'B' THEN v_b := v_b + 1;
                        WHEN 'C' THEN v_c := v_c + 1;
                        WHEN 'D' THEN v_d := v_d + 1;
                        WHEN 'F' THEN v_f := v_f + 1;
                    END CASE;
                END IF;
            END LOOP;
            CLOSE c_enrollments;
            DBMS_OUTPUT.PUT_LINE(v_course_code || ' - ' || v_course_name ||
                ' [' || v_department_name || '] Seats left: ' ||
                reg_util_pkg.seats_left(v_course_id) ||
                ' | A:' || v_a || ' B:' || v_b || ' C:' || v_c ||
                ' D:' || v_d || ' F:' || v_f || ' Ungraded:' || v_ungraded);
        END LOOP;
        CLOSE c_courses;
    EXCEPTION
        WHEN OTHERS THEN
            IF c_enrollments%ISOPEN THEN CLOSE c_enrollments; END IF;
            IF c_courses%ISOPEN THEN CLOSE c_courses; END IF;
            RAISE;
    END course_report;
END report_pkg;
/

SHOW ERRORS PACKAGE report_pkg;
SHOW ERRORS PACKAGE BODY report_pkg;

-- Tuition verification for students 1001 to 1010.
SELECT s.student_id,
       s.first_name || ' ' || s.last_name AS student_name,
       report_pkg.tuition_for_student(s.student_id) AS tuition_rwf
FROM STUDENTS s
WHERE s.student_id BETWEEN 1001 AND 1010
ORDER BY s.student_id;
