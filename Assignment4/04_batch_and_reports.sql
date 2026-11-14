SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 220
SET PAGESIZE 200

--Phase 3
---- ===========================================
---- PROCEDURE: pr_recalculate_all_gpas
---- Purpose : recalculates the GPA of every Active student who has at least
----           p_min_graded graded courses, and counts changed / unchanged GPAs
---- Params  : p_min_graded IN  NUMBER DEFAULT 1
----           p_changed    OUT NUMBER
----           p_unchanged  OUT NUMBER
---- Rules   : R7 (through pr_recalculate_gpa), R9
---- Author  : [Umuhire Kevine] | ID: [28877]
---- ===========================================
CREATE OR REPLACE PROCEDURE pr_recalculate_all_gpas (
p_min_graded IN  NUMBER DEFAULT 1,
p_changed    OUT NUMBER,
p_unchanged  OUT NUMBER) IS
v_graded NUMBER;
v_old students.gpa%TYPE;
v_new students.gpa%TYPE;
BEGIN
p_changed   := 0;
p_unchanged := 0;
FOR stu IN (SELECT student_id FROM students
WHERE status = 'Active'
ORDER BY student_id) LOOP
SELECT COUNT(score)
INTO v_graded
FROM enrollments
WHERE student_id = stu.student_id;
IF v_graded >= p_min_graded THEN
pr_recalculate_gpa(stu.student_id, v_old, v_new);
IF NVL(v_old, -1) = NVL(v_new, -1) THEN
p_unchanged := p_unchanged + 1;
ELSE
p_changed := p_changed + 1;
END IF;
END IF;
END LOOP;
END pr_recalculate_all_gpas;
/
--calling procedure once with default another time with p_min_graded => 3
variable v_changed number;
variable v_unchanged number;
exec pr_recalculate_all_gpas(p_changed=>:v_changed,p_unchanged=>:v_unchanged);
print v_changed v_unchanged;
ROLLBACK;
exec pr_recalculate_all_gpas(p_min_graded => 3,p_changed=>:v_changed,p_unchanged=>:v_unchanged);
print v_changed v_unchanged;
ROLLBACK;
---- ===========================================
---- PROCEDURE: pr_course_report
---- Purpose : prints, per course, instructor, seats left, number graded, average
----           score and grade distribution, then a department total line
---- Params  : p_department IN courses.department%TYPE DEFAULT NULL (NULL = all)
---- Rules   : R3 (fn_seats_left), R6 (fn_letter_grade), R9
---- Author  : [Umuhire Kevine] | ID: [28877]
---- ===========================================
CREATE OR REPLACE PROCEDURE pr_course_report (
  p_department IN courses.department%TYPE DEFAULT NULL) IS
  -- outer cursor: courses of the department
CURSOR c_courses IS
SELECT course_id, course_code, course_name, instructor
FROM courses
WHERE p_department IS NULL
OR department = p_department
ORDER BY course_code;
  -- inner cursor with a parameter: enrollments of one course
CURSOR c_enrolls (p_course_id courses.course_id%TYPE) IS
SELECT score
FROM enrollments
WHERE course_id = p_course_id;
r_course c_courses%ROWTYPE;
v_graded NUMBER;
v_sum NUMBER;
v_a NUMBER; v_b NUMBER; v_c NUMBER; v_d NUMBER; v_f NUMBER;
t_courses NUMBER := 0;
t_graded NUMBER := 0;
t_sum NUMBER := 0;
t_a NUMBER := 0; t_b NUMBER := 0; t_c NUMBER := 0; t_d NUMBER := 0; t_f NUMBER := 0;
BEGIN
DBMS_OUTPUT.PUT_LINE('===== COURSE REPORT: '
|| NVL(p_department, 'ALL DEPARTMENTS') || ' =====');
OPEN c_courses;
LOOP
FETCH c_courses INTO r_course;
EXIT WHEN c_courses%NOTFOUND;
t_courses := t_courses + 1;
v_graded := 0;  v_sum := 0;
v_a := 0; v_b := 0; v_c := 0; v_d := 0; v_f := 0;
FOR r_en IN c_enrolls(r_course.course_id) LOOP
IF r_en.score IS NOT NULL THEN
v_graded := v_graded + 1;
v_sum := v_sum + r_en.score;
CASE fn_letter_grade(r_en.score)
WHEN 'A' THEN v_a := v_a + 1;
WHEN 'B' THEN v_b := v_b + 1;
WHEN 'C' THEN v_c := v_c + 1;
WHEN 'D' THEN v_d := v_d + 1;
ELSE v_f := v_f + 1;
END CASE;
END IF;
END LOOP;
DBMS_OUTPUT.PUT_LINE(
RPAD(r_course.course_code || ' ' || r_course.course_name, 42)
|| ' | Instructor: ' || RPAD(NVL(r_course.instructor, '-'), 18)
|| ' | Seats left: ' || NVL(TO_CHAR(fn_seats_left(r_course.course_id)), '?')|| ' | Graded: '     || v_graded
|| ' | Avg: '        || CASE WHEN v_graded > 0 THEN TO_CHAR(ROUND(v_sum / v_graded, 2))
ELSE 'n/a' END|| ' | A=' || v_a || ' B=' || v_b || ' C=' || v_c || ' D=' || v_d || ' F=' || v_f);
t_graded := t_graded + v_graded;
t_sum    := t_sum + v_sum;
t_a := t_a + v_a; t_b := t_b + v_b; t_c := t_c + v_c;
t_d := t_d + v_d; t_f := t_f + v_f;
END LOOP;
CLOSE c_courses;
DBMS_OUTPUT.PUT_LINE('TOTAL (' || NVL(p_department, 'ALL DEPARTMENTS') || '): '
|| t_courses || ' courses | Graded: ' || t_graded|| ' | Avg: ' || CASE WHEN t_graded > 0
THEN TO_CHAR(ROUND(t_sum / t_graded, 2)) ELSE 'n/a' END
|| ' | A=' || t_a || ' B=' || t_b || ' C=' || t_c || ' D=' || t_d || ' F=' || t_f);
END pr_course_report;
/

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