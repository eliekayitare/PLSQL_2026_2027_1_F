
SET SERVEROUTPUT ON;

-- ===========================================
-- PROCEDURE: pr_recalculate_all_gpas
-- Purpose : recalculates the GPA of every Active student who has at least
--           p_min_graded graded courses, and counts changed/unchanged GPAs
-- Params  : p_min_graded IN  NUMBER DEFAULT 1
--           p_changed    OUT NUMBER
--           p_unchanged  OUT NUMBER
-- Rules   : R7, R8 (through pr_recalculate_gpa), R9 (no COMMIT or ROLLBACK)
-- Author  : NIYOYITA Larissa Daniella | ID: 29556
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_recalculate_all_gpas
(
    p_min_graded IN  NUMBER DEFAULT 1,
    p_changed    OUT NUMBER,
    p_unchanged  OUT NUMBER
)
IS
    v_graded_count NUMBER;
    v_old_gpa      students.gpa%TYPE;
    v_new_gpa      students.gpa%TYPE;
BEGIN
    p_changed   := 0;
    p_unchanged := 0;

    -- Cursor FOR loop over all Active students
    FOR student_rec IN (SELECT student_id
                          FROM students
                         WHERE status = 'Active')
    LOOP
        -- Number of graded courses for this student
        SELECT COUNT(*)
          INTO v_graded_count
          FROM enrollments
         WHERE student_id = student_rec.student_id
           AND score IS NOT NULL;

        -- Only students with enough graded courses are recalculated
        IF v_graded_count >= p_min_graded THEN
            pr_recalculate_gpa(student_rec.student_id, v_old_gpa, v_new_gpa);

            IF NVL(v_old_gpa, -1) <> NVL(v_new_gpa, -1) THEN
                p_changed := p_changed + 1;
            ELSE
                p_unchanged := p_unchanged + 1;
            END IF;
        END IF;
    END LOOP;
END;
/

-- Test 1: default value for p_min_graded (1)
DECLARE
    v_changed   NUMBER;
    v_unchanged NUMBER;
BEGIN
    pr_recalculate_all_gpas(p_changed => v_changed, p_unchanged => v_unchanged);
    DBMS_OUTPUT.PUT_LINE('Default (min 1) -> changed: ' || v_changed ||
                         ', unchanged: ' || v_unchanged);
END;
/
ROLLBACK;   -- undo the GPA updates so the next test starts from the same data

-- Test 2: named notation with p_min_graded => 3
DECLARE
    v_changed   NUMBER;
    v_unchanged NUMBER;
BEGIN
    pr_recalculate_all_gpas(p_min_graded => 3,
                            p_changed    => v_changed,
                            p_unchanged  => v_unchanged);
    DBMS_OUTPUT.PUT_LINE('Named (min 3)   -> changed: ' || v_changed ||
                         ', unchanged: ' || v_unchanged);
END;
/
ROLLBACK;

-- ===========================================
-- PROCEDURE: pr_course_report
-- Purpose : prints a report per course (instructor, seats left, graded count,
--           average score, A-F distribution) and a department total
-- Params  : p_department IN VARCHAR2 DEFAULT NULL (NULL = all departments)
-- Rules   : R6 (through fn_letter_grade), R3 (through fn_seats_left), R9
-- Author  : NIYOYITA Larissa Daniella | ID: 29556
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_course_report
(
    p_department IN VARCHAR2 DEFAULT NULL
)
IS
    v_course_id   courses.course_id%TYPE;
    v_course_code courses.course_code%TYPE;
    v_course_name courses.course_name%TYPE;
    v_instructor  courses.instructor%TYPE;
    v_score       enrollments.score%TYPE;

    v_seats_left  NUMBER;
    v_enrolled    NUMBER;
    v_graded      NUMBER;
    v_sum_score   NUMBER;
    v_average     NUMBER;
    v_a NUMBER; v_b NUMBER; v_c NUMBER; v_d NUMBER; v_f NUMBER;

    -- Department totals
    v_tot_courses  NUMBER := 0;
    v_tot_enrolled NUMBER := 0;
    v_tot_graded   NUMBER := 0;
    v_tot_sum      NUMBER := 0;
    v_tot_a NUMBER := 0; v_tot_b NUMBER := 0; v_tot_c NUMBER := 0;
    v_tot_d NUMBER := 0; v_tot_f NUMBER := 0;

    -- Explicit outer cursor: the courses of the department (all if NULL)
    CURSOR c_courses IS
        SELECT course_id, course_code, course_name, instructor
          FROM courses
         WHERE p_department IS NULL
            OR UPPER(TRIM(department)) = UPPER(TRIM(p_department))
         ORDER BY department, course_code;

    -- Inner cursor with a parameter: the enrollments of one course
    CURSOR c_enrollments (p_course_id courses.course_id%TYPE) IS
        SELECT score
          FROM enrollments
         WHERE course_id = p_course_id
           AND status = 'Active';
BEGIN
    DBMS_OUTPUT.PUT_LINE('========================================');
    DBMS_OUTPUT.PUT_LINE('AUCA COURSE REPORT - ' ||
                         NVL(p_department, 'ALL DEPARTMENTS'));
    DBMS_OUTPUT.PUT_LINE('========================================');

    OPEN c_courses;
    LOOP
        FETCH c_courses INTO v_course_id, v_course_code, v_course_name, v_instructor;
        EXIT WHEN c_courses%NOTFOUND;

        -- Reset the counters for this course
        v_enrolled := 0;  v_graded := 0;  v_sum_score := 0;
        v_a := 0; v_b := 0; v_c := 0; v_d := 0; v_f := 0;

        v_seats_left := fn_seats_left(v_course_id);

        OPEN c_enrollments(v_course_id);
        LOOP
            FETCH c_enrollments INTO v_score;
            EXIT WHEN c_enrollments%NOTFOUND;

            v_enrolled := v_enrolled + 1;

            IF v_score IS NOT NULL THEN
                v_graded    := v_graded + 1;
                v_sum_score := v_sum_score + v_score;

                -- Grade distribution: CASE on the letter from fn_letter_grade (R6)
                CASE fn_letter_grade(v_score)
                    WHEN 'A' THEN v_a := v_a + 1;
                    WHEN 'B' THEN v_b := v_b + 1;
                    WHEN 'C' THEN v_c := v_c + 1;
                    WHEN 'D' THEN v_d := v_d + 1;
                    ELSE          v_f := v_f + 1;
                END CASE;
            END IF;
        END LOOP;
        CLOSE c_enrollments;

        IF v_graded > 0 THEN
            v_average := ROUND(v_sum_score / v_graded, 2);
        ELSE
            v_average := NULL;
        END IF;

        DBMS_OUTPUT.PUT_LINE(v_course_code || ' - ' || v_course_name);
        DBMS_OUTPUT.PUT_LINE('  Instructor : ' || NVL(v_instructor, 'Unknown instructor'));
        DBMS_OUTPUT.PUT_LINE('  Seats left : ' || v_seats_left ||
                             '   Active enrollments: ' || v_enrolled);
        DBMS_OUTPUT.PUT_LINE('  Graded     : ' || v_graded ||
                             '   Average: ' || NVL(TO_CHAR(v_average), 'No grades'));
        DBMS_OUTPUT.PUT_LINE('  Grades     : A=' || v_a || ' B=' || v_b || ' C=' || v_c ||
                             ' D=' || v_d || ' F=' || v_f);
        DBMS_OUTPUT.PUT_LINE('----------------------------------------');

        -- Add this course to the department totals
        v_tot_courses  := v_tot_courses + 1;
        v_tot_enrolled := v_tot_enrolled + v_enrolled;
        v_tot_graded   := v_tot_graded + v_graded;
        v_tot_sum      := v_tot_sum + v_sum_score;
        v_tot_a := v_tot_a + v_a;  v_tot_b := v_tot_b + v_b;  v_tot_c := v_tot_c + v_c;
        v_tot_d := v_tot_d + v_d;  v_tot_f := v_tot_f + v_f;
    END LOOP;
    CLOSE c_courses;

    -- Department total line
    DBMS_OUTPUT.PUT_LINE('TOTAL ' || NVL(p_department, 'ALL DEPARTMENTS') ||
                         ': courses=' || v_tot_courses ||
                         ', enrollments=' || v_tot_enrolled ||
                         ', graded=' || v_tot_graded ||
                         ', average=' || CASE WHEN v_tot_graded > 0
                                              THEN TO_CHAR(ROUND(v_tot_sum / v_tot_graded, 2))
                                              ELSE 'No grades' END);
    DBMS_OUTPUT.PUT_LINE('Grades: A=' || v_tot_a || ' B=' || v_tot_b || ' C=' || v_tot_c ||
                         ' D=' || v_tot_d || ' F=' || v_tot_f);
    DBMS_OUTPUT.PUT_LINE('========================================');
END;
/

-- Test 1: positional notation
BEGIN
    pr_course_report('Computer Science');
END;
/

-- Test 2: named notation
BEGIN
    pr_course_report(p_department => 'English');
END;
/

-- Test 3: no argument (all departments)
BEGIN
    pr_course_report;
END;
/

-- Both procedures are VALID
SELECT object_name, status
  FROM user_objects
 WHERE object_type = 'PROCEDURE'
   AND object_name IN ('PR_RECALCULATE_ALL_GPAS', 'PR_COURSE_REPORT')
 ORDER BY object_name;