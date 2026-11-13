-- ===========================================
-- PROCEDURE: pr_recalculate_all_gpas
-- Purpose  : recalculates the GPA of every Active student who has
--            at least p_min_graded graded courses and counts how
--            many GPAs changed and how many stayed the same
-- Params   : p_min_graded IN  NUMBER DEFAULT 1
--            p_changed    OUT NUMBER
--            p_unchanged  OUT NUMBER
-- Returns  : nothing (the counts are returned in the OUT parameters)
-- Rules    : R1 (Active students only), R7, R8 (through
--            pr_recalculate_gpa), R9
-- Author   : Kalisa Jedidia | ID: 29565
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_recalculate_all_gpas (
p_min_graded IN  NUMBER DEFAULT 1,
p_changed    OUT NUMBER,
p_unchanged  OUT NUMBER)
IS
v_old students.gpa%TYPE;
v_new students.gpa%TYPE;
BEGIN
p_changed   := 0;
p_unchanged := 0; 
FOR r IN (SELECT s.student_id,
(SELECT COUNT(*)
FROM enrollments e
WHERE e.student_id = s.student_id
AND e.score IS NOT NULL) AS graded_courses
FROM students s
WHERE s.status = 'Active'
ORDER BY s.student_id)
LOOP
IF r.graded_courses >= p_min_graded THEN
pr_recalculate_gpa(r.student_id, v_old, v_new); 
IF NVL(v_old, -1) <> NVL(v_new, -1) THEN
p_changed := p_changed + 1;
ELSE
p_unchanged := p_unchanged + 1;
END IF;
END IF;
END LOOP;
END;
/

-- ===========================================
-- PROCEDURE: pr_course_report
-- Purpose  : prints a report per course (instructor, seats left,
--            graded count, average score, grade distribution) and a
--            department total
-- Params   : p_department IN VARCHAR2 DEFAULT NULL
--            (NULL means all departments)
-- Returns  : nothing (the report is printed with DBMS_OUTPUT)
-- Rules    : R3 (seats left through fn_seats_left), R6 (grades
--            through fn_letter_grade)
-- Author   : Kalisa Jedidia | ID: 29565
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_course_report (
p_department IN VARCHAR2 DEFAULT NULL)
IS
-- outer cursor: the courses of the department
CURSOR c_courses IS
SELECT course_id,
course_code,course_name,instructor
FROM courses
WHERE p_department IS NULL
OR department = p_department
ORDER BY course_code; 
-- inner cursor with a parameter: the enrollments of one course
CURSOR c_enrollments (p_course_id courses.course_id%TYPE) IS
SELECT score
FROM enrollments
WHERE course_id = p_course_id; 
v_course  c_courses%ROWTYPE; 
-- per-course counters
v_graded  NUMBER;
v_sum     NUMBER;
v_a       NUMBER;
v_b       NUMBER;
v_c       NUMBER;
v_d       NUMBER;
v_f       NUMBER; 
    -- department totals
t_courses NUMBER := 0;
t_graded  NUMBER := 0;
t_sum     NUMBER := 0;
t_a       NUMBER := 0;
t_b       NUMBER := 0;
t_c       NUMBER := 0;
t_d       NUMBER := 0;
t_f       NUMBER := 0;
BEGIN
DBMS_OUTPUT.PUT_LINE('COURSE REPORT - '
|| NVL(p_department, 'All departments'));
DBMS_OUTPUT.PUT_LINE('=========================================='); 
OPEN c_courses;
LOOP
FETCH c_courses INTO v_course;
EXIT WHEN c_courses%NOTFOUND; 
v_graded := 0;
v_sum    := 0;
v_a := 0;  v_b := 0;  v_c := 0;  v_d := 0;  v_f := 0; 
FOR r IN c_enrollments(v_course.course_id) LOOP
IF r.score IS NOT NULL THEN
v_graded := v_graded + 1;
v_sum    := v_sum + r.score;
 
CASE fn_letter_grade(r.score)
WHEN 'A' THEN v_a := v_a + 1;
WHEN 'B' THEN v_b := v_b + 1;
WHEN 'C' THEN v_c := v_c + 1;
WHEN 'D' THEN v_d := v_d + 1;
ELSE          v_f := v_f + 1;
END CASE;
END IF;
END LOOP; 
DBMS_OUTPUT.PUT_LINE(v_course.course_code || ' - ' || v_course.course_name);
DBMS_OUTPUT.PUT_LINE('  Instructor : ' || NVL(v_course.instructor, 'Not assigned'));
DBMS_OUTPUT.PUT_LINE('  Seats left : ' || fn_seats_left(v_course.course_id));
DBMS_OUTPUT.PUT_LINE('  Graded     : ' || v_graded
|| '   Average: '
|| CASE WHEN v_graded = 0 THEN 'n/a'
ELSE TO_CHAR(ROUND(v_sum / v_graded, 2), 'FM990.00') END);
DBMS_OUTPUT.PUT_LINE('  Grades     : A=' || v_a || ' B=' || v_b
|| ' C=' || v_c || ' D=' || v_d || ' F=' || v_f); 
t_courses := t_courses + 1;
t_graded  := t_graded + v_graded;
t_sum     := t_sum + v_sum;
t_a := t_a + v_a;  t_b := t_b + v_b;  t_c := t_c + v_c;
t_d := t_d + v_d;  t_f := t_f + v_f;
END LOOP;
CLOSE c_courses; 
DBMS_OUTPUT.PUT_LINE('------------------------------------------');
DBMS_OUTPUT.PUT_LINE('TOTAL (' || NVL(p_department, 'All departments') || '): '
|| t_courses || ' courses, ' || t_graded || ' graded, average '
|| CASE WHEN t_graded = 0 THEN 'n/a'
ELSE TO_CHAR(ROUND(t_sum / t_graded, 2), 'FM990.00') END
|| ', A=' || t_a || ' B=' || t_b || ' C=' || t_c
|| ' D=' || t_d || ' F=' || t_f);
END;
/
-- ===========================================
-- TEST 3.1: pr_recalculate_all_gpas
-- Each call is followed by ROLLBACK so that both calls start from
-- the same data and the test leaves nothing behind.
-- ===========================================
 
-- Call 1: default p_min_graded (OUT parameters passed by name,
-- because the defaulted IN parameter comes first)
DECLARE
v_changed   NUMBER;
v_unchanged NUMBER;
BEGIN
pr_recalculate_all_gpas(p_changed => v_changed, p_unchanged => v_unchanged);
DBMS_OUTPUT.PUT_LINE('Default (min 1 graded): changed = ' || v_changed
|| ', unchanged = ' || v_unchanged);
END;
/
ROLLBACK;
 

DECLARE
v_changed   NUMBER;
v_unchanged NUMBER;
BEGIN
pr_recalculate_all_gpas(p_min_graded => 3,
p_changed    => v_changed,
p_unchanged  => v_unchanged);
DBMS_OUTPUT.PUT_LINE('Named (min 3 graded)  : changed = ' || v_changed
|| ', unchanged = ' || v_unchanged);
END;
/
ROLLBACK;
 
-- ===========================================
-- TEST 3.2: pr_course_report
-- ===========================================
BEGIN
pr_course_report('Computer Science');         
END;
/
 
BEGIN
pr_course_report(p_department => 'English');  
END;
/
 
BEGIN
pr_course_report;                              
END;
/
 




