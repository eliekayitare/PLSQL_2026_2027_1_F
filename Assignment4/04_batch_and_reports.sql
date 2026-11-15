-- ===========================================
-- PROCEDURE: pr_recalculate_all_gpas
-- Purpose : recalculates the GPA of every Active student who has at
--           least p_min_graded graded courses, and counts how many
--           GPAs changed and how many stayed the same
-- Params  : p_min_graded IN  NUMBER DEFAULT 1
--           p_changed    OUT NUMBER  (GPAs that changed)
--           p_unchanged  OUT NUMBER  (GPAs that stayed the same)
-- Returns : nothing (procedure); the counts are in the OUT parameters
-- Rules   : R7 and R8 (applied by pr_recalculate_gpa, which this
--           procedure calls for each student, so the GPA logic and
--           the logging are not repeated here);
--           R9 (no COMMIT or ROLLBACK)
-- Author  : Icyiza Uwase Jessica | ID: 29759
-- ===========================================

CREATE OR REPLACE PROCEDURE pr_recalculate_all_gpas (
    p_min_graded IN NUMBER DEFAULT 1,
    p_changed    OUT NUMBER,
    p_unchanged  OUT NUMBER
)
IS
    v_old_gpa students.gpa%TYPE;
    v_new_gpa students.gpa%TYPE;
BEGIN
    p_changed := 0;
    p_unchanged := 0;

    -- Cursor FOR loop: Oracle opens the cursor, fetches each row into
    -- student_rec and closes the cursor automatically.
    -- The query keeps only Active students whose number of graded
    -- courses (score IS NOT NULL) is at least p_min_graded.
    FOR student_rec IN (
        SELECT s.student_id
        FROM students s
        WHERE s.status = 'Active'
          AND (
              SELECT COUNT(*)
              FROM enrollments e
              WHERE e.student_id = s.student_id
                AND e.score IS NOT NULL
          ) >= p_min_graded
    )
    LOOP
        -- Recalculate each qualifying student's GPA
        pr_recalculate_gpa(
            student_rec.student_id,
            v_old_gpa,
            v_new_gpa
        );

        -- Compare old and new GPA to count the result. NVL(...,-1)
        -- keeps the comparison correct when a GPA is NULL.
        IF NVL(v_old_gpa, -1) <> NVL(v_new_gpa, -1) THEN
            p_changed := p_changed + 1;
        ELSE
            p_unchanged := p_unchanged + 1;
        END IF;
    END LOOP;
END;
/

SET SERVEROUTPUT ON;
-- default value for p_min_graded (= 1).
-- The first parameter is skipped, so the OUT parameters must be
-- passed by name. This call uses named notation for them only.
DECLARE
    v_changed   NUMBER;
    v_unchanged NUMBER;
BEGIN
    pr_recalculate_all_gpas(
        p_min_graded => 3,
        p_changed   => v_changed,
        p_unchanged => v_unchanged
    );

    DBMS_OUTPUT.PUT_LINE('Students changed: ' || v_changed);
    DBMS_OUTPUT.PUT_LINE('Students unchanged: ' || v_unchanged);
END;
/
-- Undo test 1 so that test 2 starts from the same data. Without this,
-- the GPAs fixed by test 1 would show up as "unchanged" in test 2.
-- (This ROLLBACK is outside the procedure, so R9 is respected.)
ROLLBACK;
-- ===========================================
-- PROCEDURE: pr_course_report
-- Purpose : prints a report of courses: instructor, seats left,
--           number graded, average score and grade distribution for
--           each course, then a total for the department
-- Params  : p_department IN VARCHAR2 DEFAULT NULL
--           (NULL means all departments)
-- Returns : nothing (procedure); output goes to DBMS_OUTPUT.
--           The procedure only reads data, it changes nothing.
-- Rules   : R3 (seats left through fn_seats_left),
--           R6 (grade distribution A to F),
--           R9 (no COMMIT or ROLLBACK)
-- Author  : Icyiza Uwase Jessica | ID: 29759
-- ===========================================


CREATE OR REPLACE PROCEDURE pr_course_report (
    p_department IN VARCHAR2 DEFAULT NULL
)
IS
    -- Outer cursor:the courses of the department (all courses when
    -- p_department is NULL). UPPER makes the match case-insensitive.
    CURSOR c_courses IS
        SELECT course_id,
               course_code,
               course_name,
               instructor
        FROM courses
        WHERE p_department IS NULL
           OR UPPER(department) = UPPER(p_department)
        ORDER BY course_code;

    -- Inner cursor: retrieves enrollments for one course
    -- It is reopened for every course with a different p_course_id.
    CURSOR c_enrollments (
        cp_course_id courses.course_id%TYPE
    ) IS
        SELECT score, grade
        FROM enrollments
        WHERE course_id = cp_course_id;
     -- Record variables that receive one fetched row each
    v_course c_courses%ROWTYPE;
    v_enrollment c_enrollments%ROWTYPE;
     -- Per-course values (reset for every course)
    v_seats NUMBER;
    v_graded NUMBER;
    v_total_score NUMBER;
    v_average NUMBER;
    -- Grade counters for one course
    v_a NUMBER;
    v_b NUMBER;
    v_c NUMBER;
    v_d NUMBER;
    v_f NUMBER;

    -- Department totals
    v_total_courses NUMBER := 0;
    v_total_graded NUMBER := 0;
    v_department_score NUMBER := 0;

    v_total_a NUMBER := 0;
    v_total_b NUMBER := 0;
    v_total_c NUMBER := 0;
    v_total_d NUMBER := 0;
    v_total_f NUMBER := 0;

BEGIN
    DBMS_OUTPUT.PUT_LINE('======================================');
    DBMS_OUTPUT.PUT_LINE('          COURSE REPORT');
    DBMS_OUTPUT.PUT_LINE('Department: ' ||
        NVL(p_department, 'ALL DEPARTMENTS'));
    DBMS_OUTPUT.PUT_LINE('======================================');

    -- Open the outer cursor
    OPEN c_courses;

    LOOP
        -- Fetch one course
        FETCH c_courses INTO v_course;

        EXIT WHEN c_courses%NOTFOUND;

        -- Reset course totals
        v_graded := 0;
        v_total_score := 0;

        v_a := 0;
        v_b := 0;
        v_c := 0;
        v_d := 0;
        v_f := 0;

        -- Get seats remaining
        v_seats := fn_seats_left(v_course.course_id);

        -- Open inner cursor for this course
        OPEN c_enrollments(v_course.course_id);

        LOOP
            FETCH c_enrollments INTO v_enrollment;

            EXIT WHEN c_enrollments%NOTFOUND;

            -- Count only enrollments with a score
            IF v_enrollment.score IS NOT NULL THEN

                v_graded := v_graded + 1;
                v_total_score := v_total_score +
                                 v_enrollment.score;

                -- Count grade distribution using CASE
                CASE v_enrollment.grade
                    WHEN 'A' THEN
                        v_a := v_a + 1;
                    WHEN 'B' THEN
                        v_b := v_b + 1;
                    WHEN 'C' THEN
                        v_c := v_c + 1;
                    WHEN 'D' THEN
                        v_d := v_d + 1;
                    WHEN 'F' THEN
                        v_f := v_f + 1;
                END CASE;

            END IF;

        END LOOP;

        -- Close inner cursor
        CLOSE c_enrollments;

        -- Calculate average score
        IF v_graded > 0 THEN
            v_average := ROUND(v_total_score / v_graded, 2);
        ELSE
            v_average := NULL;
        END IF;

        -- Display course information
        DBMS_OUTPUT.PUT_LINE('--------------------------------------');
        DBMS_OUTPUT.PUT_LINE(
            'Course: ' || v_course.course_code ||
            ' - ' || v_course.course_name
        );

        DBMS_OUTPUT.PUT_LINE(
            'Instructor: ' || v_course.instructor
        );

        DBMS_OUTPUT.PUT_LINE(
            'Seats left: ' || v_seats
        );

        DBMS_OUTPUT.PUT_LINE(
            'Graded enrollments: ' || v_graded
        );

        DBMS_OUTPUT.PUT_LINE(
            'Average score: ' ||
            NVL(TO_CHAR(v_average), 'No grades')
        );

        DBMS_OUTPUT.PUT_LINE(
            'Grades: A=' || v_a ||
            ', B=' || v_b ||
            ', C=' || v_c ||
            ', D=' || v_d ||
            ', F=' || v_f
        );

        -- Add to department totals
        v_total_courses := v_total_courses + 1;
        v_total_graded := v_total_graded + v_graded;
        v_department_score := v_department_score +
                              v_total_score;

        v_total_a := v_total_a + v_a;
        v_total_b := v_total_b + v_b;
        v_total_c := v_total_c + v_c;
        v_total_d := v_total_d + v_d;
        v_total_f := v_total_f + v_f;

    END LOOP;

    -- Close outer cursor
    CLOSE c_courses;

    -- Display department totals
    DBMS_OUTPUT.PUT_LINE('======================================');
    DBMS_OUTPUT.PUT_LINE('         DEPARTMENT TOTAL');
    DBMS_OUTPUT.PUT_LINE('======================================');

    DBMS_OUTPUT.PUT_LINE(
        'Total courses: ' || v_total_courses
    );

    DBMS_OUTPUT.PUT_LINE(
        'Total graded enrollments: ' || v_total_graded
    );

    IF v_total_graded > 0 THEN
        DBMS_OUTPUT.PUT_LINE(
            'Department average: ' ||
            ROUND(v_department_score / v_total_graded, 2)
        );
    ELSE
        DBMS_OUTPUT.PUT_LINE('Department average: No grades');
    END IF;

    DBMS_OUTPUT.PUT_LINE(
        'Grades: A=' || v_total_a ||
        ', B=' || v_total_b ||
        ', C=' || v_total_c ||
        ', D=' || v_total_d ||
        ', F=' || v_total_f
    );

    DBMS_OUTPUT.PUT_LINE('======================================');

END;
/

SET SERVEROUTPUT ON;
-- positional notation, one department
BEGIN
    pr_course_report('Computer Science');
END;
/
-- named notation, another department
BEGIN
    pr_course_report(
        p_department => 'English'
    );
END;
/
--no argument, all departments (the DEFAULT NULL is used)
BEGIN
    pr_course_report;
END;
/