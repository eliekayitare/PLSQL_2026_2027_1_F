-- Phase 4 — Create REPORT_PKG

CREATE OR REPLACE PACKAGE report_pkg AS

    -- Calculate tuition using a student's active enrollments
    FUNCTION tuition_for_student(
        p_student_id IN NUMBER
    ) RETURN NUMBER;

    -- Calculate tuition using total credits
    FUNCTION tuition_for_credits(
        p_credits IN NUMBER
    ) RETURN NUMBER;

    -- Display a student's transcript
    PROCEDURE student_transcript(
        p_student_id IN NUMBER
    );

    -- Display course information by department
    PROCEDURE course_report(
        p_department IN VARCHAR2 DEFAULT NULL
    );

END report_pkg;
/

SELECT object_name, object_type, status
FROM user_objects
WHERE object_name = 'REPORT_PKG'
ORDER BY object_type;

-- Step 2: Create the package body


CREATE OR REPLACE PACKAGE BODY report_pkg AS

    -- Tuition for credits
    FUNCTION tuition_for_credits(
        p_credits IN NUMBER
    ) RETURN NUMBER
    IS
    BEGIN
        RETURN p_credits *
               reg_constants_pkg.c_tuition_per_credit;
    END tuition_for_credits;


    -- Tuition for a student
    FUNCTION tuition_for_student(
        p_student_id IN NUMBER
    ) RETURN NUMBER
    IS
        v_total_credits NUMBER;
    BEGIN
        SELECT NVL(SUM(c.credits), 0)
        INTO v_total_credits
        FROM enrollments e
        JOIN courses c
          ON e.course_id = c.course_id
        WHERE e.student_id = p_student_id
          AND e.status = reg_constants_pkg.c_enrollment_active;

        RETURN tuition_for_credits(v_total_credits);
    END tuition_for_student;


    -- Student transcript using cursor FOR loop
    PROCEDURE student_transcript(
        p_student_id IN NUMBER
    )
    IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE('STUDENT TRANSCRIPT');
        DBMS_OUTPUT.PUT_LINE(
            'Student: ' ||
            reg_util_pkg.student_name(p_student_id)
        );

        FOR rec IN (
            SELECT c.course_code,
                   c.course_name,
                   c.credits,
                   e.score,
                   e.grade,
                   e.status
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
                ' | Grade: ' || NVL(rec.grade, 'N/A') ||
                ' | Status: ' || rec.status
            );
        END LOOP;
    END student_transcript;


    -- Course report
    PROCEDURE course_report(
        p_department IN VARCHAR2 DEFAULT NULL
    )
    IS
        CURSOR course_cursor IS
            SELECT course_id,
                   course_code,
                   course_name,
                   department,
                   credits
            FROM courses
            WHERE p_department IS NULL
               OR UPPER(department) = UPPER(p_department)
            ORDER BY course_code;

        CURSOR grade_cursor(
            cp_course_id NUMBER
        )
        IS
            SELECT
                COUNT(CASE WHEN score >= 90 THEN 1 END) grade_a,
                COUNT(CASE WHEN score >= 80 AND score < 90 THEN 1 END) grade_b,
                COUNT(CASE WHEN score >= 70 AND score < 80 THEN 1 END) grade_c,
                COUNT(CASE WHEN score >= 60 AND score < 70 THEN 1 END) grade_d,
                COUNT(CASE WHEN score < 60 THEN 1 END) grade_f,
                COUNT(CASE WHEN score IS NULL THEN 1 END) ungraded
            FROM enrollments
            WHERE course_id = cp_course_id;

        v_course course_cursor%ROWTYPE;
        v_grade grade_cursor%ROWTYPE;

    BEGIN
        DBMS_OUTPUT.PUT_LINE('COURSE REPORT');
        DBMS_OUTPUT.PUT_LINE('----------------------------');

        OPEN course_cursor;

        LOOP
            FETCH course_cursor INTO v_course;
            EXIT WHEN course_cursor%NOTFOUND;

            DBMS_OUTPUT.PUT_LINE(
                v_course.course_code || ' - ' ||
                v_course.course_name ||
                ' | Department: ' || v_course.department ||
                ' | Credits: ' || v_course.credits ||
                ' | Seats left: ' ||
                reg_util_pkg.seats_left(v_course.course_id)
            );

            OPEN grade_cursor(v_course.course_id);
            FETCH grade_cursor INTO v_grade;
            CLOSE grade_cursor;

            DBMS_OUTPUT.PUT_LINE(
                'A: ' || v_grade.grade_a ||
                ' | B: ' || v_grade.grade_b ||
                ' | C: ' || v_grade.grade_c ||
                ' | D: ' || v_grade.grade_d ||
                ' | F: ' || v_grade.grade_f ||
                ' | Ungraded: ' || v_grade.ungraded
            );

            DBMS_OUTPUT.PUT_LINE('----------------------------');

        END LOOP;

        CLOSE course_cursor;

    END course_report;

END report_pkg;
/

SELECT object_name, object_type, status
FROM user_objects
WHERE object_name = 'REPORT_PKG'
ORDER BY object_type;

SET SERVEROUTPUT ON;

BEGIN
    DBMS_OUTPUT.PUT_LINE(
        'Tuition: ' || report_pkg.tuition_for_student(1001) || ' RWF'
    );
END;
/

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