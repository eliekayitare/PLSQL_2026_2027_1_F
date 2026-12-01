
SET SERVEROUTPUT ON;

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

    -- Assignment 6 Phase 4: Audit report
    PROCEDURE audit_report(
        p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)
    );

END report_pkg;
/

CREATE OR REPLACE PACKAGE BODY report_pkg AS

    ----------------------------------------------------------------
    -- Tuition for a given number of credits
    ----------------------------------------------------------------
    FUNCTION tuition_for_credits(
        p_credits IN NUMBER
    ) RETURN NUMBER
    IS
    BEGIN
        RETURN NVL(p_credits, 0)
               * reg_constants_pkg.c_tuition_per_credit;
    END tuition_for_credits;


    ----------------------------------------------------------------
    -- Tuition based on a student's Active enrollments
    ----------------------------------------------------------------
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
          ON c.course_id = e.course_id
        WHERE e.student_id = p_student_id
          AND UPPER(e.status) = 'ACTIVE';

        RETURN tuition_for_credits(v_total_credits);
    END tuition_for_student;


    ----------------------------------------------------------------
    -- Print an individual student's transcript
    ----------------------------------------------------------------
    PROCEDURE student_transcript(
        p_student_id IN NUMBER
    )
    IS
        v_first_name    students.first_name%TYPE;
        v_last_name     students.last_name%TYPE;
        v_gpa           students.gpa%TYPE;
        v_total_credits NUMBER := 0;
        v_tuition       NUMBER := 0;

        CURSOR c_transcript IS
            SELECT c.course_code,
                   c.course_name,
                   c.credits,
                   e.score,
                   e.grade,
                   e.status
            FROM enrollments e
            JOIN courses c
              ON c.course_id = e.course_id
            WHERE e.student_id = p_student_id
            ORDER BY c.course_code;

    BEGIN
        SELECT first_name, last_name, gpa
        INTO v_first_name, v_last_name, v_gpa
        FROM students
        WHERE student_id = p_student_id;

        DBMS_OUTPUT.PUT_LINE('======================================');
        DBMS_OUTPUT.PUT_LINE('STUDENT TRANSCRIPT');
        DBMS_OUTPUT.PUT_LINE('Student: ' ||
                             v_first_name || ' ' || v_last_name);
        DBMS_OUTPUT.PUT_LINE('Student ID: ' || p_student_id);
        DBMS_OUTPUT.PUT_LINE('GPA: ' || NVL(TO_CHAR(v_gpa), 'N/A'));
        DBMS_OUTPUT.PUT_LINE('--------------------------------------');

        FOR r IN c_transcript LOOP
            DBMS_OUTPUT.PUT_LINE(
                r.course_code || ' - ' || r.course_name ||
                ' | Credits: ' || r.credits ||
                ' | Score: ' || NVL(TO_CHAR(r.score), 'Not graded') ||
                ' | Grade: ' || NVL(r.grade, 'Not graded') ||
                ' | Status: ' || r.status
            );
        END LOOP;

        SELECT NVL(SUM(c.credits), 0)
        INTO v_total_credits
        FROM enrollments e
        JOIN courses c
          ON c.course_id = e.course_id
        WHERE e.student_id = p_student_id
          AND UPPER(e.status) = 'ACTIVE';

        v_tuition := tuition_for_student(p_student_id);

        DBMS_OUTPUT.PUT_LINE('--------------------------------------');
        DBMS_OUTPUT.PUT_LINE(
            'Active credits: ' || v_total_credits
        );
        DBMS_OUTPUT.PUT_LINE(
            'Tuition: ' || reg_util_pkg.format_rwf(v_tuition)
        );
        DBMS_OUTPUT.PUT_LINE('======================================');

    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            DBMS_OUTPUT.PUT_LINE(
                'Student not found: ' || p_student_id
            );
    END student_transcript;


    ----------------------------------------------------------------
    -- Course report
    -- Explicit OPEN / FETCH / CLOSE for the outer course cursor.
    -- Parameterized inner cursor retrieves course enrollments.
    ----------------------------------------------------------------
    PROCEDURE course_report(
        p_department IN VARCHAR2 DEFAULT NULL
    )
    IS
        CURSOR c_courses IS
            SELECT course_id,
                   course_code,
                   course_name,
                   department,
                   credits,
                   max_students
            FROM courses
            WHERE p_department IS NULL
               OR UPPER(department) = UPPER(p_department)
            ORDER BY course_code;

        CURSOR c_enrollments(p_course_id NUMBER) IS
            SELECT e.student_id,
                   s.first_name,
                   s.last_name,
                   e.score,
                   e.grade,
                   e.status
            FROM enrollments e
            JOIN students s
              ON s.student_id = e.student_id
            WHERE e.course_id = p_course_id
            ORDER BY e.student_id;

        v_course_id     courses.course_id%TYPE;
        v_course_code   courses.course_code%TYPE;
        v_course_name   courses.course_name%TYPE;
        v_department    courses.department%TYPE;
        v_credits       courses.credits%TYPE;
        v_max_students  courses.max_students%TYPE;

        v_student_id    students.student_id%TYPE;
        v_first_name    students.first_name%TYPE;
        v_last_name     students.last_name%TYPE;
        v_score         enrollments.score%TYPE;
        v_grade         enrollments.grade%TYPE;
        v_status        enrollments.status%TYPE;

        v_a_count       NUMBER;
        v_b_count       NUMBER;
        v_c_count       NUMBER;
        v_d_count       NUMBER;
        v_f_count       NUMBER;
        v_u_count       NUMBER;
        v_total         NUMBER;

    BEGIN
        DBMS_OUTPUT.PUT_LINE('======================================');
        DBMS_OUTPUT.PUT_LINE('COURSE REPORT');
        DBMS_OUTPUT.PUT_LINE(
            'Department: ' || NVL(p_department, 'All Departments')
        );
        DBMS_OUTPUT.PUT_LINE('======================================');

        OPEN c_courses;

        LOOP
            FETCH c_courses
            INTO v_course_id,
                 v_course_code,
                 v_course_name,
                 v_department,
                 v_credits,
                 v_max_students;

            EXIT WHEN c_courses%NOTFOUND;

            v_a_count := 0;
            v_b_count := 0;
            v_c_count := 0;
            v_d_count := 0;
            v_f_count := 0;
            v_u_count := 0;
            v_total   := 0;

            DBMS_OUTPUT.PUT_LINE(CHR(10) || '--------------------------------------');
            DBMS_OUTPUT.PUT_LINE(
                v_course_code || ' - ' || v_course_name
            );
            DBMS_OUTPUT.PUT_LINE(
                'Department: ' || v_department ||
                ' | Credits: ' || v_credits ||
                ' | Maximum students: ' || v_max_students
            );

            OPEN c_enrollments(v_course_id);

            LOOP
                FETCH c_enrollments
                INTO v_student_id,
                     v_first_name,
                     v_last_name,
                     v_score,
                     v_grade,
                     v_status;

                EXIT WHEN c_enrollments%NOTFOUND;

                v_total := v_total + 1;

                IF v_score IS NULL THEN
                    v_u_count := v_u_count + 1;
                ELSE
                    CASE reg_util_pkg.letter_grade(v_score)
                        WHEN 'A' THEN v_a_count := v_a_count + 1;
                        WHEN 'B' THEN v_b_count := v_b_count + 1;
                        WHEN 'C' THEN v_c_count := v_c_count + 1;
                        WHEN 'D' THEN v_d_count := v_d_count + 1;
                        ELSE v_f_count := v_f_count + 1;
                    END CASE;
                END IF;

                DBMS_OUTPUT.PUT_LINE(
                    'Student ' || v_student_id || ': ' ||
                    v_first_name || ' ' || v_last_name ||
                    ' | Score: ' || NVL(TO_CHAR(v_score), 'Not graded') ||
                    ' | Grade: ' || NVL(v_grade, 'Not graded') ||
                    ' | Status: ' || v_status
                );
            END LOOP;

            CLOSE c_enrollments;

            DBMS_OUTPUT.PUT_LINE('Grade distribution:');
            DBMS_OUTPUT.PUT_LINE(
                'A: ' || v_a_count ||
                ' | B: ' || v_b_count ||
                ' | C: ' || v_c_count ||
                ' | D: ' || v_d_count ||
                ' | F: ' || v_f_count ||
                ' | U: ' || v_u_count
            );
            DBMS_OUTPUT.PUT_LINE('Total enrollments: ' || v_total);

        END LOOP;

        CLOSE c_courses;

        DBMS_OUTPUT.PUT_LINE(CHR(10) || 'END OF COURSE REPORT');

    EXCEPTION
        WHEN OTHERS THEN
            IF c_enrollments%ISOPEN THEN
                CLOSE c_enrollments;
            END IF;

            IF c_courses%ISOPEN THEN
                CLOSE c_courses;
            END IF;

            RAISE;
    END course_report;


    ----------------------------------------------------------------
    -- Assignment 6 Phase 4: Audit report
    -- Explicit outer cursor and parameterized inner cursor.
    ----------------------------------------------------------------
    PROCEDURE audit_report(
        p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)
    )
    IS
        -- Outer cursor: distinct enrollments with audit records
        -- from the requested timestamp.
        CURSOR c_enrollments IS
            SELECT DISTINCT
                   a.enrollment_id,
                   s.first_name,
                   s.last_name,
                   c.course_code
            FROM enrollment_audit a
            JOIN students s
              ON s.student_id = a.student_id
            JOIN courses c
              ON c.course_id = a.course_id
            WHERE a.changed_at >= p_since
            ORDER BY a.enrollment_id;

        -- Inner cursor: audit history for one enrollment.
        CURSOR c_audit_rows(
            p_enrollment_id IN NUMBER
        ) IS
            SELECT action,
                   old_score,
                   new_score,
                   old_grade,
                   new_grade,
                   changed_by,
                   changed_at
            FROM enrollment_audit
            WHERE enrollment_id = p_enrollment_id
              AND changed_at >= p_since
            ORDER BY changed_at, audit_id;

        v_enrollment_id NUMBER;
        v_first_name    students.first_name%TYPE;
        v_last_name     students.last_name%TYPE;
        v_course_code   courses.course_code%TYPE;

        v_insert_count  NUMBER := 0;
        v_update_count  NUMBER := 0;
        v_delete_count  NUMBER := 0;

    BEGIN
        DBMS_OUTPUT.PUT_LINE('======================================');
        DBMS_OUTPUT.PUT_LINE('ENROLLMENT AUDIT REPORT');
        DBMS_OUTPUT.PUT_LINE(
            'Since: ' || TO_CHAR(p_since, 'YYYY-MM-DD HH24:MI:SS')
        );
        DBMS_OUTPUT.PUT_LINE('======================================');

        -- Explicitly open the outer cursor.
        OPEN c_enrollments;

        LOOP
            FETCH c_enrollments
            INTO v_enrollment_id,
                 v_first_name,
                 v_last_name,
                 v_course_code;

            EXIT WHEN c_enrollments%NOTFOUND;

            DBMS_OUTPUT.PUT_LINE(CHR(10) || 'Enrollment ' ||
                v_enrollment_id || ' | ' ||
                v_first_name || ' ' || v_last_name || ' | ' ||
                v_course_code);

            -- Parameterized inner cursor processed with a cursor FOR loop.
            FOR r IN c_audit_rows(v_enrollment_id) LOOP

                DBMS_OUTPUT.PUT_LINE(
                    r.action ||
                    ' | score ' ||
                    NVL(TO_CHAR(r.old_score), 'NULL') ||
                    ' -> ' ||
                    NVL(TO_CHAR(r.new_score), 'NULL') ||
                    ' | grade ' ||
                    NVL(r.old_grade, 'NULL') ||
                    ' -> ' ||
                    NVL(r.new_grade, 'NULL') ||
                    ' | by ' || r.changed_by ||
                    ' at ' ||
                    TO_CHAR(r.changed_at, 'HH24:MI:SS')
                );

                -- Count audit actions using CASE inside the loop.
                CASE r.action
                    WHEN 'I' THEN
                        v_insert_count := v_insert_count + 1;
                    WHEN 'U' THEN
                        v_update_count := v_update_count + 1;
                    WHEN 'D' THEN
                        v_delete_count := v_delete_count + 1;
                END CASE;

            END LOOP;

        END LOOP;

        -- Explicitly close the outer cursor.
        CLOSE c_enrollments;

        DBMS_OUTPUT.PUT_LINE(CHR(10) || '--------------------------------------');
        DBMS_OUTPUT.PUT_LINE('AUDIT TOTALS');
        DBMS_OUTPUT.PUT_LINE('Inserts: ' || v_insert_count);
        DBMS_OUTPUT.PUT_LINE('Updates: ' || v_update_count);
        DBMS_OUTPUT.PUT_LINE('Deletes: ' || v_delete_count);
        DBMS_OUTPUT.PUT_LINE('======================================');

    EXCEPTION
        WHEN OTHERS THEN
            IF c_enrollments%ISOPEN THEN
                CLOSE c_enrollments;
            END IF;

            RAISE;
    END audit_report;

END report_pkg;
/

SHOW ERRORS PACKAGE report_pkg;
SHOW ERRORS PACKAGE BODY report_pkg;

-- Confirm that the package and package body compiled successfully.
SELECT object_name,
       object_type,
       status
FROM user_objects
WHERE object_name = 'REPORT_PKG'
  AND object_type IN ('PACKAGE', 'PACKAGE BODY')
ORDER BY object_type;

-- Check for compilation errors.
SELECT line,
       position,
       text
FROM user_errors
WHERE name = 'REPORT_PKG'
ORDER BY sequence;
