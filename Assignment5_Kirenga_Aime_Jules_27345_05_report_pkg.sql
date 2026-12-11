-- =====================================================
-- ASSIGNMENT 5: REGISTRAR MODULE 2.0
-- PHASE 4: REPORTS AND TUITION
-- PACKAGE: report_pkg
-- PURPOSE: Tuition calculations and academic reports
-- AUTHOR: Kirenga Aime Jules | ID: 27345
-- =====================================================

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

END report_pkg;
/

-- =====================================================
-- PHASE 4: PACKAGE BODY
-- PACKAGE: report_pkg
-- PURPOSE: Tuition calculations and academic reports
-- =====================================================

CREATE OR REPLACE PACKAGE BODY report_pkg AS

    -- =================================================
    -- FUNCTION: tuition_for_credits
    -- PURPOSE: Calculates tuition using total credits.
    -- PARAMETER: p_credits - number of credits.
    -- RULE: R10 - RWF 150,000 per credit.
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
    -- =================================================
    PROCEDURE course_report(
        p_department IN VARCHAR2 DEFAULT NULL
    )
    IS
        -- Cursor: retrieves courses by department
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

        -- Cursor: retrieves enrollments for one course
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

END report_pkg;
/

-- =====================================================
-- TEST 1: Check tuition for students 1001 to 1010
-- =====================================================

SELECT
    s.student_id,
    s.first_name || ' ' || s.last_name AS student_name,
    report_pkg.tuition_for_student(s.student_id) AS tuition
FROM students s
WHERE s.student_id BETWEEN 1001 AND 1010
ORDER BY s.student_id;

-- =====================================================
-- TEST 2: Student transcript
-- =====================================================

SET SERVEROUTPUT ON;

BEGIN
    report_pkg.student_transcript(1001);
END;
/

-- =====================================================
-- TEST 3: Computer Science course report
-- =====================================================

BEGIN
    report_pkg.course_report('Computer Science');
END;
/

SELECT object_name, object_type, status
FROM user_objects
WHERE object_name = 'REPORT_PKG'
ORDER BY object_type;
