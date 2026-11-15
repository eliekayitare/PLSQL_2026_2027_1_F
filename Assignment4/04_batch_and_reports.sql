SET SERVEROUTPUT ON;

-- ===========================================
-- PROCEDURE: pr_recalculate_all_gpas
-- Purpose : recalculates the GPA of every Active student who has at least
--           p_min_graded graded courses, and counts the results
-- Params  : p_min_graded IN NUMBER DEFAULT 1,
--           p_changed    OUT NUMBER,
--           p_unchanged  OUT NUMBER
-- Rules   : R7, R8, R9
-- Author  : Henriette Uwamariya | ID: 29585
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_recalculate_all_gpas (
    p_min_graded IN  NUMBER DEFAULT 1,
    p_changed    OUT NUMBER,
    p_unchanged  OUT NUMBER
) IS
    v_old_gpa students.gpa%TYPE;
    v_new_gpa students.gpa%TYPE;
    v_graded  NUMBER;
BEGIN
    p_changed   := 0;
    p_unchanged := 0;

    -- cursor FOR loop over all Active students
    FOR r_student IN (SELECT student_id
                        FROM students
                       WHERE status = 'Active'
                       ORDER BY student_id) LOOP

        -- how many graded courses does this student have?
        SELECT COUNT(*)
          INTO v_graded
          FROM enrollments
         WHERE student_id = r_student.student_id
           AND score IS NOT NULL;

        -- only students with enough graded courses are recalculated
        IF v_graded >= p_min_graded THEN
            pr_recalculate_gpa(r_student.student_id, v_old_gpa, v_new_gpa);

            -- NVL so that a NULL GPA does not break the comparison
            IF NVL(v_old_gpa, -1) <> NVL(v_new_gpa, -1) THEN
                p_changed := p_changed + 1;
            ELSE
                p_unchanged := p_unchanged + 1;
            END IF;
        END IF;
    END LOOP;
END pr_recalculate_all_gpas;
/

-- ===========================================
-- PROCEDURE: pr_course_report
-- Purpose : prints a report per course (instructor, seats left, graded count,
--           average, grade distribution) and a department total
-- Params  : p_department IN courses.department%TYPE DEFAULT NULL
--           (NULL means all departments)
-- Rules   : R3 (fn_seats_left), R6 (fn_letter_grade)
-- Author  : Henriette Uwamariya | ID: 29585
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_course_report (
    p_department IN courses.department%TYPE DEFAULT NULL
) IS
    -- outer explicit cursor: the courses of the department (all if NULL)
    CURSOR c_courses IS
        SELECT course_id, course_code, course_name, instructor
          FROM courses
         WHERE p_department IS NULL
            OR department = p_department
         ORDER BY course_code;

    -- inner cursor with a parameter: the enrollments of one course
    CURSOR c_enrollments (p_course_id courses.course_id%TYPE) IS
        SELECT score
          FROM enrollments
         WHERE course_id = p_course_id;

    v_course     c_courses%ROWTYPE;
    v_seats_left NUMBER;
    v_graded     NUMBER;
    v_sum        NUMBER;
    v_a NUMBER; v_b NUMBER; v_c NUMBER; v_d NUMBER; v_f NUMBER;

    -- department totals
    t_courses NUMBER := 0;
    t_graded  NUMBER := 0;
    t_sum     NUMBER := 0;
    t_a NUMBER := 0; t_b NUMBER := 0; t_c NUMBER := 0;
    t_d NUMBER := 0; t_f NUMBER := 0;
BEGIN
    DBMS_OUTPUT.PUT_LINE('=== COURSE REPORT: '
                         || NVL(p_department, 'All departments') || ' ===');

    OPEN c_courses;
    LOOP
        FETCH c_courses INTO v_course;
        EXIT WHEN c_courses%NOTFOUND;

        -- reset the counters for this course
        v_graded := 0;
        v_sum    := 0;
        v_a := 0; v_b := 0; v_c := 0; v_d := 0; v_f := 0;

        -- seats left comes from the helper function, not repeated logic
        v_seats_left := fn_seats_left(v_course.course_id);

        -- inner cursor FOR loop over this course's enrollments
        FOR r_enr IN c_enrollments(v_course.course_id) LOOP
            IF r_enr.score IS NOT NULL THEN
                v_graded := v_graded + 1;
                v_sum    := v_sum + r_enr.score;

                -- CASE on the letter grade to count the distribution
                CASE fn_letter_grade(r_enr.score)
                    WHEN 'A' THEN v_a := v_a + 1;
                    WHEN 'B' THEN v_b := v_b + 1;
                    WHEN 'C' THEN v_c := v_c + 1;
                    WHEN 'D' THEN v_d := v_d + 1;
                    ELSE          v_f := v_f + 1;
                END CASE;
            END IF;
        END LOOP;

        DBMS_OUTPUT.PUT_LINE(v_course.course_code || ' - ' || v_course.course_name
            || ' | Instructor: ' || NVL(v_course.instructor, 'TBD')
            || ' | Seats left: ' || NVL(TO_CHAR(v_seats_left), 'N/A'));
        DBMS_OUTPUT.PUT_LINE('   Graded: ' || v_graded
            || ' | Average: ' || CASE WHEN v_graded = 0 THEN 'N/A'
                                      ELSE TO_CHAR(ROUND(v_sum / v_graded, 2)) END
            || ' | A=' || v_a || ' B=' || v_b || ' C=' || v_c
            || ' D=' || v_d || ' F=' || v_f);

        -- add this course to the department totals
        t_courses := t_courses + 1;
        t_graded  := t_graded + v_graded;
        t_sum     := t_sum + v_sum;
        t_a := t_a + v_a; t_b := t_b + v_b; t_c := t_c + v_c;
        t_d := t_d + v_d; t_f := t_f + v_f;
    END LOOP;
    CLOSE c_courses;

    -- the department total line
    DBMS_OUTPUT.PUT_LINE('DEPARTMENT TOTAL: ' || t_courses || ' courses | Graded: ' || t_graded
        || ' | Average: ' || CASE WHEN t_graded = 0 THEN 'N/A'
                                  ELSE TO_CHAR(ROUND(t_sum / t_graded, 2)) END
        || ' | A=' || t_a || ' B=' || t_b || ' C=' || t_c
        || ' D=' || t_d || ' F=' || t_f);

EXCEPTION
    -- close the outer cursor if an error happens while it is open
    WHEN OTHERS THEN
        IF c_courses%ISOPEN THEN
            CLOSE c_courses;
        END IF;
        RAISE;
END pr_course_report;
/

-- ===========================================
-- TEST 3.1a: pr_recalculate_all_gpas with the default p_min_graded
-- The OUT parameters are passed by name because the default parameter
-- comes first and is skipped.
-- ===========================================
DECLARE
    v_changed   NUMBER;
    v_unchanged NUMBER;
BEGIN
    pr_recalculate_all_gpas(p_changed => v_changed, p_unchanged => v_unchanged);
    DBMS_OUTPUT.PUT_LINE('Default (min 1): changed=' || v_changed
                         || ' unchanged=' || v_unchanged);
    -- COMMIT would make the new GPAs and the log rows permanent.
    -- ROLLBACK undoes them so the data stays the same for Phase 4.
    ROLLBACK;
END;
/

-- ===========================================
-- TEST 3.1b: named notation with p_min_graded => 3
-- ===========================================
DECLARE
    v_changed   NUMBER;
    v_unchanged NUMBER;
BEGIN
    pr_recalculate_all_gpas(p_min_graded => 3,
                            p_changed    => v_changed,
                            p_unchanged  => v_unchanged);
    DBMS_OUTPUT.PUT_LINE('Named (min 3): changed=' || v_changed
                         || ' unchanged=' || v_unchanged);
    ROLLBACK;
END;
/

-- ===========================================
-- TEST 3.2a: pr_course_report, positional notation
-- ===========================================
BEGIN
    pr_course_report('Computer Science');
END;
/

-- ===========================================
-- TEST 3.2b: pr_course_report, named notation
-- ===========================================
BEGIN
    pr_course_report(p_department => 'English');
END;
/

-- ===========================================
-- TEST 3.2c: pr_course_report, no argument (all departments)
-- ===========================================
BEGIN
    pr_course_report;
END;
/