/*
PACKAGE: report_pkg
Purpose: Tuition calculation functions and student/course reports using
         cursors, loops, centralized constants, and reg_util_pkg (R6, R10).
Public : tuition_for_credits, tuition_for_student, student_transcript,
         course_report
Author : Umwali Karima Belyse  ID: 28963
*/
CREATE OR REPLACE PACKAGE report_pkg AS
    FUNCTION tuition_for_credits(p_credits IN NUMBER) RETURN NUMBER;

    FUNCTION tuition_for_student(p_student_id IN NUMBER) RETURN NUMBER;

    PROCEDURE student_transcript(p_student_id IN NUMBER);

    PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL);
END report_pkg;
/

CREATE OR REPLACE PACKAGE BODY report_pkg AS
    -- Purpose: Compute tuition from credit count using R10 constant.
    -- Params : p_credits (IN NUMBER)
    -- Rules  : R10
    FUNCTION tuition_for_credits(p_credits IN NUMBER) RETURN NUMBER IS
    BEGIN
        RETURN NVL(p_credits, 0) * reg_constants_pkg.c_tuition_per_cr;
    END tuition_for_credits;

    -- Purpose: Compute tuition for a student's Active enrollments.
    -- Params : p_student_id (IN NUMBER)
    -- Rules  : R10 (delegates to tuition_for_credits)
    FUNCTION tuition_for_student(p_student_id IN NUMBER) RETURN NUMBER IS
        v_total_credits NUMBER := 0;
    BEGIN
        SELECT NVL(SUM(c.credits), 0)
        INTO v_total_credits
        FROM enrollments e
        JOIN courses c
          ON c.course_id = e.course_id
        WHERE e.student_id = p_student_id
          AND e.status = reg_constants_pkg.c_status_active;

        RETURN tuition_for_credits(v_total_credits);
    END tuition_for_student;

    -- Purpose: Print a student's enrollments, GPA, total credits, and tuition.
    -- Params : p_student_id (IN NUMBER)
    -- Rules  : R6, R10
    PROCEDURE student_transcript(p_student_id IN NUMBER) IS
        v_gpa           students.gpa%TYPE;
        v_total_credits NUMBER := 0;
        v_grade_disp    VARCHAR2(10);
        v_score_disp    VARCHAR2(20);
        v_has_rows      BOOLEAN := FALSE;

        CURSOR c_enrollments IS
            SELECT
                c.course_code,
                c.course_name,
                c.credits,
                e.score,
                e.status
            FROM enrollments e
            JOIN courses c
              ON c.course_id = e.course_id
            WHERE e.student_id = p_student_id
            ORDER BY c.course_code;
    BEGIN
        BEGIN
            SELECT NVL(gpa, 0)
            INTO v_gpa
            FROM students
            WHERE student_id = p_student_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                DBMS_OUTPUT.PUT_LINE('Student ' || p_student_id || ' not found.');
                RETURN;
        END;

        DBMS_OUTPUT.PUT_LINE('=== Transcript: ' || reg_util_pkg.student_name(p_student_id)
                             || ' (ID ' || p_student_id || ') ===');

        FOR r_enr IN c_enrollments LOOP
            v_has_rows := TRUE;

            IF r_enr.score IS NULL THEN
                v_score_disp := 'Not graded';
                v_grade_disp := '-';
            ELSE
                v_score_disp := TO_CHAR(r_enr.score, 'FM990.0');
                v_grade_disp := reg_util_pkg.letter_grade(r_enr.score);
            END IF;

            IF r_enr.status = reg_constants_pkg.c_status_active THEN
                v_total_credits := v_total_credits + NVL(r_enr.credits, 0);
            END IF;

            DBMS_OUTPUT.PUT_LINE(
                r_enr.course_code || ' | ' ||
                r_enr.course_name || ' | Credits: ' || r_enr.credits || ' | ' ||
                v_score_disp || ' | Grade: ' || v_grade_disp
            );
        END LOOP;

        IF NOT v_has_rows THEN
            DBMS_OUTPUT.PUT_LINE('No enrollments found.');
        END IF;

        DBMS_OUTPUT.PUT_LINE('GPA           : ' || TO_CHAR(v_gpa, 'FM990.00'));
        DBMS_OUTPUT.PUT_LINE('Active Credits: ' || v_total_credits);
        DBMS_OUTPUT.PUT_LINE('Tuition       : ' || reg_util_pkg.format_rwf(tuition_for_student(p_student_id)));
    END student_transcript;

    -- Purpose: Print course seat availability and derived grade distribution.
    -- Params : p_department (IN VARCHAR2 DEFAULT NULL)
    -- Rules  : R3, R6
    PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL) IS
        CURSOR c_courses (p_dept VARCHAR2) IS
            SELECT
                c.course_id,
                c.course_code,
                c.course_name,
                c.department
            FROM courses c
            WHERE p_dept IS NULL
               OR UPPER(TRIM(c.department)) = UPPER(TRIM(p_dept))
            ORDER BY c.course_code;

        CURSOR c_course_scores (p_cid NUMBER) IS
            SELECT score
            FROM enrollments
            WHERE course_id = p_cid;

        v_course c_courses%ROWTYPE;
        v_score  enrollments.score%TYPE;
        v_grade  VARCHAR2(10);
        v_a      NUMBER;
        v_b      NUMBER;
        v_c      NUMBER;
        v_d      NUMBER;
        v_f      NUMBER;
        v_ungrad NUMBER;
        v_seats  NUMBER;
    BEGIN
        OPEN c_courses(p_department);
        LOOP
            FETCH c_courses INTO v_course;
            EXIT WHEN c_courses%NOTFOUND;

            v_a := 0;
            v_b := 0;
            v_c := 0;
            v_d := 0;
            v_f := 0;
            v_ungrad := 0;

            OPEN c_course_scores(v_course.course_id);
            LOOP
                FETCH c_course_scores INTO v_score;
                EXIT WHEN c_course_scores%NOTFOUND;

                IF v_score IS NULL THEN
                    v_ungrad := v_ungrad + 1;
                ELSE
                    v_grade := reg_util_pkg.letter_grade(v_score);
                    CASE v_grade
                        WHEN 'A' THEN v_a := v_a + 1;
                        WHEN 'B' THEN v_b := v_b + 1;
                        WHEN 'C' THEN v_c := v_c + 1;
                        WHEN 'D' THEN v_d := v_d + 1;
                        ELSE v_f := v_f + 1;
                    END CASE;
                END IF;
            END LOOP;
            CLOSE c_course_scores;

            v_seats := reg_util_pkg.seats_left(v_course.course_id);

            DBMS_OUTPUT.PUT_LINE(
                v_course.course_code || ' (' || v_course.course_name || ') | Seats left: ' || NVL(TO_CHAR(v_seats), 'N/A')
                || ' | A:' || v_a || ' B:' || v_b || ' C:' || v_c
                || ' D:' || v_d || ' F:' || v_f || ' Ungraded:' || v_ungrad
            );
        END LOOP;
        CLOSE c_courses;
    END course_report;
END report_pkg;
/


-- Compare tuition_for_student(1001..1010) against Phase 0 tuition baseline
SELECT
    s.student_id,
    reg_util_pkg.student_name(s.student_id) AS full_name,
    report_pkg.tuition_for_student(s.student_id) AS pkg_tuition_rwf,
    reg_util_pkg.format_rwf(report_pkg.tuition_for_student(s.student_id)) AS pkg_tuition_fmt
FROM students s
WHERE s.student_id BETWEEN 1001 AND 1010
ORDER BY s.student_id;