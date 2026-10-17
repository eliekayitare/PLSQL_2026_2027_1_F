


-- =====================================================================
-- TASK A1: SQL Ranking Query
-- Students: IRIBAGIZA Benitha Laura | Id: 29594
-- Students: UMULISA RUGIRA Cynthia | Id: 29581
-- =====================================================================
SELECT 
s.first_name || ' ' || s.last_name AS full_name,
COUNT(e.score) AS number_of_graded_courses,
ROUND(AVG(e.score), 1) AS average_score,
MAX(e.score) AS highest_score,
RANK() OVER (ORDER BY AVG(e.score) DESC) AS rank_position
FROM 
STUDENTS s
JOIN 
ENROLLMENTS e ON s.student_id = e.student_id
WHERE 
e.score IS NOT NULL
GROUP BY 
s.student_id, s.first_name, s.last_name
HAVING 
AVG(e.score) >= 85
ORDER BY 
rank_position;


-- =====================================================================
-- TASK A2: PL/SQL FUNDAMENTALS
-- Students: IRIBAGIZA Benitha Laura | Id: 29594
-- Students: UMULISA RUGIRA Cynthia | Id: 29581
-- =====================================================================

SET SERVEROUTPUT ON;

DECLARE
v_course_code  COURSES.course_code%TYPE;
v_credits      COURSES.credits%TYPE;
v_max_students COURSES.max_students%TYPE;
v_enrolled     NUMBER := 0;
v_fill_rate    NUMBER := 0;
v_label        VARCHAR2(30);
       
v_low_count    NUMBER := 0;
v_mod_count    NUMBER := 0;
v_high_count   NUMBER := 0;
BEGIN
    
FOR i IN 101..115 LOOP
        
SELECT course_code, credits, max_students
INTO v_course_code, v_credits, v_max_students
FROM COURSES
WHERE course_id = i;

SELECT COUNT(*)
INTO v_enrolled
FROM ENROLLMENTS
WHERE course_id = i;

IF v_max_students > 0 THEN
v_fill_rate := ROUND((v_enrolled / v_max_students) * 100, 1);
ELSE
v_fill_rate := 0;
END IF;

v_label := CASE 
WHEN v_fill_rate < 20 THEN 'Low Demand'
WHEN v_fill_rate < 50 THEN 'Moderate Demand'
ELSE 'High Demand'
END;

IF v_label = 'Low Demand' THEN
v_low_count := v_low_count + 1;
ELSIF v_label = 'Moderate Demand' THEN
v_mod_count := v_mod_count + 1;
ELSE
v_high_count := v_high_count + 1;
END IF;

DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_code || 
                     ' | Credits: ' || v_credits || 
                     ' | Enrolled: ' || v_enrolled ||
                     ' | Fill Rate: ' || v_fill_rate || '%' || 
                     ' | Label: ' || v_label);
END LOOP;
DBMS_OUTPUT.PUT_LINE(CHR(10) || '--- Summary Counts ---');
DBMS_OUTPUT.PUT_LINE('Low Demand Courses: ' || v_low_count);
DBMS_OUTPUT.PUT_LINE('Moderate Demand Courses: ' || v_mod_count);
DBMS_OUTPUT.PUT_LINE('High Demand Courses: ' || v_high_count);
END;
/


-- =====================================================================
-- TASK B1: Using implicit cursors SQL%ROWCOUNT & SQL%FOUND
-- Students: IRIBAGIZA Benitha Laura | Id: 29594
-- Students: UMULISA RUGIRA Cynthia | Id: 29581
-- =====================================================================

SET SERVEROUTPUT ON;

BEGIN
    
UPDATE ENROLLMENTS
SET status = 'Completed'
WHERE score IS NOT NULL
AND course_id IN (
SELECT course_id 
FROM COURSES 
WHERE department = 'Mathematics'
);

IF SQL%FOUND THEN
DBMS_OUTPUT.PUT_LINE(SQL%ROWCOUNT || ' enrollments marked as Completed');
ELSE
DBMS_OUTPUT.PUT_LINE('No enrollments updated');
END IF;

ROLLBACK;
DBMS_OUTPUT.PUT_LINE('Changes rolled back');
END;
/

-- =====================================================================
-- TASK B2: Using implicit cursors SQL%NOTFOUND
-- Students: IRIBAGIZA Benitha Laura | Id: 29594
-- Students: UMULISA RUGIRA Cynthia | Id: 29581
-- =====================================================================


SET SERVEROUTPUT ON;

DECLARE
v_student_id ENROLLMENTS.student_id%TYPE := 1050;    
v_course_id  ENROLLMENTS.course_id%TYPE := 999; 
BEGIN
   
DELETE FROM ENROLLMENTS
WHERE student_id = v_student_id
AND course_id = v_course_id;

--SQL%NOTFOUND to check if anything was deleted
IF SQL%NOTFOUND THEN
DBMS_OUTPUT.PUT_LINE('No enrollment found for student ' || v_student_id || ' in course ' || v_course_id);
ELSE
DBMS_OUTPUT.PUT_LINE('Enrollment removed');
END IF;

ROLLBACK;
DBMS_OUTPUT.PUT_LINE('Changes rolled back');
END;
/

-- with course id=105
SET SERVEROUTPUT ON;

DECLARE
v_student_id ENROLLMENTS.student_id%TYPE := 1050;
v_course_id  ENROLLMENTS.course_id%TYPE := 105; 
BEGIN
   
DELETE FROM ENROLLMENTS
WHERE student_id = v_student_id
AND course_id = v_course_id;

--SQL%NOTFOUND to check if anything was deleted
IF SQL%NOTFOUND THEN
DBMS_OUTPUT.PUT_LINE('No enrollment found for student ' || v_student_id || ' in course ' || v_course_id);
ELSE
DBMS_OUTPUT.PUT_LINE('Enrollment removed');
END IF;

ROLLBACK;
DBMS_OUTPUT.PUT_LINE('Changes rolled back');
END;
/


-- =====================================================================
-- TASK C1: Using explicit cursors with OPEN-FETCH-CLOSE AND %ROWTYPE
-- Students: IRIBAGIZA Benitha Laura | Id: 29594
-- Students: UMULISA RUGIRA Cynthia | Id: 29581
-- =====================================================================


SET SERVEROUTPUT ON;

DECLARE
    
CURSOR c_students IS
SELECT student_id, first_name || ' ' || last_name AS full_name, email, gpa
FROM STUDENTS
WHERE enrollment_date = DATE '2024-09-01'
ORDER BY gpa DESC;

v_student_rec c_students%ROWTYPE;

v_count      NUMBER := 0;
v_total_gpa  NUMBER := 0;
v_avg_gpa    NUMBER := 0;
BEGIN
    
OPEN c_students;

LOOP
FETCH c_students INTO v_student_rec;
EXIT WHEN c_students%NOTFOUND;
        
v_count := v_count + 1;
v_total_gpa := v_total_gpa + NVL(v_student_rec.gpa, 0);

DBMS_OUTPUT.PUT_LINE(v_count || '. ' || v_student_rec.full_name || 
                             ' (' || v_student_rec.student_id || ') | ' || 
                             v_student_rec.email || ' | GPA ' || v_student_rec.gpa);
END LOOP;

CLOSE c_students;

IF v_count > 0 THEN
v_avg_gpa := ROUND(v_total_gpa / v_count, 2);
ELSE
v_avg_gpa := 0;
END IF;

DBMS_OUTPUT.PUT_LINE(CHR(10) || '--- Cohort Summary ---');
DBMS_OUTPUT.PUT_LINE('Total Students: ' || v_count);
DBMS_OUTPUT.PUT_LINE('Average GPA: ' || v_avg_gpa);

EXCEPTION
   
WHEN OTHERS THEN
IF c_students%ISOPEN THEN
CLOSE c_students;
END IF;
RAISE;
END;
/


-- =====================================================================
-- TASK C2: Using cursor attributes
-- Students: IRIBAGIZA Benitha Laura | Id: 29594
-- Students: UMULISA RUGIRA Cynthia | Id: 29581
-- =====================================================================

SET SERVEROUTPUT ON;

DECLARE

CURSOR c_emp IS
SELECT first_name, last_name, salary
FROM EMPLOYEES
ORDER BY salary DESC;

v_emp c_emp%ROWTYPE;
BEGIN
    
IF c_emp%ISOPEN THEN
DBMS_OUTPUT.PUT_LINE('Cursor state before opening: TRUE');
ELSE
DBMS_OUTPUT.PUT_LINE('Cursor state before opening: FALSE');
END IF;
  
OPEN c_emp;

IF c_emp%ISOPEN THEN
DBMS_OUTPUT.PUT_LINE('Cursor state after opening: TRUE');
ELSE
DBMS_OUTPUT.PUT_LINE('Cursor state after opening: FALSE');
END IF;

DBMS_OUTPUT.PUT_LINE(CHR(10) || '--- Top 5 Earners ---');

LOOP
FETCH c_emp INTO v_emp;
EXIT WHEN c_emp%ROWCOUNT > 5 OR c_emp%NOTFOUND;
DBMS_OUTPUT.PUT_LINE(c_emp%ROWCOUNT || '. ' || v_emp.first_name || ' ' || 
                             v_emp.last_name || ' | Salary: ' || v_emp.salary);
END LOOP;
DBMS_OUTPUT.PUT_LINE(CHR(10) || 'Value of %ROWCOUNT after loop: ' || c_emp%ROWCOUNT);

    
CLOSE c_emp;

IF c_emp%ISOPEN THEN
 DBMS_OUTPUT.PUT_LINE('Cursor state after closing: TRUE');
ELSE
DBMS_OUTPUT.PUT_LINE('Cursor state after closing: FALSE');
END IF;

EXCEPTION
    
WHEN OTHERS THEN
IF c_emp%ISOPEN THEN
CLOSE c_emp;
END IF;
RAISE;
END;
/


-- =====================================================================
-- TASK D1: Using cursor with parameters
-- Students: IRIBAGIZA Benitha Laura | Id: 29594
-- Students: UMULISA RUGIRA Cynthia | Id: 29581
-- =====================================================================


SET SERVEROUTPUT ON;

DECLARE
    
CURSOR c_roster (p_course_id COURSES.course_id%TYPE) IS
SELECT s.first_name || ' ' || s.last_name AS full_name, e.score, e.grade
FROM ENROLLMENTS e
JOIN STUDENTS s ON e.student_id = s.student_id
WHERE e.course_id = p_course_id
ORDER BY e.score DESC NULLS LAST;
    
v_course_name COURSES.course_name%TYPE;
    
v_total_students NUMBER;
v_graded_count   NUMBER;
v_total_score    NUMBER;
v_avg_score      NUMBER;
v_has_students   BOOLEAN;
BEGIN

FOR r_course_id IN (SELECT 101 AS id FROM DUAL UNION ALL SELECT 103 FROM DUAL UNION ALL SELECT 110 FROM DUAL) LOOP
        
BEGIN
SELECT course_name INTO v_course_name
FROM COURSES
WHERE course_id = r_course_id.id;

EXCEPTION
WHEN NO_DATA_FOUND THEN
v_course_name := 'Unknown Course';
END;

DBMS_OUTPUT.PUT_LINE(CHR(10) || '========================================');
DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name || ' (ID: ' || r_course_id.id || ')');
DBMS_OUTPUT.PUT_LINE('========================================');

v_total_students := 0;
v_graded_count   := 0;
v_total_score    := 0;
v_has_students   := false;
        
FOR r_student IN c_roster(r_course_id.id) LOOP
v_has_students := true;
v_total_students := v_total_students + 1;

IF r_student.score IS NOT NULL THEN
v_graded_count := v_graded_count + 1;
v_total_score := v_total_score + r_student.score;
                
DBMS_OUTPUT.PUT_LINE('- ' || r_student.full_name || 
                                     ' | Score: ' || r_student.score || 
                                     ' | Grade: ' || r_student.grade);
ELSE
DBMS_OUTPUT.PUT_LINE('- ' || r_student.full_name || 
                                     ' | Score: Not graded' || 
                                     ' | Grade: ' || NVL(r_student.grade, 'N/A'));
END IF;
END LOOP;

IF NOT v_has_students THEN
DBMS_OUTPUT.PUT_LINE('No students enrolled');
ELSE
            
IF v_graded_count > 0 THEN
v_avg_score := ROUND(v_total_score / v_graded_count, 1);
ELSE
v_avg_score := 0;
END IF;

DBMS_OUTPUT.PUT_LINE('----------------------------------------');
DBMS_OUTPUT.PUT_LINE('Total Students: ' || v_total_students);
DBMS_OUTPUT.PUT_LINE('Number Graded: ' || v_graded_count);
DBMS_OUTPUT.PUT_LINE('Average Graded Score: ' || v_avg_score);
END IF;
END LOOP;
END;
/


-- =====================================================================
-- TASK D2: Using nested cursore and two parameters for a cursor
-- Students: IRIBAGIZA Benitha Laura | Id: 29594
-- Students: UMULISA RUGIRA Cynthia | Id: 29581
-- =====================================================================


SET SERVEROUTPUT ON;

DECLARE
CURSOR c_dept IS 
SELECT department_name FROM DEPARTMENTS;

CURSOR c_emp (p_dept_name VARCHAR2, p_min NUMBER) IS
SELECT first_name, last_name, salary 
FROM EMPLOYEES
WHERE department = p_dept_name AND salary > p_min 
ORDER BY salary DESC;
        
v_avg NUMBER; 
v_count NUMBER; 
v_total_listed NUMBER := 0; 
v_has BOOLEAN;
BEGIN
FOR d IN c_dept LOOP
SELECT NVL(AVG(salary), 0), COUNT(*) 
INTO v_avg, v_count 
FROM EMPLOYEES 
WHERE department = d.department_name;
        
DBMS_OUTPUT.PUT_LINE('Department: ' || d.department_name || ' (Avg: ' || ROUND(v_avg, 2) || ')');
IF v_count = 0 THEN
DBMS_OUTPUT.PUT_LINE('  No staff in this department');
ELSE
v_has := FALSE;
FOR emp_rec IN c_emp(d.department_name, v_avg) LOOP
v_has := TRUE;
v_total_listed := v_total_listed + 1;
DBMS_OUTPUT.PUT_LINE('  - ' || emp_rec.first_name || ' ' || emp_rec.last_name || ' | Salary: ' || emp_rec.salary || ' | Above by: ' || (emp_rec.salary - v_avg));
END LOOP;
IF NOT v_has THEN 
DBMS_OUTPUT.PUT_LINE('  No staff earning above average'); 
END IF;
END IF;
DBMS_OUTPUT.PUT_LINE('--------------------------------------------------');
END LOOP;
DBMS_OUTPUT.PUT_LINE('Total employees listed across all departments: ' || v_total_listed);
END;
/


-- =====================================================================
-- TASK E: Using one cursor for three reorts - SYS_REFCURSOR
-- Students: IRIBAGIZA Benitha Laura | Id: 29594
-- Students: UMULISA RUGIRA Cynthia | Id: 29581
-- =====================================================================


SET SERVEROUTPUT ON;

DECLARE
v_cursor SYS_REFCURSOR;

v_report VARCHAR2(30) := 'HONOURS'; -- Change this to test other reports ('PROBATION', 'NEW_INTAKE', 'UNKNOWN')
    
v_student_id     STUDENTS.student_id%TYPE;
v_full_name      VARCHAR2(101);
v_gpa            STUDENTS.gpa%TYPE;
v_enroll_date    STUDENTS.enrollment_date%TYPE;
    
v_row_count      NUMBER := 0;
v_is_valid_report BOOLEAN := TRUE;
BEGIN
DBMS_OUTPUT.PUT_LINE('========================================');
DBMS_OUTPUT.PUT_LINE('Generating Report Type: ' || v_report);
DBMS_OUTPUT.PUT_LINE('========================================');

IF v_report = 'HONOURS' THEN
OPEN v_cursor FOR 
SELECT student_id, first_name || ' ' || last_name AS full_name, gpa, enrollment_date
FROM STUDENTS
WHERE gpa >= 3.7
ORDER BY gpa DESC;
            
ELSIF v_report = 'PROBATION' THEN
OPEN v_cursor FOR 
SELECT student_id, first_name || ' ' || last_name AS full_name, gpa, enrollment_date
FROM STUDENTS
WHERE gpa < 3.0
ORDER BY gpa ASC;
            
ELSIF v_report = 'NEW_INTAKE' THEN
OPEN v_cursor FOR 
SELECT student_id, first_name || ' ' || last_name AS full_name, gpa, enrollment_date
FROM STUDENTS
WHERE enrollment_date >= DATE '2024-09-01'
ORDER BY enrollment_date DESC;
            
ELSE
DBMS_OUTPUT.PUT_LINE('Unknown report type');
v_is_valid_report := FALSE;
END IF;

IF v_is_valid_report THEN
LOOP
FETCH v_cursor INTO v_student_id, v_full_name, v_gpa, v_enroll_date;
EXIT WHEN v_cursor%NOTFOUND;
v_row_count := v_row_count + 1;
            
DBMS_OUTPUT.PUT_LINE(v_row_count || '. ID: ' || v_student_id || ' | Name: ' || v_full_name || ' | GPA: ' || NVL(TO_CHAR(v_gpa), 'N/A') || ' | Enrolled: ' || TO_CHAR(v_enroll_date, 'YYYY-MM-DD'));
END LOOP;
DBMS_OUTPUT.PUT_LINE('----------------------------------------');
DBMS_OUTPUT.PUT_LINE('Total rows returned by %ROWCOUNT: ' || v_cursor%ROWCOUNT);
CLOSE v_cursor;
END IF;
DBMS_OUTPUT.PUT_LINE('========================================');
END;
/



-- =====================================================================
-- TASK F: Score curve for introduction to programming with C
-- Students: IRIBAGIZA Benitha Laura | Id: 29594
-- Students: UMULISA RUGIRA Cynthia | Id: 29581
-- =====================================================================



SET SERVEROUTPUT ON;

DECLARE
CURSOR c_curve IS
SELECT student_id, score, grade
FROM ENROLLMENTS
WHERE course_id = 101
AND score IS NOT NULL
AND score < 80
FOR UPDATE OF score, grade;
v_new_score NUMBER;
v_new_grade VARCHAR2(2);
v_count     NUMBER := 0;
BEGIN
DBMS_OUTPUT.PUT_LINE('========================================');
DBMS_OUTPUT.PUT_LINE('Applying Grade Curve for Course 101');
DBMS_OUTPUT.PUT_LINE('========================================');

FOR r_enroll IN c_curve LOOP
v_count := v_count + 1;

v_new_score := LEAST(r_enroll.score + 3, 100);
        
IF v_new_score >= 90 THEN
v_new_grade := 'A';
ELSIF v_new_score >= 80 THEN
v_new_grade := 'B';
ELSIF v_new_score >= 70 THEN
v_new_grade := 'C';
ELSIF v_new_score >= 60 THEN
v_new_grade := 'D';
ELSE
v_new_grade := 'F';
END IF;

UPDATE ENROLLMENTS
SET score = v_new_score,
grade = v_new_grade
WHERE CURRENT OF c_curve;
DBMS_OUTPUT.PUT_LINE('Student ' || r_enroll.student_id || ': ' || r_enroll.score || ' (' || r_enroll.grade || ') -> ' || v_new_score || ' (' || v_new_grade || ')');
    END LOOP;
DBMS_OUTPUT.PUT_LINE('----------------------------------------');
DBMS_OUTPUT.PUT_LINE('Total enrollments curved: ' || v_count);

ROLLBACK;
DBMS_OUTPUT.PUT_LINE('Changes rolled back');
END;
/


-- =====================================================================
-- TASK G: COURSE PERFORMANCE REPORT FOR COMPUTER SCIENCE
-- Students: IRIBAGIZA Benitha Laura | Id: 29594
-- Students: UMULISA RUGIRA Cynthia | Id: 29581
-- =====================================================================



SET SERVEROUTPUT ON;

DECLARE
CURSOR c_cs_courses IS
SELECT course_id, course_code, course_name, instructor, max_students
FROM COURSES WHERE department = 'Computer Science' ORDER BY course_code;
        
CURSOR c_enrollments (p_id NUMBER) IS
SELECT s.first_name || ' ' || s.last_name AS full_name, e.score
FROM ENROLLMENTS e JOIN STUDENTS s ON s.student_id = e.student_id
WHERE e.course_id = p_id;
        
v_course_count NUMBER := 0;
v_total_below NUMBER := 0;
v_highest_avg NUMBER := -1;
v_highest_course VARCHAR2(60) := 'None';
    
v_enrolled NUMBER; v_graded NUMBER; v_min NUMBER; v_max NUMBER; v_sum NUMBER; v_avg NUMBER; v_label VARCHAR2(30);
    
TYPE t_rec IS RECORD (full_name VARCHAR2(100), score NUMBER);
TYPE t_list IS TABLE OF t_rec;
v_students t_list;
BEGIN
DBMS_OUTPUT.PUT_LINE('========================================================');
DBMS_OUTPUT.PUT_LINE('     COMPUTER SCIENCE COURSE PERFORMANCE REPORT         ');
DBMS_OUTPUT.PUT_LINE('========================================================');
    
FOR c IN c_cs_courses LOOP
v_course_count := v_course_count + 1;
v_enrolled := 0; v_graded := 0; v_min := 999; v_max := -1; v_sum := 0;
v_students := t_list();
        
FOR en IN c_enrollments(c.course_id) LOOP
v_enrolled := v_enrolled + 1;
IF en.score IS NOT NULL THEN
v_graded := v_graded + 1;
v_sum := v_sum + en.score;
IF en.score < v_min THEN v_min := en.score; END IF;
IF en.score > v_max THEN v_max := en.score; END IF;
END IF;
v_students.EXTEND;
v_students(v_students.LAST).full_name := en.full_name;
v_students(v_students.LAST).score := en.score;
END LOOP;
        
IF v_graded = 0 THEN
v_avg := 0; v_min := 0; v_max := 0; v_label := 'No results yet';
ELSE
v_avg := ROUND(v_sum / v_graded, 2);
IF v_avg >= 85 THEN v_label := 'Strong';
ELSIF v_avg >= 75 THEN v_label := 'Satisfactory';
ELSE v_label := 'Needs Attention'; END IF;
            
IF v_avg > v_highest_avg THEN
v_highest_avg := v_avg;
v_highest_course := c.course_code || ' - ' || c.course_name;
END IF;
END IF;
        
DBMS_OUTPUT.PUT_LINE(CHR(10) || 'Course: ' || c.course_code || ' | ' || c.course_name);
DBMS_OUTPUT.PUT_LINE('Instructor: ' || NVL(c.instructor, 'TBD') || ' | Enrolled: ' || v_enrolled || '/' || c.max_students || ' | Graded: ' || v_graded);
DBMS_OUTPUT.PUT_LINE('Min: ' || v_min || ' | Max: ' || v_max || ' | Avg: ' || v_avg || ' | Label: ' || v_label);
DBMS_OUTPUT.PUT_LINE('Students below course average:');
        
DECLARE v_below_local NUMBER := 0; BEGIN
FOR i IN 1..v_students.COUNT LOOP
IF v_students(i).score IS NOT NULL AND v_students(i).score < v_avg THEN
DBMS_OUTPUT.PUT_LINE('  - ' || v_students(i).full_name || ' (' || v_students(i).score || ')');
v_below_local := v_below_local + 1;
v_total_below := v_total_below + 1;
END IF;
END LOOP;
IF v_below_local = 0 THEN DBMS_OUTPUT.PUT_LINE('  (None)'); END IF;
END;
DBMS_OUTPUT.PUT_LINE('--------------------------------------------------------');
END LOOP;
    
DBMS_OUTPUT.PUT_LINE(CHR(10) || '========================================================');
DBMS_OUTPUT.PUT_LINE('SUMMARY REPORT');
DBMS_OUTPUT.PUT_LINE('Total Courses Processed: ' || v_course_count);
DBMS_OUTPUT.PUT_LINE('Highest Avg Score Course: ' || v_highest_course || ' (' || v_highest_avg || ')');
DBMS_OUTPUT.PUT_LINE('Total Below-Average Students Found: ' || v_total_below);
DBMS_OUTPUT.PUT_LINE('========================================================');
END;
/