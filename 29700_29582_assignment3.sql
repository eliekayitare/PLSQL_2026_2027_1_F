-- =====================================================================
-- TASK A1: SQL Ranking Query
-- Students: Nyakare Shania | Id: 29700
-- Students: Uwase Cynthia | Id: 29582
-- =====================================================================
SELECT 
    s.first_name || ' ' || s.last_name as full_name,
    COUNT(e.score) AS graded_courses_count,
    ROUND(AVG(e.score), 1) AS avg_score,
    MAX(e.score) AS highest_score,
    RANK() OVER (ORDER BY AVG(e.score) DESC) as rank_num
FROM STUDENTS s
JOIN ENROLLMENTS e ON s.student_id = e.student_id
WHERE e.score IS NOT NULL
GROUP BY s.student_id, s.first_name, s.last_name
HAVING AVG(e.score) >= 85
ORDER BY rank_num;
  
-- =====================================================================
-- TASK A2: PL/SQL Fundamentals 
-- Students: Nyakare Shania | Id: 29700
-- Students: Uwase Cynthia | Id: 29582
-- =====================================================================
SET SERVEROUTPUT ON;

DECLARE
    v_course_code COURSES.course_code%TYPE;
    v_credits COURSES.credits%TYPE;
    v_max_students COURSES.max_students%TYPE;
    v_enrolled NUMBER;
    v_fill_rate NUMBER(5,1);
    v_label VARCHAR2(20);
    
    v_low NUMBER := 0;
    v_mod NUMBER := 0;
    v_high NUMBER := 0;
BEGIN
    DBMS_OUTPUT.PUT_LINE('Course | Credits | Enrolled | Fill Rate | Demand');
    DBMS_OUTPUT.PUT_LINE('--------------------------------------------------');

    FOR i IN 101..115 LOOP
        BEGIN
            SELECT course_code, credits, max_students
            INTO v_course_code, v_credits, v_max_students
            FROM COURSES
            WHERE course_id = i;
            
            SELECT COUNT(*)
            INTO v_enrolled
            FROM ENROLLMENTS
            WHERE course_id = i;
            
            IF v_max_students >  0 THEN
                v_fill_rate := ROUND((v_enrolled / v_max_students) * 100, 1);
            ELSE
                v_fill_rate := 0;
            END IF;
            
            CASE
                WHEN v_fill_rate < 20 THEN 
                    v_label := 'Low Demand';
                    v_low := v_low + 1;
                WHEN v_fill_rate < 50 THEN 
                    v_label := 'Moderate Demand';
                    v_mod := v_mod + 1;
                ELSE 
                    v_label := 'High Demand';
                    v_high := v_high + 1;
            END CASE;
            
            DBMS_OUTPUT.PUT_LINE(v_course_code || ' | ' || v_credits || ' | ' || v_enrolled || ' | ' || v_fill_rate || '% | ' || v_label);
            
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                NULL;
        END;
    END LOOP;
    
    DBMS_OUTPUT.PUT_LINE('--------------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Low Demand Count: ' || v_low);
    DBMS_OUTPUT.PUT_LINE('Moderate Demand Count: ' || v_mod);
    DBMS_OUTPUT.PUT_LINE('High Demand Count: ' || v_high);
END;
/

-- =====================================================================
-- TASK B1: Implicit Cursors - SQL%ROWCOUNT and SQL%FOUND
-- Students: Nyakare Shania | Id: 29700
-- Students: Uwase Cynthia | Id: 29582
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
        DBMS_OUTPUT.PUT_LINE(SQL%ROWCOUNT || ' enrollment(s) marked as Completed');
    ELSE
        DBMS_OUTPUT.PUT_LINE('No enrollments updated');
    END IF;
    
    ROLLBACK;
    DBMS_OUTPUT.PUT_LINE('Changes rolled back');
END;
/

-- =====================================================================
-- TASK B2: Implicit Cursors - SQL%NOTFOUND
-- Students: Nyakare Shania | Id: 29700
-- Students: Uwase Cynthia | Id: 29582
-- =====================================================================
SET SERVEROUTPUT ON;

DECLARE
    v_student_id NUMBER := 1050;
    v_course_id NUMBER := 999;
BEGIN
    DELETE FROM ENROLLMENTS
    WHERE student_id = v_student_id AND course_id = v_course_id;
    
    IF SQL%NOTFOUND THEN
        DBMS_OUTPUT.PUT_LINE('No enrollment found for student ' || v_student_id || ' in course ' || v_course_id);
    ELSE
        DBMS_OUTPUT.PUT_LINE('Enrollment removed');
    END IF;
    ROLLBACK;
END;
/

DECLARE
    v_student_id NUMBER := 1050;
    v_course_id NUMBER := 105;
BEGIN
    DELETE FROM ENROLLMENTS
    WHERE student_id = v_student_id AND course_id = v_course_id;
    
    IF SQL%NOTFOUND THEN
        DBMS_OUTPUT.PUT_LINE('No enrollment found for student ' || v_student_id || ' in course ' || v_course_id);
    ELSE
        DBMS_OUTPUT.PUT_LINE('Enrollment removed');
    END IF;
    ROLLBACK;
END;
/
-- =====================================================================
-- TASK C1: Explicit Cursor with OPEN-FETCH-CLOSE and %ROWTYPE
-- Students: Nyakare Shania | Id: 29700
-- Students: Uwase Cynthia | Id: 29582
-- =====================================================================
SET SERVEROUTPUT ON;

DECLARE
    CURSOR c_cohort IS
        SELECT student_id, first_name || ' ' || last_name AS full_name, email, gpa
        FROM STUDENTS
        WHERE enrollment_date = DATE '2024-09-01'
        ORDER BY gpa DESC;
        
    v_student c_cohort%ROWTYPE;
    v_count NUMBER := 0;
    v_total_gpa NUMBER := 0;
    v_avg_gpa NUMBER;
BEGIN
    OPEN c_cohort;
    LOOP
        FETCH c_cohort INTO v_student;
        EXIT WHEN c_cohort%NOTFOUND;
        
        v_count := v_count + 1;
        v_total_gpa := v_total_gpa + NVL(v_student.gpa, 0);
        
        DBMS_OUTPUT.PUT_LINE(v_count || '. ' || v_student.full_name || ' (' || v_student.student_id || ') | ' || v_student.email || ' | GPA ' || v_student.gpa);
    END LOOP;
    CLOSE c_cohort;
    
    DBMS_OUTPUT.PUT_LINE(CHR(10) || 'Total Students: ' || v_count);
    IF v_count > 0 THEN
        v_avg_gpa := ROUND(v_total_gpa / v_count, 2);
    ELSE
        v_avg_gpa := 0;
    END IF;
    DBMS_OUTPUT.PUT_LINE('Cohort Average GPA: ' || v_avg_gpa);
END;
/

-- =====================================================================
-- TASK C2: Cursor Attributes (%ISOPEN, %ROWCOUNT)
-- Students: Nyakare Shania | Id: 29700
-- Students: Uwase Cynthia | Id: 29582
-- =====================================================================
SET SERVEROUTPUT ON;

DECLARE
    CURSOR c_emp IS
        SELECT employee_id, first_name, last_name, salary
        FROM EMPLOYEES
        ORDER BY salary DESC;
        
    v_emp c_emp%ROWTYPE;
BEGIN
    IF c_emp%ISOPEN THEN 
        DBMS_OUTPUT.PUT_LINE('Cursor is OPEN');
    ELSE 
        DBMS_OUTPUT.PUT_LINE('Cursor is CLOSED'); 
    END IF;
    
    OPEN c_emp;
    
    IF c_emp%ISOPEN THEN 
        DBMS_OUTPUT.PUT_LINE('Cursor is OPEN');
    ELSE 
        DBMS_OUTPUT.PUT_LINE('Cursor is CLOSED'); 
    END IF;
    
    DBMS_OUTPUT.PUT_LINE(CHR(10) || 'Top 5 Earners:');
    LOOP
        FETCH c_emp INTO v_emp;
        EXIT WHEN c_emp%NOTFOUND OR c_emp%ROWCOUNT > 5;
        DBMS_OUTPUT.PUT_LINE(c_emp%ROWCOUNT || '. ' || v_emp.first_name || ' ' || v_emp.last_name || ' - Salary: ' || v_emp.salary);
    END LOOP;
    
    DBMS_OUTPUT.PUT_LINE(CHR(10) || 'Value of %ROWCOUNT after loop: ' || c_emp%ROWCOUNT);
    CLOSE c_emp;
    
    IF c_emp%ISOPEN THEN 
        DBMS_OUTPUT.PUT_LINE('Cursor is OPEN');
    ELSE 
        DBMS_OUTPUT.PUT_LINE('Cursor is CLOSED'); 
    END IF;
END;
/

-- =====================================================================
-- TASK D1: Course Roster with Parameterized Cursor
-- Students: Nyakare Shania | Id: 29700
-- Students: Uwase Cynthia | Id: 29582
-- =====================================================================
SET SERVEROUTPUT ON;

DECLARE
    CURSOR c_roster (p_course_id NUMBER) IS
        SELECT s.first_name || ' ' || s.last_name AS full_name, e.score, e.grade
        FROM ENROLLMENTS e
        JOIN STUDENTS s ON e.student_id = s.student_id
        WHERE e.course_id = p_course_id
        ORDER BY e.score DESC NULLS LAST;
        
    v_course_name COURSES.course_name%TYPE;
    v_total NUMBER;
    v_graded NUMBER;
    v_sum NUMBER;
    v_avg NUMBER;
    v_has_students BOOLEAN;
    
    TYPE t_list IS TABLE OF NUMBER;
    v_courses t_list := t_list(101, 103, 110);
BEGIN
    FOR i IN 1..v_courses.COUNT LOOP
        BEGIN
            SELECT course_name INTO v_course_name FROM COURSES WHERE course_id = v_courses(i);
        EXCEPTION WHEN NO_DATA_FOUND THEN v_course_name := 'Unknown'; END;
        
        DBMS_OUTPUT.PUT_LINE('----------------------------------------');
        DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name || ' (ID: ' || v_courses(i) || ')');
        DBMS_OUTPUT.PUT_LINE('----------------------------------------');
        
        v_total := 0; v_graded := 0; v_sum := 0; v_has_students := FALSE;
        
        FOR r IN c_roster(v_courses(i)) LOOP
            v_has_students := TRUE;
            v_total := v_total + 1;
            IF r.score IS NOT NULL THEN
                v_graded := v_graded + 1;
                v_sum := v_sum + r.score;
                DBMS_OUTPUT.PUT_LINE('- ' || r.full_name || ' | Score: ' || r.score || ' | Grade: ' || r.grade);
            ELSE
                DBMS_OUTPUT.PUT_LINE('- ' || r.full_name || ' | Score: Not graded | Grade: -');
            END IF;
        END LOOP;
        
        IF NOT v_has_students THEN
            DBMS_OUTPUT.PUT_LINE('No students enrolled');
        ELSE
            IF v_graded > 0 THEN
                v_avg := ROUND(v_sum / v_graded, 2);
            ELSE
                v_avg := 0;
            END IF;
            DBMS_OUTPUT.PUT_LINE('Total: ' || v_total || ' | Graded: ' || v_graded || ' | Avg: ' || v_avg);
        END IF;
        DBMS_OUTPUT.PUT_LINE(CHR(10));
    END LOOP;
END;
/


-- =====================================================================
-- TASK D2: Staff Above Their Department Average
-- Students: Nyakare Shania | Id: 29700
-- Students: Uwase Cynthia | Id: 29582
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
-- TASK E1: One Cursor, Three Reports
-- Students: Nyakare Shania | Id: 29700
-- Students: Uwase Cynthia | Id: 29582
-- =====================================================================
SET SERVEROUTPUT ON;

DECLARE
    v_rc SYS_REFCURSOR;
    v_report VARCHAR2(30) := 'HONOURS';
    
    v_id STUDENTS.student_id%TYPE;
    v_name VARCHAR2(100);
    v_gpa STUDENTS.gpa%TYPE;
    v_date STUDENTS.enrollment_date%TYPE;
BEGIN
    DBMS_OUTPUT.PUT_LINE('Report Type: ' || v_report);
    DBMS_OUTPUT.PUT_LINE('--------------------------------------------------');
    
    IF v_report = 'HONOURS' THEN
        OPEN v_rc FOR SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date FROM STUDENTS WHERE gpa >= 3.7 ORDER BY gpa DESC;
    ELSIF v_report = 'PROBATION' THEN
        OPEN v_rc FOR SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date FROM STUDENTS WHERE gpa < 3.0 ORDER BY gpa ASC;
    ELSIF v_report = 'NEW_INTAKE' THEN
        OPEN v_rc FOR SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date FROM STUDENTS WHERE enrollment_date >= DATE '2024-09-01' ORDER BY enrollment_date DESC;
    ELSE
        DBMS_OUTPUT.PUT_LINE('Unknown report type');
        RETURN;
    END IF;
    
    LOOP
        FETCH v_rc INTO v_id, v_name, v_gpa, v_date;
        EXIT WHEN v_rc%NOTFOUND;
        DBMS_OUTPUT.PUT_LINE(v_id || ' | ' || v_name || ' | GPA: ' || v_gpa || ' | Date: ' || TO_CHAR(v_date, 'YYYY-MM-DD'));
    END LOOP;
    
    DBMS_OUTPUT.PUT_LINE('--------------------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Total rows fetched (%ROWCOUNT): ' || v_rc%ROWCOUNT);
    CLOSE v_rc;
END;
/

-- =====================================================================
-- TASK F1: Score Curve for Introduction to Programming
-- Students: Nyakare Shania | Id: 29700
-- Students: Uwase Cynthia | Id: 29582
-- =====================================================================
SET SERVEROUTPUT ON;

DECLARE
    CURSOR c_curve IS
        SELECT student_id, score, grade
        FROM ENROLLMENTS
        WHERE course_id = 101 AND score IS NOT NULL AND score < 80
        FOR UPDATE OF score, grade;
        
    v_new_score NUMBER(5,2);
    v_new_grade VARCHAR2(2);
    v_count NUMBER := 0;
BEGIN
    FOR r IN c_curve LOOP
        v_new_score := LEAST(r.score + 3, 100);
        
        IF v_new_score >= 90 THEN v_new_grade := 'A';
        ELSIF v_new_score >= 80 THEN v_new_grade := 'B';
        ELSIF v_new_score >= 70 THEN v_new_grade := 'C';
        ELSIF v_new_score >= 60 THEN v_new_grade := 'D';
        ELSE v_new_grade := 'F';
        END IF;
        
        UPDATE ENROLLMENTS SET score = v_new_score, grade = v_new_grade WHERE CURRENT OF c_curve;
        v_count := v_count + 1;
        DBMS_OUTPUT.PUT_LINE('Student ' || r.student_id || ': ' || r.score || ' (' || r.grade || ') -> ' || v_new_score || ' (' || v_new_grade || ')');
    END LOOP;
    
    DBMS_OUTPUT.PUT_LINE(CHR(10) || 'Total enrollments curved: ' || v_count);
    ROLLBACK;
    DBMS_OUTPUT.PUT_LINE('Changes rolled back.');
END;
/

-- =====================================================================
-- TASK G1: Computer Science Course Performance Report
-- Students: Nyakare Shania | Id: 29700
-- Students: Uwase Cynthia | Id: 29582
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