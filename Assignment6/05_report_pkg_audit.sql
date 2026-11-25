
-- =====================================================
-- Package Body: REPORT_PKG
-- Purpose: Provides tuition, student, course and
--          enrollment audit reports.
-- Public routines:
--   tuition_for_credits
--   tuition_for_student
--   student_transcript
--   course_report
--   audit_report
-- =====================================================

CREATE OR REPLACE PACKAGE BODY report_pkg AS

    -- =================================================
    -- Routine: tuition_for_credits
    -- Purpose: Calculates tuition using the rate per credit.
    -- Parameter: p_credits IN NUMBER
    -- Rule: R10
    -- =================================================
    FUNCTION tuition_for_credits(
        p_credits IN NUMBER
    ) RETURN NUMBER
    IS
    BEGIN
        RETURN NVL(p_credits, 0) *
               reg_constants_pkg.c_tuition_per_credit;
    END tuition_for_credits;


    -- =================================================
    -- Routine: tuition_for_student
    -- Purpose: Calculates tuition from a student's
    --          Active enrollments.
    -- Parameter: p_student_id IN NUMBER
    -- Rule: R10
    -- =================================================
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


    -- =================================================
    -- Routine: student_transcript
    -- Purpose: Displays a student's academic record.
    -- Parameter: p_student_id IN NUMBER
    -- Rule: R10
    -- =================================================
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


    -- =================================================
    -- Routine: course_report
    -- Purpose: Displays course enrollment and
    --          grade distribution information.
    -- Parameter: p_department IN VARCHAR2
    -- Rule: R6
    -- =================================================
    PROCEDURE course_report(
        p_department IN VARCHAR2
    )
    IS
        -- Explicit outer cursor
        CURSOR c_courses IS
            SELECT *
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


    -- =================================================
    -- Routine: audit_report
    -- Purpose: Displays enrollment audit history.
    -- Parameter: p_since IN TIMESTAMP
    -- Rule: R7
    -- =================================================
    PROCEDURE audit_report(
        p_since IN TIMESTAMP
    )
    IS
        -- Explicit outer cursor:
        -- Retrieves distinct enrollment IDs.
        CURSOR c_enrollments IS
            SELECT DISTINCT enrollment_id
            FROM enrollment_audit
            WHERE changed_at >= p_since
            ORDER BY enrollment_id;

        -- Parameterized inner cursor:
        -- Retrieves audit records for one enrollment.
        CURSOR c_audit(p_enrollment_id NUMBER) IS
            SELECT
                a.*,
                s.first_name,
                s.last_name,
                c.course_code
            FROM enrollment_audit a
            LEFT JOIN students s
                ON a.student_id = s.student_id
            LEFT JOIN courses c
                ON a.course_id = c.course_id
            WHERE a.enrollment_id = p_enrollment_id
              AND a.changed_at >= p_since
            ORDER BY a.changed_at;

        v_enrollment_id NUMBER;
        v_inserts NUMBER := 0;
        v_updates NUMBER := 0;
        v_deletes NUMBER := 0;

    BEGIN
        DBMS_OUTPUT.PUT_LINE('ENROLLMENT AUDIT REPORT');
        DBMS_OUTPUT.PUT_LINE('================================');

        OPEN c_enrollments;

        LOOP
            FETCH c_enrollments INTO v_enrollment_id;
            EXIT WHEN c_enrollments%NOTFOUND;

            FOR rec IN c_audit(v_enrollment_id)
            LOOP
                DBMS_OUTPUT.PUT_LINE(
                    'Student: ' ||
                    NVL(rec.first_name, 'Unknown') || ' ' ||
                    NVL(rec.last_name, '')
                );

                DBMS_OUTPUT.PUT_LINE(
                    'Course: ' || NVL(rec.course_code, 'Unknown')
                );

                DBMS_OUTPUT.PUT_LINE(
                    'Action: ' || rec.action ||
                    ' | Old status: ' ||
                    NVL(rec.old_status, 'NULL') ||
                    ' | New status: ' ||
                    NVL(rec.new_status, 'NULL')
                );

                DBMS_OUTPUT.PUT_LINE(
                    'Old score: ' ||
                    NVL(TO_CHAR(rec.old_score), 'NULL') ||
                    ' | New score: ' ||
                    NVL(TO_CHAR(rec.new_score), 'NULL')
                );

                DBMS_OUTPUT.PUT_LINE(
                    'Old grade: ' ||
                    NVL(rec.old_grade, 'NULL') ||
                    ' | New grade: ' ||
                    NVL(rec.new_grade, 'NULL')
                );

                DBMS_OUTPUT.PUT_LINE(
                    'Changed by: ' || rec.changed_by ||
                    ' | Changed at: ' ||
                    TO_CHAR(
                        rec.changed_at,
                        'DD-MON-YYYY HH24:MI:SS'
                    )
                );

                DBMS_OUTPUT.PUT_LINE('--------------------------------');

                CASE rec.action
                    WHEN 'I' THEN
                        v_inserts := v_inserts + 1;
                    WHEN 'U' THEN
                        v_updates := v_updates + 1;
                    WHEN 'D' THEN
                        v_deletes := v_deletes + 1;
                END CASE;

            END LOOP;
        END LOOP;

        CLOSE c_enrollments;

        DBMS_OUTPUT.PUT_LINE('AUDIT TOTALS');
        DBMS_OUTPUT.PUT_LINE('Inserts: ' || v_inserts);
        DBMS_OUTPUT.PUT_LINE('Updates: ' || v_updates);
        DBMS_OUTPUT.PUT_LINE('Deletes: ' || v_deletes);

    END audit_report;

END report_pkg;
/
SELECT object_name, object_type, status
FROM user_objects
WHERE object_name = 'REPORT_PKG'
ORDER BY object_type;
