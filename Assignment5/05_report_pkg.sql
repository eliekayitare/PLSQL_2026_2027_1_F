-- PACKAGE: report_pkg
-- Purpose: Tuition calculation functions, student transcripts, and department course reports (R6, R7, R10)
-- Public : tuition_for_credits, tuition_for_student, student_transcript, course_report
-- Author : Tuyumvire Elissa | ID: 29736

SET SERVEROUTPUT ON SIZE UNLIMITED;

CREATE OR REPLACE PACKAGE report_pkg IS
    FUNCTION tuition_for_credits(p_credits IN NUMBER) RETURN NUMBER;
    FUNCTION tuition_for_student(p_student_id IN NUMBER) RETURN NUMBER;

    PROCEDURE student_transcript(p_student_id IN NUMBER);
    PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL);
END report_pkg;
/

CREATE OR REPLACE PACKAGE BODY report_pkg IS

    -- Public | Purpose: Multiply credits by tuition rate constant | Params: p_credits | Rule: R10
    FUNCTION tuition_for_credits(p_credits IN NUMBER) RETURN NUMBER IS
    BEGIN
        RETURN NVL(p_credits, 0) * reg_constants_pkg.c_tuition_per_credit;
    END tuition_for_credits;

    -- Public | Purpose: Calculate total tuition for student's Active courses | Params: p_student_id | Rule: R10
    FUNCTION tuition_for_student(p_student_id IN NUMBER) RETURN NUMBER IS
        v_total_credits NUMBER := 0;
    BEGIN
        SELECT NVL(SUM(c.credits), 0)
          INTO v_total_credits
          FROM enrollments e
          JOIN courses c ON e.course_id = c.course_id
         WHERE e.student_id = p_student_id
           AND e.status = reg_constants_pkg.c_status_active;

        RETURN tuition_for_credits(v_total_credits);
    END tuition_for_student;

    -- Public | Purpose: Print student transcript, GPA, credits, and tuition | Params: p_student_id | Rules: R6, R7, R10
    PROCEDURE student_transcript(p_student_id IN NUMBER) IS
        v_gpa           students.gpa%TYPE;
        v_total_credits NUMBER := 0;
        v_score_txt     VARCHAR2(20);
        v_grade_txt     VARCHAR2(5);

        CURSOR c_transcript IS
            SELECT c.course_code,
                   c.course_name,
                   c.credits,
                   e.score,
                   e.status
              FROM enrollments e
              JOIN courses c ON e.course_id = c.course_id
             WHERE e.student_id = p_student_id
             ORDER BY c.course_code;
    BEGIN
        SELECT gpa
          INTO v_gpa
          FROM students
         WHERE student_id = p_student_id;

        DBMS_OUTPUT.PUT_LINE('====================================================================');
        DBMS_OUTPUT.PUT_LINE('TRANSCRIPT: ' || reg_util_pkg.student_name(p_student_id) ||
                             ' (ID: ' || p_student_id || ')');
        DBMS_OUTPUT.PUT_LINE('====================================================================');

        FOR rec IN c_transcript LOOP
            IF rec.score IS NULL THEN
                v_score_txt := 'Not graded';
                v_grade_txt := '-';
            ELSE
                v_score_txt := TO_CHAR(rec.score, 'FM990.0');
                v_grade_txt := reg_util_pkg.letter_grade(rec.score);
            END IF;

            IF rec.status = reg_constants_pkg.c_status_active THEN
                v_total_credits := v_total_credits + rec.credits;
            END IF;

            DBMS_OUTPUT.PUT_LINE(RPAD(rec.course_code, 10) || ' | ' ||
                                 RPAD(rec.course_name, 30) || ' | ' ||
                                 rec.credits || ' cr | Score: ' ||
                                 RPAD(v_score_txt, 11) || ' | Grade: ' || v_grade_txt);
        END LOOP;

        DBMS_OUTPUT.PUT_LINE('--------------------------------------------------------------------');
        DBMS_OUTPUT.PUT_LINE('GPA: ' || TO_CHAR(NVL(v_gpa, 0), 'FM0.00') ||
                             ' | Active Credits: ' || v_total_credits ||
                             ' | Tuition: ' || reg_util_pkg.format_rwf(tuition_for_student(p_student_id)));
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            DBMS_OUTPUT.PUT_LINE('Student ' || p_student_id || ' not found.');
    END student_transcript;

    -- Public | Purpose: Print course seats left and grade distribution | Params: p_department | Rules: R3, R6
    PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL) IS
        CURSOR c_courses IS
            SELECT c.course_id,
                   c.course_code,
                   c.course_name,
                   c.department
              FROM courses c
             WHERE p_department IS NULL
                OR UPPER(c.department) = UPPER(TRIM(p_department))
             ORDER BY c.course_code;

        CURSOR c_enrollments(cp_course_id NUMBER) IS
            SELECT score
              FROM enrollments
             WHERE course_id = cp_course_id;

        v_course_id   courses.course_id%TYPE;
        v_course_code courses.course_code%TYPE;
        v_course_name courses.course_name%TYPE;
        v_dept_name   courses.department%TYPE;

        v_grade       VARCHAR2(2);
        v_a           NUMBER;
        v_b           NUMBER;
        v_c           NUMBER;
        v_d           NUMBER;
        v_f           NUMBER;
        v_ungraded    NUMBER;
    BEGIN
        DBMS_OUTPUT.PUT_LINE('=== Course Report (' || NVL(p_department, 'All Departments') || ') ===');

        OPEN c_courses;
        LOOP
            FETCH c_courses INTO v_course_id, v_course_code, v_course_name, v_dept_name;
            EXIT WHEN c_courses%NOTFOUND;

            v_a := 0; v_b := 0; v_c := 0; v_d := 0; v_f := 0; v_ungraded := 0;

            FOR enr IN c_enrollments(v_course_id) LOOP
                v_grade := reg_util_pkg.letter_grade(enr.score);

                IF v_grade IS NULL THEN
                    v_ungraded := v_ungraded + 1;
                ELSIF v_grade = 'A' THEN
                    v_a := v_a + 1;
                ELSIF v_grade = 'B' THEN
                    v_b := v_b + 1;
                ELSIF v_grade = 'C' THEN
                    v_c := v_c + 1;
                ELSIF v_grade = 'D' THEN
                    v_d := v_d + 1;
                ELSE
                    v_f := v_f + 1;
                END IF;
            END LOOP;

            DBMS_OUTPUT.PUT_LINE(RPAD(v_course_code, 8) || ' (' || v_course_name || ')' ||
                                 ' | Seats left: ' || reg_util_pkg.seats_left(v_course_id) ||
                                 ' | A:' || v_a || ' B:' || v_b || ' C:' || v_c ||
                                 ' D:' || v_d || ' F:' || v_f || ' Ungraded:' || v_ungraded);
        END LOOP;
        CLOSE c_courses;
    END course_report;

END report_pkg;
/

SELECT object_name, object_type, status
  FROM user_objects
 WHERE object_name = 'REPORT_PKG';

SELECT s.student_id,
       reg_util_pkg.student_name(s.student_id) AS full_name,
       report_pkg.tuition_for_student(s.student_id) AS tuition_rwf,
       reg_util_pkg.format_rwf(report_pkg.tuition_for_student(s.student_id)) AS tuition_formatted
  FROM students s
 WHERE s.student_id BETWEEN 1001 AND 1010
 ORDER BY s.student_id;

BEGIN
    report_pkg.student_transcript(1001);
    DBMS_OUTPUT.PUT_LINE('');
    report_pkg.course_report('Computer Science');
END;
/