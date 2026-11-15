 | Phase 3 | 
SET SERVEROUTPUT ON SIZE UNLIMITED

-- ===========================================
-- PROCEDURE: pr_recalculate_all_gpas
-- Purpose : recalculates the GPA of every Active student with enough graded courses
-- Params : p_min_graded IN NUMBER DEFAULT 1
--          p_changed    OUT NUMBER
--          p_unchanged  OUT NUMBER
-- Rules : R7, R8, R9
-- Author : Rwigamba Irakoze Corban | ID: 20251SEN254
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_recalculate_all_gpas (
    p_min_graded IN  NUMBER DEFAULT 1,
    p_changed    OUT NUMBER,
    p_unchanged  OUT NUMBER
)
IS
    v_old students.gpa%TYPE;
    v_new students.gpa%TYPE;
BEGIN
    p_changed   := 0;
    p_unchanged := 0;
FOR rec IN (SELECT s.student_id,
(SELECT COUNT(*)
FROM   enrollments e
WHERE  e.student_id = s.student_id
AND    e.score IS NOT NULL) AS graded_count
FROM   students s
WHERE  s.status = 'Active'
ORDER BY s.student_id)
LOOP
IF rec.graded_count >= p_min_graded THEN
pr_recalculate_gpa(rec.student_id, v_old, v_new);
IF v_new <> v_old THEN
p_changed := p_changed + 1;
ELSE
p_unchanged := p_unchanged + 1;
END IF;
END IF;
 END LOOP;
END pr_recalculate_all_gpas;
/


DECLARE
    v_changed   NUMBER;
    v_unchanged NUMBER;
BEGIN
pr_recalculate_all_gpas(p_changed => v_changed, p_unchanged => v_unchanged);
DBMS_OUTPUT.PUT_LINE('Default (min 1)  -> changed: ' || v_changed || ', unchanged: ' || v_unchanged);
ROLLBACK;

pr_recalculate_all_gpas(p_min_graded => 3, p_changed => v_changed, p_unchanged => v_unchanged);
DBMS_OUTPUT.PUT_LINE('p_min_graded => 3 -> changed: ' || v_changed || ', unchanged: ' || v_unchanged);
ROLLBACK;
END;
/

-- ===========================================
-- PROCEDURE: pr_course_report
-- Purpose : prints a course report (outer cursor = courses, inner cursor = enrollments)
-- Params : p_department IN courses.department%TYPE DEFAULT NULL (NULL = all departments)
-- Rules : R3 (via fn_seats_left), R6 (via fn_letter_grade)
-- Author : Rwigamba Irakoze Corban | 20251SEN254
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_course_report (
    p_department IN courses.department%TYPE DEFAULT NULL
)
IS
    CURSOR c_courses IS
        SELECT course_id, course_code, course_name, instructor
        FROM   courses
        WHERE  p_department IS NULL OR department = p_department
        ORDER BY course_code;

    CURSOR c_enr (p_course_id courses.course_id%TYPE) IS
        SELECT score
        FROM   enrollments
        WHERE  course_id = p_course_id;

    v_course   c_courses%ROWTYPE;
    v_enr      c_enr%ROWTYPE;

    v_enrolled NUMBER;  v_graded NUMBER;  v_sum NUMBER;
    v_a NUMBER;  v_b NUMBER;  v_c NUMBER;  v_d NUMBER;  v_f NUMBER;

    t_courses  NUMBER := 0;  t_enrolled NUMBER := 0;
    t_graded   NUMBER := 0;  t_sum      NUMBER := 0;
BEGIN
    DBMS_OUTPUT.PUT_LINE('===== COURSE REPORT: ' || NVL(p_department, 'ALL DEPARTMENTS') || ' =====');
OPEN c_courses;
LOOP
FETCH c_courses INTO v_course;
EXIT WHEN c_courses%NOTFOUND;
v_enrolled := 0; v_graded := 0; v_sum := 0;
v_a := 0; v_b := 0; v_c := 0; v_d := 0; v_f := 0;

FOR v_enr IN c_enr(v_course.course_id) LOOP
v_enrolled := v_enrolled + 1;
IF v_enr.score IS NOT NULL THEN
v_graded := v_graded + 1;
v_sum    := v_sum + v_enr.score;
CASE fn_letter_grade(v_enr.score)
WHEN 'A' THEN v_a := v_a + 1;
WHEN 'B' THEN v_b := v_b + 1;
WHEN 'C' THEN v_c := v_c + 1;
WHEN 'D' THEN v_d := v_d + 1;
ELSE          v_f := v_f + 1;
END CASE;
END IF;
END LOOP;

DBMS_OUTPUT.PUT_LINE(v_course.course_code || ' - ' || v_course.course_name
|| ' | Instructor: ' || v_course.instructor
|| ' | Seats left: ' || fn_seats_left(v_course.course_id));
 DBMS_OUTPUT.PUT_LINE('   Graded: ' || v_graded
 || ' | Average: ' || CASE WHEN v_graded > 0 THEN TO_CHAR(ROUND(v_sum / v_graded, 2)) ELSE 'n/a' END
    || ' | A:' || v_a || ' B:' || v_b || ' C:' || v_c || ' D:' || v_d || ' F:' || v_f);

t_courses  := t_courses + 1;
t_enrolled := t_enrolled + v_enrolled;
t_graded   := t_graded + v_graded;
t_sum      := t_sum + v_sum;
END LOOP;
CLOSE c_courses;

    DBMS_OUTPUT.PUT_LINE('TOTAL ' || NVL(p_department, 'ALL DEPARTMENTS') || ': '
        || t_courses || ' courses, ' || t_enrolled || ' enrollments, ' || t_graded || ' graded, average '
        || CASE WHEN t_graded > 0 THEN TO_CHAR(ROUND(t_sum / t_graded, 2)) ELSE 'n/a' END);
END pr_course_report;
/

-- Tests: positional, named, no argument
BEGIN
    pr_course_report('Computer Science');
    pr_course_report(p_department => 'English');
    pr_course_report;
END;
/