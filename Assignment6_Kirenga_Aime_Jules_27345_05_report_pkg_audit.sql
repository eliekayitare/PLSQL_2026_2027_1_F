SET LONG 100000
SET LONGCHUNKSIZE 100000
SET PAGESIZE 0
SET LINESIZE 250

SELECT DBMS_METADATA.GET_DDL(
    'PACKAGE_BODY',
    'REPORT_PKG',
    USER
)
FROM DUAL;

DESC enrollment_audit;


-- ============================================================
-- ASSIGNMENT 6: GUARDING THE REGISTRAR DATA - TRIGGERS
-- FILE: 05_report_pkg_audit.sql
-- PHASE 4: REPORT PACKAGE AUDIT
-- AUTHOR: Kirenga Aime Jules | ID: 27345
-- PURPOSE: Extend REPORT_PKG with enrollment audit reporting.
-- ============================================================


-- ============================================================
-- PACKAGE SPECIFICATION
-- ============================================================

CREATE OR REPLACE PACKAGE report_pkg AS

    -- Tuition functions
    FUNCTION tuition_for_student(
        p_student_id NUMBER
    ) RETURN NUMBER;

    FUNCTION tuition_for_credits(
        p_credits NUMBER
    ) RETURN NUMBER;

    -- Student transcript
    PROCEDURE student_transcript(
        p_student_id IN NUMBER
    );

    -- Course report
    PROCEDURE course_report(
        p_department IN VARCHAR2 DEFAULT NULL
    );

    -- Enrollment audit report
    PROCEDURE audit_report(
        p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)
    );

END report_pkg;
/

-- ============================================================
-- PACKAGE BODY
-- ============================================================

CREATE OR REPLACE PACKAGE BODY report_pkg AS

    -- =================================================
    -- FUNCTION: tuition_for_credits
    -- PURPOSE: Calculates tuition using total credits.
    -- PARAMETER: p_credits - number of credits.
    -- RULE: R10 - RWF 150,000 per credit.
    -- AUTHOR: Kirenga Aime Jules | ID: 27345
    -- =================================================
    FUNCTION tuition_for_credits(
        p_credits NUMBER
    ) RETURN NUMBER
    IS
    BEGIN
        IF p_credits IS NULL THEN
            RETURN 0;
        END IF;

        RETURN p_credits * reg_constants_pkg.c_tuition_per_credit;
    END tuition_for_credits;


    -- =================================================
    -- FUNCTION: tuition_for_student
    -- PURPOSE: Calculates tuition for one student.
    -- PARAMETER: p_student_id - student's ID.
    -- RULE: Counts only Active enrollments.
    -- AUTHOR: Kirenga Aime Jules | ID: 27345
    -- =================================================
    FUNCTION tuition_for_student(
        p_student_id NUMBER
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


    -- =================================================
    -- PROCEDURE: student_transcript
    -- PURPOSE: Displays a student's academic transcript.
    -- PARAMETER: p_student_id - student's ID.
    -- RULE: Shows courses, scores, grades, GPA and tuition.
    -- AUTHOR: Kirenga Aime Jules | ID: 27345
    -- =================================================
    PROCEDURE student_transcript(
        p_student_id IN NUMBER
    )
    IS
        v_student_name  VARCHAR2(200);
        v_gpa           NUMBER;
        v_total_credits NUMBER := 0;
        v_tuition       NUMBER;
    BEGIN
        SELECT INITCAP(TRIM(first_name)) || ' ' ||
               INITCAP(TRIM(last_name)),
               gpa
        INTO v_student_name, v_gpa
        FROM students
        WHERE student_id = p_student_id;

        DBMS_OUTPUT.PUT_LINE('================================');
        DBMS_OUTPUT.PUT_LINE('STUDENT TRANSCRIPT');
        DBMS_OUTPUT.PUT_LINE('================================');
        DBMS_OUTPUT.PUT_LINE('Student: ' || v_student_name);
        DBMS_OUTPUT.PUT_LINE('Student ID: ' || p_student_id);
        DBMS_OUTPUT.PUT_LINE('--------------------------------');

        FOR r IN (
            SELECT c.course_code,
                   c.course_name,
                   c.credits,
                   e.score
            FROM enrollments e
            JOIN courses c
                ON e.course_id = c.course_id
            WHERE e.student_id = p_student_id
              AND e.status = reg_constants_pkg.c_enrollment_active
            ORDER BY c.course_code
        )
        LOOP
            v_total_credits := v_total_credits + r.credits;

            DBMS_OUTPUT.PUT_LINE(
                r.course_code || ' - ' ||
                r.course_name || ' | Credits: ' ||
                r.credits || ' | Score: ' ||
                CASE
                    WHEN r.score IS NULL THEN 'Not graded'
                    ELSE TO_CHAR(r.score)
                END || ' | Grade: ' ||
                CASE
                    WHEN r.score IS NULL THEN 'Not graded'
                    ELSE reg_util_pkg.letter_grade(r.score)
                END
            );
        END LOOP;

        v_tuition := tuition_for_student(p_student_id);

        DBMS_OUTPUT.PUT_LINE('--------------------------------');
        DBMS_OUTPUT.PUT_LINE('Total Credits: ' || v_total_credits);
        DBMS_OUTPUT.PUT_LINE('GPA: ' || NVL(TO_CHAR(v_gpa), 'N/A'));
        DBMS_OUTPUT.PUT_LINE(
            'Tuition: ' || reg_util_pkg.format_rwf(v_tuition)
        );
        DBMS_OUTPUT.PUT_LINE('================================');

    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            DBMS_OUTPUT.PUT_LINE(
                'Student not found: ' || p_student_id
            );
    END student_transcript;


    -- =================================================
    -- PROCEDURE: course_report
    -- PURPOSE: Displays course seats and grade distribution.
    -- PARAMETER: p_department - department or NULL for all.
    -- RULE: Uses letter_grade and seats_left utilities.
    -- AUTHOR: Kirenga Aime Jules | ID: 27345
    -- =================================================
    PROCEDURE course_report(
        p_department IN VARCHAR2 DEFAULT NULL
    )
    IS
        CURSOR c_courses(
            p_department IN VARCHAR2
        ) IS
            SELECT course_id,
                   course_code,
                   course_name,
                   department
            FROM courses
            WHERE p_department IS NULL
               OR UPPER(department) = UPPER(p_department)
            ORDER BY course_code;

        CURSOR c_enrollments(
            p_course_id IN NUMBER
        ) IS
            SELECT score
            FROM enrollments
            WHERE course_id = p_course_id
              AND status = reg_constants_pkg.c_enrollment_active;

        r_course       c_courses%ROWTYPE;
        v_score        NUMBER;
        v_grade        VARCHAR2(2);

        v_a            NUMBER;
        v_b            NUMBER;
        v_c            NUMBER;
        v_d            NUMBER;
        v_f            NUMBER;
        v_ungraded     NUMBER;

        v_seats        NUMBER;
        v_course_count NUMBER := 0;
    BEGIN
        DBMS_OUTPUT.PUT_LINE('================================');
        DBMS_OUTPUT.PUT_LINE('COURSE REPORT');
        DBMS_OUTPUT.PUT_LINE(
            'Department: ' || NVL(p_department, 'All Departments')
        );
        DBMS_OUTPUT.PUT_LINE('================================');

        OPEN c_courses(p_department);

        LOOP
            FETCH c_courses INTO r_course;
            EXIT WHEN c_courses%NOTFOUND;

            v_course_count := v_course_count + 1;

            v_a := 0;
            v_b := 0;
            v_c := 0;
            v_d := 0;
            v_f := 0;
            v_ungraded := 0;

            v_seats := reg_util_pkg.seats_left(r_course.course_id);

            DBMS_OUTPUT.PUT_LINE('--------------------------------');
            DBMS_OUTPUT.PUT_LINE(
                'Course: ' || r_course.course_code ||
                ' - ' || r_course.course_name
            );
            DBMS_OUTPUT.PUT_LINE(
                'Department: ' || r_course.department
            );
            DBMS_OUTPUT.PUT_LINE(
                'Seats Left: ' || NVL(TO_CHAR(v_seats), 'N/A')
            );

            OPEN c_enrollments(r_course.course_id);

            LOOP
                FETCH c_enrollments INTO v_score;
                EXIT WHEN c_enrollments%NOTFOUND;

                IF v_score IS NULL THEN
                    v_ungraded := v_ungraded + 1;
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

            CLOSE c_enrollments;

            DBMS_OUTPUT.PUT_LINE('Grade Distribution:');
            DBMS_OUTPUT.PUT_LINE('A: ' || v_a);
            DBMS_OUTPUT.PUT_LINE('B: ' || v_b);
            DBMS_OUTPUT.PUT_LINE('C: ' || v_c);
            DBMS_OUTPUT.PUT_LINE('D: ' || v_d);
            DBMS_OUTPUT.PUT_LINE('F: ' || v_f);
            DBMS_OUTPUT.PUT_LINE('Not Graded: ' || v_ungraded);

        END LOOP;

        CLOSE c_courses;

        IF v_course_count = 0 THEN
            DBMS_OUTPUT.PUT_LINE('No courses found.');
        END IF;

        DBMS_OUTPUT.PUT_LINE('================================');
    END course_report;


    -- =================================================
    -- PROCEDURE: audit_report
    -- PURPOSE: Displays enrollment audit history.
    -- PARAMETER: p_since - starting timestamp for audit records.
    -- RULE: Reports INSERT, UPDATE and DELETE audit actions.
    -- AUTHOR: Kirenga Aime Jules | ID: 27345
    -- =================================================
    PROCEDURE audit_report(
        p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)
    )
    IS
        -- Outer cursor: finds enrollments with audit records
        CURSOR c_enrollments IS
            SELECT DISTINCT
                   a.enrollment_id,
                   a.student_id,
                   a.course_id,
                   INITCAP(TRIM(s.first_name)) || ' ' ||
                   INITCAP(TRIM(s.last_name)) AS student_name,
                   c.course_code
            FROM enrollment_audit a
            JOIN students s
                ON a.student_id = s.student_id
            JOIN courses c
                ON a.course_id = c.course_id
            WHERE a.changed_at >= p_since
            ORDER BY a.enrollment_id;

        -- Inner parameterized cursor: retrieves audit history
        CURSOR c_audit(
            p_enrollment_id IN NUMBER
        ) IS
            SELECT action,
                   old_status,
                   new_status,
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

        r_enrollment c_enrollments%ROWTYPE;

        v_inserts NUMBER := 0;
        v_updates NUMBER := 0;
        v_deletes NUMBER := 0;

    BEGIN
        DBMS_OUTPUT.PUT_LINE('========================================');
        DBMS_OUTPUT.PUT_LINE('ENROLLMENT AUDIT REPORT');
        DBMS_OUTPUT.PUT_LINE(
            'Since: ' || TO_CHAR(p_since, 'DD-MON-YYYY HH24:MI:SS')
        );
        DBMS_OUTPUT.PUT_LINE('========================================');

        -- Explicit outer cursor processing
        OPEN c_enrollments;

        LOOP
            FETCH c_enrollments INTO r_enrollment;
            EXIT WHEN c_enrollments%NOTFOUND;

            DBMS_OUTPUT.PUT_LINE('----------------------------------------');
            DBMS_OUTPUT.PUT_LINE(
                'Student: ' || r_enrollment.student_name
            );
            DBMS_OUTPUT.PUT_LINE(
                'Course: ' || r_enrollment.course_code
            );
            DBMS_OUTPUT.PUT_LINE(
                'Enrollment ID: ' || r_enrollment.enrollment_id
            );

            -- Process each enrollment's audit history
            FOR r IN c_audit(r_enrollment.enrollment_id)
            LOOP
                DBMS_OUTPUT.PUT_LINE(
                    r.action ||
                    ' | status ' ||
                    NVL(r.old_status, 'NULL') ||
                    ' -> ' ||
                    NVL(r.new_status, 'NULL') ||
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

                -- Count actions using CASE inside the loop
                CASE r.action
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

        DBMS_OUTPUT.PUT_LINE('----------------------------------------');
        DBMS_OUTPUT.PUT_LINE('AUDIT SUMMARY');
        DBMS_OUTPUT.PUT_LINE('Inserts: ' || v_inserts);
        DBMS_OUTPUT.PUT_LINE('Updates: ' || v_updates);
        DBMS_OUTPUT.PUT_LINE('Deletes: ' || v_deletes);
        DBMS_OUTPUT.PUT_LINE('========================================');

    END audit_report;

END report_pkg;
/

-- ============================================================
-- VALIDATION: CHECK PACKAGE AND PACKAGE BODY STATUS
-- ============================================================

SELECT object_name,
       object_type,
       status
FROM user_objects
WHERE object_name = 'REPORT_PKG'
ORDER BY object_type;

-- Display compilation errors if any
SELECT line,
       position,
       text
FROM user_errors
WHERE name = 'REPORT_PKG'
ORDER BY sequence;


SET SERVEROUTPUT ON;

BEGIN
    report_pkg.audit_report(
        p_since => TIMESTAMP '2026-11-23 00:00:00'
    );
END;
/
