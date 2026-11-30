-- =====================================================
-- AUCA | INSY 8311 | Assignment 6 - Phase 4
-- File: 05_report_pkg_audit.sql
-- Student: Umuhire Sangwa Thania | ID: 29314
-- Recreates original REPORT_PKG with audit_report added.
-- =====================================================



  CREATE OR REPLACE EDITIONABLE PACKAGE "LECTURER"."REPORT_PKG" AS

    FUNCTION tuition_for_student(
        p_student_id NUMBER
    ) RETURN NUMBER;

    FUNCTION tuition_for_credits(
        p_credits NUMBER
    ) RETURN NUMBER;

    PROCEDURE student_transcript(
        p_student_id IN NUMBER
    );

    PROCEDURE course_report(
        p_department IN VARCHAR2 DEFAULT NULL
    );

    PROCEDURE audit_report(
        p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)
    );

END report_pkg;
/

CREATE OR REPLACE EDITIONABLE PACKAGE BODY "LECTURER"."REPORT_PKG" AS

    -- =====================================================
    -- FUNCTION: tuition_for_credits
    -- Purpose: Calculate tuition using total credits.
    -- Parameters: Number of credits.
    -- Rule: R10.
    -- =====================================================

    FUNCTION tuition_for_credits(
        p_credits NUMBER
    ) RETURN NUMBER
    IS
    BEGIN
        RETURN NVL(p_credits, 0)
               * reg_constants_pkg.c_tuition_per_credit;
    END tuition_for_credits;


    -- =====================================================
    -- FUNCTION: tuition_for_student
    -- Purpose: Calculate tuition for active enrollments.
    -- Parameters: Student ID.
    -- Rule: R10.
    -- =====================================================

    FUNCTION tuition_for_student(
        p_student_id NUMBER
    ) RETURN NUMBER
    IS
        v_credits NUMBER;
    BEGIN

        SELECT NVL(SUM(c.credits), 0)
        INTO v_credits
        FROM enrollments e
        JOIN courses c
            ON e.course_id = c.course_id
        WHERE e.student_id = p_student_id
          AND e.status =
              reg_constants_pkg.c_enrollment_active;

        RETURN tuition_for_credits(v_credits);

    END tuition_for_student;


    -- =====================================================
    -- PROCEDURE: student_transcript
    -- Purpose: Display courses, grades, GPA and tuition.
    -- Parameters: Student ID
    -- Rules: R6, R10.
    -- =====================================================

    PROCEDURE student_transcript(
        p_student_id IN NUMBER
    )
    IS
        v_gpa NUMBER;
        v_total_credits NUMBER := 0;
        v_tuition NUMBER;

        CURSOR c_transcript IS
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
            ORDER BY c.course_code;

    BEGIN

        SELECT gpa
        INTO v_gpa
        FROM students
        WHERE student_id = p_student_id;

        DBMS_OUTPUT.PUT_LINE(
            '========== STUDENT TRANSCRIPT =========='
        );

        DBMS_OUTPUT.PUT_LINE(
            'Student ID: ' || p_student_id
        );

        DBMS_OUTPUT.PUT_LINE(
            'Student: ' ||
            reg_util_pkg.student_name(p_student_id)
        );

        DBMS_OUTPUT.PUT_LINE(
            '----------------------------------------'
        );

        FOR rec IN c_transcript LOOP

            DBMS_OUTPUT.PUT_LINE(
                rec.course_code || ' | ' ||
                rec.course_name || ' | Credits: ' ||
                rec.credits || ' | Score: ' ||
                NVL(TO_CHAR(rec.score), 'Not graded') ||
               ' | Grade: ' ||
NVL(reg_util_pkg.letter_grade(rec.score), '-')
            );

            IF rec.status =
               reg_constants_pkg.c_enrollment_active THEN

                v_total_credits :=
                    v_total_credits + NVL(rec.credits, 0);

            END IF;

        END LOOP;

        v_tuition := tuition_for_student(p_student_id);

        DBMS_OUTPUT.PUT_LINE(
            '----------------------------------------'
        );

        DBMS_OUTPUT.PUT_LINE('GPA: ' || v_gpa);

        DBMS_OUTPUT.PUT_LINE(
            'Total active credits: ' || v_total_credits
        );

        DBMS_OUTPUT.PUT_LINE(
            'Tuition: ' ||
            reg_util_pkg.format_rwf(v_tuition)
        );

    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            DBMS_OUTPUT.PUT_LINE('Student not found.');

    END student_transcript;


    -- =====================================================
    -- PROCEDURE: course_report
    -- Purpose: Display course seats and grade distribution.
    -- Parameters: Department name (optional).
    -- Rules: R3, R6.
    -- =====================================================

    PROCEDURE course_report(
        p_department IN VARCHAR2 DEFAULT NULL
    )
    IS

        -- Explicit outer cursor
        CURSOR c_courses IS
            SELECT course_id,
                   course_code,
                   course_name,
                   department
            FROM courses
            WHERE p_department IS NULL
               OR department = p_department
            ORDER BY course_code;

        v_course c_courses%ROWTYPE;

        -- Parameterized inner cursor
        CURSOR c_enrollments(p_course_id NUMBER) IS
            SELECT score
            FROM enrollments
            WHERE course_id = p_course_id;

        v_grade VARCHAR2(2);
        v_a NUMBER;
        v_b NUMBER;
        v_c NUMBER;
        v_d NUMBER;
        v_f NUMBER;
        v_ungraded NUMBER;

    BEGIN

        DBMS_OUTPUT.PUT_LINE(
            '========== COURSE REPORT =========='
        );

        DBMS_OUTPUT.PUT_LINE(
            'Department: ' ||
            NVL(p_department, 'All departments')
        );

        OPEN c_courses;

        LOOP

            FETCH c_courses INTO v_course;

            EXIT WHEN c_courses%NOTFOUND;

            -- Reset counters for each course
            v_a := 0;
            v_b := 0;
            v_c := 0;
            v_d := 0;
            v_f := 0;
            v_ungraded := 0;

            FOR rec IN c_enrollments(v_course.course_id)
            LOOP

                v_grade :=
                    reg_util_pkg.letter_grade(rec.score);

                CASE

                    WHEN v_grade = 'A' THEN
                        v_a := v_a + 1;

                    WHEN v_grade = 'B' THEN
                        v_b := v_b + 1;

                    WHEN v_grade = 'C' THEN
                        v_c := v_c + 1;

                    WHEN v_grade = 'D' THEN
                        v_d := v_d + 1;

                    WHEN v_grade = 'F' THEN
                        v_f := v_f + 1;

                    ELSE
                        v_ungraded := v_ungraded + 1;

                END CASE;

            END LOOP;

            DBMS_OUTPUT.PUT_LINE(
                '----------------------------------------'
            );

            DBMS_OUTPUT.PUT_LINE(
                v_course.course_code || ' - ' ||
                v_course.course_name
            );

            DBMS_OUTPUT.PUT_LINE(
                'Seats left: ' ||
                reg_util_pkg.seats_left(v_course.course_id)
            );

            DBMS_OUTPUT.PUT_LINE(
                'A: ' || v_a ||
                ' | B: ' || v_b ||
                ' | C: ' || v_c ||
                ' | D: ' || v_d ||
                ' | F: ' || v_f ||
                ' | Ungraded: ' || v_ungraded
            );

        END LOOP;

        CLOSE c_courses;

    END course_report;

    -- =====================================================
    -- PROCEDURE: audit_report
    -- Purpose: Show enrollment audit history since a date.
    -- Uses an explicit outer cursor and parameterized inner cursor.
    -- Rule: R7.
    -- =====================================================
    PROCEDURE audit_report(
        p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)
    ) IS
        CURSOR c_changed_enrollments IS
            SELECT DISTINCT a.enrollment_id,
                   NVL(s.first_name || ' ' || s.last_name,
                       'Student ' || a.student_id) AS student_name,
                   NVL(c.course_code, 'Course ' || a.course_id) AS course_code
            FROM enrollment_audit a
            LEFT JOIN students s ON s.student_id = a.student_id
            LEFT JOIN courses c ON c.course_id = a.course_id
            WHERE a.changed_at >= p_since
            ORDER BY a.enrollment_id;

        v_enrollment c_changed_enrollments%ROWTYPE;

        CURSOR c_history(p_enrollment_id NUMBER) IS
            SELECT action, old_status, new_status,
                   old_score, new_score, old_grade, new_grade,
                   changed_by, changed_at
            FROM enrollment_audit
            WHERE enrollment_id = p_enrollment_id
              AND changed_at >= p_since
            ORDER BY changed_at, audit_id;

        v_inserts NUMBER := 0;
        v_updates NUMBER := 0;
        v_deletes NUMBER := 0;
    BEGIN
        DBMS_OUTPUT.PUT_LINE('========== ENROLLMENT AUDIT REPORT ==========');
        DBMS_OUTPUT.PUT_LINE('Since: ' || TO_CHAR(p_since, 'YYYY-MM-DD HH24:MI:SS'));

        OPEN c_changed_enrollments;
        LOOP
            FETCH c_changed_enrollments INTO v_enrollment;
            EXIT WHEN c_changed_enrollments%NOTFOUND;

            DBMS_OUTPUT.PUT_LINE('Enrollment ' || v_enrollment.enrollment_id ||
                ' | ' || v_enrollment.student_name ||
                ' | ' || v_enrollment.course_code);

            FOR rec IN c_history(v_enrollment.enrollment_id) LOOP
                CASE rec.action
                    WHEN 'I' THEN v_inserts := v_inserts + 1;
                    WHEN 'U' THEN v_updates := v_updates + 1;
                    WHEN 'D' THEN v_deletes := v_deletes + 1;
                END CASE;

                DBMS_OUTPUT.PUT_LINE('  ' || rec.action ||
                    ' | status ' || NVL(rec.old_status, '-') || ' -> ' || NVL(rec.new_status, '-') ||
                    ' | score ' || NVL(TO_CHAR(rec.old_score), '-') || ' -> ' || NVL(TO_CHAR(rec.new_score), '-') ||
                    ' | grade ' || NVL(rec.old_grade, '-') || ' -> ' || NVL(rec.new_grade, '-') ||
                    ' | by ' || rec.changed_by ||
                    ' at ' || TO_CHAR(rec.changed_at, 'HH24:MI:SS'));
            END LOOP;
        END LOOP;
        CLOSE c_changed_enrollments;

        DBMS_OUTPUT.PUT_LINE('Totals: I=' || v_inserts ||
                             ' U=' || v_updates || ' D=' || v_deletes);
    END audit_report;

END report_pkg;
/

SET SERVEROUTPUT ON;

SELECT object_name, object_type, status FROM user_objects WHERE object_name = 'REPORT_PKG' ORDER BY object_type;
