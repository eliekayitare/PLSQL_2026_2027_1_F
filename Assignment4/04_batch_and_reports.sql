-- ===========================================
-- PROCEDURE: pr_recalculate_all_gpas
-- Purpose : recalculates the GPA of every Active student who has
--           enough graded courses, and counts the results
-- Params  : p_min_graded IN NUMBER DEFAULT 1
--           p_changed    OUT NUMBER
--           p_unchanged  OUT NUMBER
-- Returns : nothing (results come back in the OUT parameters)
-- Rules   : R1 (only Active students), R7 (GPA rule, applied by
--           pr_recalculate_gpa), R8 (logging, done by pr_recalculate_gpa),
--           R9 (no COMMIT or ROLLBACK here)
-- Author  :Nurssah Ufitinema | ID: 29584
-- ===========================================
---Phase 3: Batch Processing and Reports with Cursors
--3.1
create or replace PROCEDURE pr_recalculate_all_gpas(p_min_graded IN NUMBER DEFAULT 1,p_changed OUT NUMBER,p_unchanged OUT NUMBER) IS
v_old_gpa students.gpa%type;
v_new_gpa students.gpa%type;
begin

p_changed:=0;
p_unchanged :=0;

FOR v_student IN (
    SELECT students.student_id,(SELECT COUNT(*) FROM enrollments WHERE enrollments.student_id = students.student_id
AND enrollments.score IS NOT NULL) AS graded_count FROM students WHERE students.status = 'Active') loop
IF v_student.graded_count >= p_min_graded THEN
pr_recalculate_gpa(v_student.student_id, v_old_gpa, v_new_gpa);
IF NVL(v_old_gpa, -1) <> NVL(v_new_gpa, -1) THEN
p_changed := p_changed + 1; 
else
p_unchanged := p_unchanged + 1; 
END IF;
END IF;
END LOOP;
end;
/

-- ===========================================
-- TEST: pr_recalculate_all_gpas
-- Call 1 uses the default value of p_min_graded
-- Call 2 uses named notation (p_min_graded => 3)
-- ===========================================
set SERVEROUTPUT on;
DECLARE
v_changed   NUMBER;
v_unchanged NUMBER;
begin
 pr_recalculate_all_gpas(p_changed => v_changed, p_unchanged => v_unchanged);
DBMS_OUTPUT.PUT_LINE('Default (min 1) -> changed: ' || v_changed ||', unchanged: ' || v_unchanged);
ROLLBACK;

pr_recalculate_all_gpas(p_min_graded => 3,
p_changed => v_changed, p_unchanged  => v_unchanged);
DBMS_OUTPUT.PUT_LINE('Named (min 3)   -> changed: ' || v_changed ||', unchanged: ' || v_unchanged);
ROLLBACK;
end;
/


-- ===========================================
-- PROCEDURE: pr_course_report
-- Purpose : prints a report of courses with seats left, graded count,
--           average score and grade distribution, plus a department total
-- Params  : p_department IN VARCHAR2 DEFAULT NULL (NULL = all departments)
-- Returns : nothing (prints with DBMS_OUTPUT)
-- Rules   : R3 (seats left, through fn_seats_left), R5, R6 (grades A-F)
-- Author  :Nurssah Ufitinema | ID: 29584
-- ===========================================
create or replace PROCEDURE pr_course_report(p_department IN VARCHAR2 DEFAULT NULL) IS
CURSOR c_courses IS
SELECT courses.course_id, courses.course_code, courses.course_name, courses.instructor FROM courses
WHERE p_department IS NULL OR courses.department = p_department ORDER BY courses.course_code;

CURSOR c_enrollments(p_course_id courses.course_id%TYPE) IS
    SELECT enrollments.score
    FROM enrollments
    WHERE enrollments.course_id = p_course_id
    AND enrollments.score IS NOT NULL;
v_graded NUMBER;
v_sum    NUMBER;
v_a NUMBER;
v_b NUMBER;
v_c NUMBER;
v_d NUMBER;
v_f NUMBER;
v_total_courses NUMBER := 0;
v_total_graded  NUMBER := 0;
v_total_sum     NUMBER := 0;
begin
DBMS_OUTPUT.PUT_LINE('===== COURSE REPORT: ' || NVL(p_department, 'All departments') || ' =====');
FOR v_course IN c_courses LOOP
v_graded := 0;
v_sum := 0;
v_a := 0;
v_b := 0;
v_c := 0;
v_d := 0;
v_f := 0;
FOR v_row IN c_enrollments(v_course.course_id) LOOP
v_graded := v_graded + 1;
v_sum := v_sum + v_row.score;
CASE fn_letter_grade(v_row.score)
WHEN 'A' THEN v_a := v_a + 1;
WHEN 'B' THEN v_b := v_b + 1;
WHEN 'C' THEN v_c := v_c + 1;
WHEN 'D' THEN v_d := v_d + 1;
ELSE v_f := v_f + 1;
END CASE;
END LOOP;
v_total_courses := v_total_courses + 1;
v_total_graded := v_total_graded + v_graded;
v_total_sum := v_total_sum + v_sum;
DBMS_OUTPUT.PUT_LINE('================================================');
DBMS_OUTPUT.PUT_LINE(v_course.course_code || ' - ' || v_course.course_name);
DBMS_OUTPUT.PUT_LINE('   Instructor : ' || v_course.instructor);
DBMS_OUTPUT.PUT_LINE('   Seats left : ' || fn_seats_left(v_course.course_id));
DBMS_OUTPUT.PUT_LINE('   Graded     : ' || v_graded);
IF v_graded > 0 THEN
DBMS_OUTPUT.PUT_LINE('   Average    : ' || ROUND(v_sum / v_graded, 2));
ELSE
DBMS_OUTPUT.PUT_LINE('   Average    : no scores yet');
END IF;
DBMS_OUTPUT.PUT_LINE('   Grades     : A=' || v_a || '  B=' || v_b || '  C=' || v_c || '  D=' || v_d || '  F=' || v_f);
END LOOP;
DBMS_OUTPUT.PUT_LINE('============================================');
IF v_total_graded > 0 THEN
DBMS_OUTPUT.PUT_LINE('TOTAL: ' || v_total_courses || ' courses, ' || v_total_graded || ' graded, average ' || ROUND(v_total_sum / v_total_graded, 2));
ELSE
DBMS_OUTPUT.PUT_LINE('TOTAL: ' || v_total_courses || ' courses, no scores yet');
END IF;
DBMS_OUTPUT.PUT_LINE(' ');
end;
/
set SERVEROUTPUT on;
BEGIN
    pr_course_report('Computer Science');
    pr_course_report(p_department => 'English');
    pr_course_report;
END;
/