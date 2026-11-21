-- ===========================================
-- PACKAGE : report_pkg
-- Purpose : Tuition calculations and academic reports.
-- Public  : tuition_for_student,
--           tuition_for_credits,
--           student_transcript,
--           course_report
-- Author  :SHEJA SANDRA | ID:29549
-- ===========================================

CREATE OR REPLACE PACKAGE report_pkg AS

    FUNCTION tuition_for_student(
        p_student_id IN NUMBER
    ) RETURN NUMBER;

    FUNCTION tuition_for_credits(
        p_credits IN NUMBER
    ) RETURN NUMBER;

    PROCEDURE student_transcript(
        p_student_id IN NUMBER
    );

    PROCEDURE course_report(
        p_department IN VARCHAR2 DEFAULT NULL
    );

END report_pkg;
/
CREATE OR REPLACE PACKAGE BODY report_pkg AS

    -- ===========================================
    -- Routine : tuition_for_credits
    -- Purpose : Calculates tuition using the
    --           rate per credit.
    -- Parameters: p_credits IN NUMBER
    -- Rules   : R10
    -- ===========================================
    FUNCTION tuition_for_credits(
        p_credits IN NUMBER
    ) RETURN NUMBER
    IS
    BEGIN
        RETURN NVL(p_credits, 0) *
               reg_constants_pkg.c_tuition_per_credit;
    END tuition_for_credits;


    -- ===========================================
    -- Routine : tuition_for_student
    -- Purpose : Calculates tuition from a student's
    --           Active enrollments.
    -- Parameters: p_student_id IN NUMBER
    -- Rules   : R10
    -- ===========================================
    FUNCTION tuition_for_student(
        p_student_id IN NUMBER
    ) RETURN NUMBER
    IS
        v_total_credits NUMBER;
    BEGIN
        SELECT NVL(SUM(c.credits), 0)
        INTO v_total_credits
        FROM students s
        LEFT JOIN enrollments e
            ON s.student_id = e.student_id
            AND e.status = reg_constants_pkg.c_enrollment_active
        LEFT JOIN courses c
            ON e.course_id = c.course_id
        WHERE s.student_id = p_student_id;

        RETURN tuition_for_credits(v_total_credits);
    END tuition_for_student;
        -- ===========================================
    -- Routine : student_transcript
    -- Purpose : Displays a student's academic record.
    -- Parameters: p_student_id IN NUMBER
    -- Rules   : R10 (tuition calculation)
    -- ===========================================
    PROCEDURE student_transcript(
        p_student_id IN NUMBER
    )
    IS
        v_student_name VARCHAR2(200);
        v_gpa students.gpa%TYPE;
        v_total_credits NUMBER := 0;

    BEGIN
        SELECT first_name || ' ' || last_name, gpa
        INTO v_student_name, v_gpa
        FROM students
        WHERE student_id = p_student_id;

        DBMS_OUTPUT.PUT_LINE('STUDENT TRANSCRIPT');
        DBMS_OUTPUT.PUT_LINE('Student: ' || v_student_name);
        DBMS_OUTPUT.PUT_LINE('--------------------------------');

        FOR rec IN (
            SELECT
                c.course_code,
                c.course_name,
                c.credits,
                e.score,
                e.grade
            FROM enrollments e
            JOIN courses c
                ON e.course_id = c.course_id
            WHERE e.student_id = p_student_id
            ORDER BY c.course_code
        )
        LOOP
            DBMS_OUTPUT.PUT_LINE(
                rec.course_code || ' - ' ||
                rec.course_name ||
                ' | Credits: ' || rec.credits ||
                ' | Score: ' ||
                NVL(TO_CHAR(rec.score), 'Not graded') ||
                ' | Grade: ' ||
                NVL(rec.grade, 'Not graded')
            );

            v_total_credits := v_total_credits + rec.credits;
        END LOOP;

        DBMS_OUTPUT.PUT_LINE('--------------------------------');
        DBMS_OUTPUT.PUT_LINE('GPA: ' || TO_CHAR(v_gpa, 'FM990.00'));
        DBMS_OUTPUT.PUT_LINE('Total credits: ' || v_total_credits);

        DBMS_OUTPUT.PUT_LINE(
            'Tuition: ' ||
            reg_util_pkg.format_rwf(
                tuition_for_student(p_student_id)
            )
        );
    END student_transcript;
        -- ===========================================
    -- Routine : course_report
    -- Purpose : Displays course enrollment and
    --           grade distribution information.
    -- Parameters: p_department IN VARCHAR2 DEFAULT NULL
    -- Rules   : R6 (letter grades)
    -- ===========================================
   PROCEDURE course_report(
    p_department IN VARCHAR2
)
    IS
        -- Explicit outer cursor
        CURSOR c_courses IS
            SELECT course_id, course_code, course_name, department
            FROM courses
            WHERE p_department IS NULL
               OR department = p_department
            ORDER BY course_code;

        -- Parameterized inner cursor
        CURSOR c_enrollments(p_course_id NUMBER) IS
            SELECT score
            FROM enrollments
            WHERE course_id = p_course_id;

        v_course c_courses%ROWTYPE;
        v_a NUMBER;
        v_b NUMBER;
        v_c NUMBER;
        v_d NUMBER;
        v_f NUMBER;
        v_ungraded NUMBER;
        v_grade VARCHAR2(1);

    BEGIN
        OPEN c_courses;

        LOOP
            FETCH c_courses INTO v_course;
            EXIT WHEN c_courses%NOTFOUND;

            v_a := 0;
            v_b := 0;
            v_c := 0;
            v_d := 0;
            v_f := 0;
            v_ungraded := 0;

            DBMS_OUTPUT.PUT_LINE('--------------------------------');
            DBMS_OUTPUT.PUT_LINE(
                v_course.course_code || ' - ' ||
                v_course.course_name
            );

            DBMS_OUTPUT.PUT_LINE(
                'Department: ' || v_course.department
            );

            DBMS_OUTPUT.PUT_LINE(
                'Seats left: ' ||
                reg_util_pkg.seats_left(v_course.course_id)
            );

            FOR rec IN c_enrollments(v_course.course_id)
            LOOP
                v_grade := reg_util_pkg.letter_grade(rec.score);

                IF rec.score IS NULL THEN
                    v_ungraded := v_ungraded + 1;
                ELSIF v_grade = 'A' THEN
                    v_a := v_a + 1;
                ELSIF v_grade = 'B' THEN
                    v_b := v_b + 1;
                ELSIF v_grade = 'C' THEN
                    v_c := v_c + 1;
                ELSIF v_grade = 'D' THEN
                    v_d := v_d + 1;
                ELSIF v_grade = 'F' THEN
                    v_f := v_f + 1;
                END IF;
            END LOOP;

            DBMS_OUTPUT.PUT_LINE(
                'Grades: A=' || v_a ||
                ', B=' || v_b ||
                ', C=' || v_c ||
                ', D=' || v_d ||
                ', F=' || v_f ||
                ', Ungraded=' || v_ungraded
            );

        END LOOP;

        CLOSE c_courses;

    END course_report;

END report_pkg;
/
SELECT object_name, object_type, status
FROM user_objects
WHERE object_name = 'REPORT_PKG'
ORDER BY object_type;

SELECT s.student_id,
       s.first_name || ' ' || s.last_name AS full_name,
       report_pkg.tuition_for_student(s.student_id) AS tuition
FROM students s
WHERE s.student_id BETWEEN 1001 AND 1010
ORDER BY s.student_id;

SET SERVEROUTPUT ON;

BEGIN
    report_pkg.student_transcript(1001);
END;
/
SELECT c.course_code, e.score, e.grade
FROM enrollments e
JOIN courses c ON e.course_id = c.course_id
WHERE e.student_id = 1001
  AND c.course_code = 'CS201';
  
  SELECT e.enrollment_id,
       e.student_id,
       c.course_code,
       e.score,
       e.grade AS stored_grade,
       reg_util_pkg.letter_grade(e.score) AS expected_grade
FROM enrollments e
JOIN courses c ON e.course_id = c.course_id
WHERE e.score IS NOT NULL
  AND e.grade <> reg_util_pkg.letter_grade(e.score)
ORDER BY e.student_id, c.course_code;

SAVEPOINT before_grade_correction;

UPDATE enrollments e
SET grade = reg_util_pkg.letter_grade(e.score)
WHERE e.score IS NOT NULL
  AND NVL(e.grade, '?') <>
      NVL(reg_util_pkg.letter_grade(e.score), '?');
      
      SELECT e.enrollment_id,
       e.student_id,
       c.course_code,
       e.score,
       e.grade AS stored_grade,
       reg_util_pkg.letter_grade(e.score) AS expected_grade
FROM enrollments e
JOIN courses c ON e.course_id = c.course_id
WHERE e.score IS NOT NULL
  AND NVL(e.grade, '?') <>
      NVL(reg_util_pkg.letter_grade(e.score), '?')
ORDER BY e.student_id, c.course_code;
COMMIT;
SET SERVEROUTPUT ON;

BEGIN
    report_pkg.student_transcript(1001);
END;
/
SET SERVEROUTPUT ON;

BEGIN
    report_pkg.course_report('Computer Science');
END;
/