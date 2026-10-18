SET SERVEROUTPUT ON SIZE UNLIMITED

-- ===========================================
-- TASK A1: Plain SQL - top students by average score
-- Student: Mpole Qketzia, Kamikazi Carmen Mignonne | ID: 29027, 28848
-- ===========================================
-- Approach: join STUDENTS to ENROLLMENTS, keep graded rows only (score IS NOT NULL),
-- group per student, filter groups with HAVING (average >= 85), and rank with the
-- RANK() analytic function. RANK() is evaluated after GROUP BY/HAVING, so it only
-- ranks the students that survive the filter. The rank uses the average rounded to
-- 1 decimal, i.e. the same value that is displayed, so equal displayed averages get
-- equal ranks (ties share a rank and the next rank is skipped).
SELECT s.first_name || ' ' || s.last_name          AS full_name,
       COUNT(e.score)                              AS graded_courses,
       ROUND(AVG(e.score), 1)                      AS avg_score,
       MAX(e.score)                                AS highest_score,
       RANK() OVER (ORDER BY ROUND(AVG(e.score), 1) DESC) AS rank_position
FROM   students s
JOIN   enrollments e ON e.student_id = s.student_id
WHERE  e.score IS NOT NULL
GROUP  BY s.student_id, s.first_name, s.last_name
HAVING AVG(e.score) >= 85
ORDER  BY rank_position, full_name;

-- ===========================================
-- TASK A2: PL/SQL fundamentals - numeric FOR loop, SELECT INTO, %TYPE, CASE, IF
-- Student: Mpole Qketzia, Kamikazi Carmen Mignonne | ID: 29027, 28848
-- ===========================================
-- Approach: a numeric FOR loop walks course_id 101..115. Each iteration runs two
-- single-row SELECT ... INTO statements (course details, then enrollment count),
-- computes the fill rate, labels it with a CASE and counts the labels with IF.
-- No explicit cursors and no cursor FOR loops are used (Chapter 2 technique).
DECLARE
  v_course_code  courses.course_code%TYPE;     
  v_credits      courses.credits%TYPE;         
  v_max_students courses.max_students%TYPE;   
  v_enrolled     PLS_INTEGER;                
  v_fill_rate    NUMBER;                     
  v_label        VARCHAR2(20);                
  v_low          PLS_INTEGER := 0;            
  v_moderate     PLS_INTEGER := 0;             
  v_high         PLS_INTEGER := 0;             
BEGIN
  FOR i IN 101 .. 115 LOOP
    SELECT course_code, credits, max_students
    INTO   v_course_code, v_credits, v_max_students
    FROM   courses
    WHERE  course_id = i;

  
    SELECT COUNT(*)
    INTO   v_enrolled
    FROM   enrollments
    WHERE  course_id = i;

    IF v_max_students > 0 THEN
      v_fill_rate := v_enrolled / v_max_students * 100;
    ELSE
      v_fill_rate := 0;
    END IF;

    v_label := CASE
                 WHEN v_fill_rate < 20 THEN 'Low Demand'
                 WHEN v_fill_rate < 50 THEN 'Moderate Demand'
                 ELSE 'High Demand'
               END;

  
    IF v_label = 'Low Demand' THEN
      v_low := v_low + 1;
    ELSIF v_label = 'Moderate Demand' THEN
      v_moderate := v_moderate + 1;
    ELSE
      v_high := v_high + 1;
    END IF;

    DBMS_OUTPUT.PUT_LINE(RPAD(v_course_code, 8) || '| credits: ' || v_credits ||
                         ' | enrolled: ' || LPAD(v_enrolled, 2) ||
                         ' | fill rate: ' || LPAD(TO_CHAR(ROUND(v_fill_rate, 1), 'FM990.0'), 5) || '%' ||
                         ' | ' || v_label);
  END LOOP;

  DBMS_OUTPUT.PUT_LINE('-------------------------------------------');
  DBMS_OUTPUT.PUT_LINE('Low Demand courses      : ' || v_low);
  DBMS_OUTPUT.PUT_LINE('Moderate Demand courses : ' || v_moderate);
  DBMS_OUTPUT.PUT_LINE('High Demand courses     : ' || v_high);
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    DBMS_OUTPUT.PUT_LINE('A course_id between 101 and 115 does not exist in COURSES.');
END;
/

-- ===========================================
-- TASK B1: Implicit cursor - SQL%FOUND and SQL%ROWCOUNT
-- Student: Mpole Qketzia, Kamikazi Carmen Mignonne | ID: 29027, 28848
-- ===========================================
-- Approach: one UPDATE marks every graded enrollment of a Mathematics course as
-- 'Completed'. The Mathematics courses come from a subquery on COURSES.department,
-- so no course IDs are typed. The implicit cursor attributes are read immediately
-- after the UPDATE, before any other SQL statement can overwrite them.
-- The block ends with ROLLBACK so the lab data is unchanged for later tasks.
-- COMMIT would have made the status change permanent and visible to other sessions.
BEGIN
  UPDATE enrollments
  SET    status = 'Completed'
  WHERE  score IS NOT NULL
  AND    course_id IN (SELECT course_id
                       FROM   courses
                       WHERE  department = 'Mathematics');

  IF SQL%FOUND THEN                      
    DBMS_OUTPUT.PUT_LINE(SQL%ROWCOUNT || ' enrollment(s) marked as Completed');
  ELSE
    DBMS_OUTPUT.PUT_LINE('No enrollments updated');
  END IF;

  ROLLBACK;                               
  DBMS_OUTPUT.PUT_LINE('Changes rolled back');
END;
/

-- ===========================================
-- TASK B2 (Run 1: student 1050, course 999): Implicit cursor - SQL%NOTFOUND
-- Student: Mpole Qketzia, Kamikazi Carmen Mignonne | ID: 29027, 28848
-- ===========================================
-- Approach: the DELETE targets one enrollment identified by student and course.
-- Right after it, SQL%NOTFOUND is TRUE when no row matched, so we report that;
-- otherwise the enrollment was removed. ROLLBACK restores the row (a COMMIT would
-- have made the deletion permanent).
-- Why SQL%ISOPEN is always FALSE: Oracle opens the implicit (SQL) cursor, executes
-- the statement and closes the cursor automatically before control returns to our
-- code, so by the time we can test SQL%ISOPEN the cursor is already closed.
DECLARE
  v_student_id enrollments.student_id%TYPE := 1050;
  v_course_id  enrollments.course_id%TYPE  := 999;
BEGIN
  DELETE FROM enrollments
  WHERE  student_id = v_student_id
  AND    course_id  = v_course_id;

  IF SQL%NOTFOUND THEN                    
    DBMS_OUTPUT.PUT_LINE('No enrollment found for student ' || v_student_id ||
                         ' in course ' || v_course_id);
  ELSE
    DBMS_OUTPUT.PUT_LINE('Enrollment removed');
  END IF;

  ROLLBACK;                               
END;
/

-- ===========================================
-- TASK B2 (Run 2: student 1050, course 105): Implicit cursor - SQL%NOTFOUND
-- Student: Mpole Qketzia, Kamikazi Carmen Mignonne | ID: 29027, 28848
-- ===========================================
-- Same block as Run 1 with different input values. Student 1050 IS enrolled in
-- course 105, so the DELETE removes one row and SQL%NOTFOUND is FALSE.
-- ROLLBACK then puts the row back (COMMIT would have deleted it for good).
-- SQL%ISOPEN is always FALSE because Oracle closes the implicit cursor itself as
-- soon as the statement finishes; the programmer can never hold it open.
DECLARE
  v_student_id enrollments.student_id%TYPE := 1050;
  v_course_id  enrollments.course_id%TYPE  := 105;
BEGIN
  DELETE FROM enrollments
  WHERE  student_id = v_student_id
  AND    course_id  = v_course_id;

  IF SQL%NOTFOUND THEN
    DBMS_OUTPUT.PUT_LINE('No enrollment found for student ' || v_student_id ||
                         ' in course ' || v_course_id);
  ELSE
    DBMS_OUTPUT.PUT_LINE('Enrollment removed');
  END IF;

  ROLLBACK;
END;
/

-- ===========================================
-- TASK C1: Explicit Cursor with OPEN-FETCH-CLOSE
-- Student: Mpole Qketzia, Kamikazi Carmen Mignonne | ID: 29027, 28848
-- ===========================================
-- Approach: an explicit cursor returns the 2024-09-01 cohort ordered by GPA (best
-- first; student_id breaks ties so the order is repeatable). One record variable
-- declared with c_cohort%ROWTYPE receives every fetched row. The loop is a basic
-- LOOP with FETCH and EXIT WHEN %NOTFOUND. The count and GPA sum are accumulated
-- inside the loop, so the average is calculated without AVG.
DECLARE
  CURSOR c_cohort IS
    SELECT student_id,
           first_name || ' ' || last_name AS full_name,
           email,
           gpa
    FROM   students
    WHERE  enrollment_date = DATE '2024-09-01'
    ORDER  BY gpa DESC, student_id;

  v_student  c_cohort%ROWTYPE;            
  v_count    PLS_INTEGER := 0;            
  v_gpa_sum  NUMBER      := 0;           
BEGIN
  OPEN c_cohort;
  LOOP
    FETCH c_cohort INTO v_student;
    EXIT WHEN c_cohort%NOTFOUND;          

    v_count   := v_count + 1;
    v_gpa_sum := v_gpa_sum + v_student.gpa;

    DBMS_OUTPUT.PUT_LINE(v_count || '. ' || v_student.full_name ||
                         ' (' || v_student.student_id || ') | ' || v_student.email ||
                         ' | GPA ' || TO_CHAR(v_student.gpa, 'FM0.0'));
  END LOOP;
  CLOSE c_cohort;

  DBMS_OUTPUT.PUT_LINE('-------------------------------------------');
  DBMS_OUTPUT.PUT_LINE('Total students: ' || v_count);
  IF v_count > 0 THEN
    DBMS_OUTPUT.PUT_LINE('Average GPA   : ' || TO_CHAR(ROUND(v_gpa_sum / v_count, 2), 'FM0.00'));
  ELSE
    DBMS_OUTPUT.PUT_LINE('Average GPA   : n/a (no students in this cohort)');
  END IF;
EXCEPTION
  WHEN OTHERS THEN
  
    IF c_cohort%ISOPEN THEN
      CLOSE c_cohort;
    END IF;
    DBMS_OUTPUT.PUT_LINE('Error in C1: ' || SQLERRM);
END;
/

-- ===========================================
-- TASK C2: Cursor attributes - %ISOPEN and %ROWCOUNT
-- Student: Mpole Qketzia, Kamikazi Carmen Mignonne | ID: 29027, 28848
-- ===========================================
-- Approach: a cursor over EMPLOYEES ordered by salary (highest first). %ISOPEN is
-- printed before OPEN, after OPEN and after CLOSE. Inside the loop %ROWCOUNT (rows
-- fetched so far) numbers each line and ends the loop after the 5th row, so no
-- separate counter variable is needed.
-- Why %ROWCOUNT after the loop is not the number of employees in the table: it only
-- counts the rows FETCHed so far. We stopped fetching after 5 rows, so it shows 5
-- even though the cursor could have returned every employee.
DECLARE
  CURSOR c_top_earners IS
    SELECT employee_id,
           first_name || ' ' || last_name AS full_name,
           job_title,
           salary
    FROM   employees
    ORDER  BY salary DESC, employee_id;

  v_emp c_top_earners%ROWTYPE;
BEGIN
  
  IF c_top_earners%ISOPEN THEN
    DBMS_OUTPUT.PUT_LINE('State before OPEN : OPEN');
  ELSE
    DBMS_OUTPUT.PUT_LINE('State before OPEN : CLOSED');
  END IF;

  OPEN c_top_earners;

 
  IF c_top_earners%ISOPEN THEN
    DBMS_OUTPUT.PUT_LINE('State after OPEN  : OPEN');
  ELSE
    DBMS_OUTPUT.PUT_LINE('State after OPEN  : CLOSED');
  END IF;

  LOOP
    FETCH c_top_earners INTO v_emp;
    EXIT WHEN c_top_earners%NOTFOUND;     

    DBMS_OUTPUT.PUT_LINE(c_top_earners%ROWCOUNT || '. ' || v_emp.full_name ||
                         ' (' || v_emp.job_title || ') - salary ' ||
                         TO_CHAR(v_emp.salary, 'FM999,990.00'));

    EXIT WHEN c_top_earners%ROWCOUNT >= 5;  
  END LOOP;

  DBMS_OUTPUT.PUT_LINE('%ROWCOUNT after the loop: ' || c_top_earners%ROWCOUNT);

  CLOSE c_top_earners;

  -- State 3: after CLOSE the cursor is closed again.
  IF c_top_earners%ISOPEN THEN
    DBMS_OUTPUT.PUT_LINE('State after CLOSE : OPEN');
  ELSE
    DBMS_OUTPUT.PUT_LINE('State after CLOSE : CLOSED');
  END IF;
EXCEPTION
  WHEN OTHERS THEN
    IF c_top_earners%ISOPEN THEN
      CLOSE c_top_earners;
    END IF;
    DBMS_OUTPUT.PUT_LINE('Error in C2: ' || SQLERRM);
END;
/

-- ===========================================
-- TASK D1: Cursor FOR loop with a parameter - course rosters
-- Student: Mpole Qketzia, Kamikazi Carmen Mignonne | ID: 29027, 28848
-- ===========================================
-- Approach: one cursor with the parameter p_course_id returns the students of a
-- course, best score first and ungraded rows last (NULLS LAST). A small local
-- procedure runs a cursor FOR loop over that cursor and is called for courses
-- 101, 103 and 110, so the printing logic is written only once. Counts and the
-- sum of graded scores are accumulated inside the loop.
DECLARE
  CURSOR c_roster (p_course_id courses.course_id%TYPE) IS
    SELECT s.first_name || ' ' || s.last_name AS full_name,
           e.score,
           e.grade
    FROM   enrollments e
    JOIN   students s ON s.student_id = e.student_id
    WHERE  e.course_id = p_course_id
    ORDER  BY e.score DESC NULLS LAST, s.last_name, s.first_name;

  PROCEDURE print_roster (p_id courses.course_id%TYPE) IS
    v_course_name courses.course_name%TYPE;
    v_total       PLS_INTEGER := 0;       
    v_graded      PLS_INTEGER := 0;       
    v_score_sum   NUMBER      := 0;      
  BEGIN
    SELECT course_name INTO v_course_name
    FROM   courses
    WHERE  course_id = p_id;              

    DBMS_OUTPUT.PUT_LINE('=== Course ' || p_id || ': ' || v_course_name || ' ===');

    FOR r IN c_roster(p_id) LOOP          
      v_total := v_total + 1;
      IF r.score IS NULL THEN
        DBMS_OUTPUT.PUT_LINE('  ' || RPAD(r.full_name, 20) || ' Not graded');
      ELSE
        v_graded    := v_graded + 1;
        v_score_sum := v_score_sum + r.score;
        DBMS_OUTPUT.PUT_LINE('  ' || RPAD(r.full_name, 20) || ' ' ||
                             LPAD(TO_CHAR(r.score, 'FM990.0'), 5) || '  (' || r.grade || ')');
      END IF;
    END LOOP;

    IF v_total = 0 THEN
      DBMS_OUTPUT.PUT_LINE('  No students enrolled');
    ELSE
      DBMS_OUTPUT.PUT_LINE('  Students: ' || v_total || ' | Graded: ' || v_graded ||
                           ' | Average of graded scores: ' ||
                           CASE WHEN v_graded > 0
                                THEN TO_CHAR(ROUND(v_score_sum / v_graded, 2), 'FM990.00')
                                ELSE 'n/a'
                           END);
    END IF;
    DBMS_OUTPUT.PUT_LINE(' ');
  END print_roster;
BEGIN
  print_roster(101);
  print_roster(103);
  print_roster(110);
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    DBMS_OUTPUT.PUT_LINE('Course not found in COURSES.');
END;
/

-- ===========================================
-- TASK D2: Nested cursors with parameters - staff above department average
-- Student: Mpole Qketzia, Kamikazi Carmen Mignonne | ID: 29027, 28848
-- ===========================================
-- Approach: the outer cursor FOR loop walks DEPARTMENTS. For each department we
-- calculate the average salary (and head count) from EMPLOYEES, then run the
-- two-parameter cursor c_above (p_department, p_min_salary) in a cursor FOR loop,
-- passing the department average as p_min_salary. Departments without staff print
-- a message instead. The total of listed employees is accumulated across loops.
-- v_avg_salary is a plain NUMBER (not employees.salary%TYPE) on purpose: the column
-- is NUMBER(10,2) and a %TYPE variable would round the average to 2 decimals before
-- the comparison.
DECLARE
  CURSOR c_dept IS
    SELECT department_id, department_name
    FROM   departments
    ORDER  BY department_id;

  CURSOR c_above (p_department employees.department%TYPE,
                  p_min_salary employees.salary%TYPE) IS
    SELECT first_name || ' ' || last_name AS full_name,
           salary
    FROM   employees
    WHERE  department = p_department
    AND    salary > p_min_salary
    ORDER  BY salary DESC, employee_id;

  v_staff_count PLS_INTEGER;              
  v_avg_salary  NUMBER;                  
  v_listed      PLS_INTEGER;             
  v_total       PLS_INTEGER := 0;         
BEGIN
  FOR d IN c_dept LOOP
    SELECT COUNT(*), AVG(salary)
    INTO   v_staff_count, v_avg_salary
    FROM   employees
    WHERE  department = d.department_name;

    DBMS_OUTPUT.PUT_LINE('=== ' || d.department_name || ' ===');

    IF v_staff_count = 0 THEN
      DBMS_OUTPUT.PUT_LINE('  No staff in this department');
    ELSE
      DBMS_OUTPUT.PUT_LINE('  Average salary: ' || TO_CHAR(v_avg_salary, 'FM999,990.00') ||
                           ' (' || v_staff_count || ' staff)');
      v_listed := 0;
      FOR e IN c_above(d.department_name, v_avg_salary) LOOP
        v_listed := v_listed + 1;
        v_total  := v_total + 1;
        DBMS_OUTPUT.PUT_LINE('  ' || RPAD(e.full_name, 18) ||
                             ' salary ' || LPAD(TO_CHAR(e.salary, 'FM999,990.00'), 10) ||
                             ' | above average by ' ||
                             TO_CHAR(e.salary - v_avg_salary, 'FM999,990.00'));
      END LOOP;
      IF v_listed = 0 THEN
        DBMS_OUTPUT.PUT_LINE('  No employee earns above the average');
      END IF;
    END IF;
  END LOOP;

  DBMS_OUTPUT.PUT_LINE('-------------------------------------------');
  DBMS_OUTPUT.PUT_LINE('Total employees listed across all departments: ' || v_total);
END;
/

-- ===========================================
-- TASK E1 (Run 1 of 4: v_report = 'HONOURS'): Cursor variable (SYS_REFCURSOR)
-- Student: Mpole Qketzia, Kamikazi Carmen Mignonne | ID: 29027, 28848
-- ===========================================
-- Approach: one SYS_REFCURSOR variable is OPENed FOR a different query depending on
-- v_report (IF/ELSIF). All queries return the same four columns, so one common loop
-- fetches into the same variables. An unknown report type prints a message and the
-- cursor is never opened (the loop is guarded with %ISOPEN). %ROWCOUNT of the cursor
-- variable gives the number of rows fetched; the cursor is closed afterwards, and also
-- in the EXCEPTION section if an error occurs while it is open.
DECLARE
  v_report     VARCHAR2(20) := 'HONOURS';  
  v_cur        SYS_REFCURSOR;
  v_student_id students.student_id%TYPE;
  v_full_name  VARCHAR2(101);              
  v_gpa        students.gpa%TYPE;
  v_enrolled   students.enrollment_date%TYPE;
BEGIN
  DBMS_OUTPUT.PUT_LINE('Report requested: ' || v_report);

  IF v_report = 'HONOURS' THEN
    OPEN v_cur FOR
      SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
      FROM   students
      WHERE  gpa >= 3.7
      ORDER  BY gpa DESC, student_id;
  ELSIF v_report = 'PROBATION' THEN
    OPEN v_cur FOR
      SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
      FROM   students
      WHERE  gpa < 3.0
      ORDER  BY gpa, student_id;
  ELSIF v_report = 'NEW_INTAKE' THEN
    OPEN v_cur FOR
      SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
      FROM   students
      WHERE  enrollment_date >= DATE '2024-09-01'
      ORDER  BY enrollment_date DESC, student_id;
  ELSE
    DBMS_OUTPUT.PUT_LINE('Unknown report type');  
  END IF;

  IF v_cur%ISOPEN THEN                              
    LOOP
      FETCH v_cur INTO v_student_id, v_full_name, v_gpa, v_enrolled;
      EXIT WHEN v_cur%NOTFOUND;
      DBMS_OUTPUT.PUT_LINE(v_cur%ROWCOUNT || '. ' || v_student_id || ' | ' ||
                           RPAD(v_full_name, 18) || ' | GPA ' || TO_CHAR(v_gpa, 'FM0.0') ||
                           ' | enrolled ' || TO_CHAR(v_enrolled, 'YYYY-MM-DD'));
    END LOOP;
    DBMS_OUTPUT.PUT_LINE('Rows returned: ' || v_cur%ROWCOUNT);  
    CLOSE v_cur;
  END IF;
EXCEPTION
  WHEN OTHERS THEN
    IF v_cur%ISOPEN THEN
      CLOSE v_cur;
    END IF;
    DBMS_OUTPUT.PUT_LINE('Error in E1: ' || SQLERRM);
END;
/

-- ===========================================
-- TASK E1 (Run 2 of 4: v_report = 'PROBATION'): Cursor variable (SYS_REFCURSOR)
-- Student: Mpole Qketzia, Kamikazi Carmen Mignonne | ID: 29027, 28848
-- ===========================================
-- Approach: one SYS_REFCURSOR variable is OPENed FOR a different query depending on
-- v_report (IF/ELSIF). All queries return the same four columns, so one common loop
-- fetches into the same variables. An unknown report type prints a message and the
-- cursor is never opened (the loop is guarded with %ISOPEN). %ROWCOUNT of the cursor
-- variable gives the number of rows fetched; the cursor is closed afterwards, and also
-- in the EXCEPTION section if an error occurs while it is open.
DECLARE
  v_report     VARCHAR2(20) := 'PROBATION';  
  v_cur        SYS_REFCURSOR;
  v_student_id students.student_id%TYPE;
  v_full_name  VARCHAR2(101);             
  v_gpa        students.gpa%TYPE;
  v_enrolled   students.enrollment_date%TYPE;
BEGIN
  DBMS_OUTPUT.PUT_LINE('Report requested: ' || v_report);

  IF v_report = 'HONOURS' THEN
    OPEN v_cur FOR
      SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
      FROM   students
      WHERE  gpa >= 3.7
      ORDER  BY gpa DESC, student_id;
  ELSIF v_report = 'PROBATION' THEN
    OPEN v_cur FOR
      SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
      FROM   students
      WHERE  gpa < 3.0
      ORDER  BY gpa, student_id;
  ELSIF v_report = 'NEW_INTAKE' THEN
    OPEN v_cur FOR
      SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
      FROM   students
      WHERE  enrollment_date >= DATE '2024-09-01'
      ORDER  BY enrollment_date DESC, student_id;
  ELSE
    DBMS_OUTPUT.PUT_LINE('Unknown report type');  
  END IF;

  IF v_cur%ISOPEN THEN                              
    LOOP
      FETCH v_cur INTO v_student_id, v_full_name, v_gpa, v_enrolled;
      EXIT WHEN v_cur%NOTFOUND;
      DBMS_OUTPUT.PUT_LINE(v_cur%ROWCOUNT || '. ' || v_student_id || ' | ' ||
                           RPAD(v_full_name, 18) || ' | GPA ' || TO_CHAR(v_gpa, 'FM0.0') ||
                           ' | enrolled ' || TO_CHAR(v_enrolled, 'YYYY-MM-DD'));
    END LOOP;
    DBMS_OUTPUT.PUT_LINE('Rows returned: ' || v_cur%ROWCOUNT);  
    CLOSE v_cur;
  END IF;
EXCEPTION
  WHEN OTHERS THEN
    IF v_cur%ISOPEN THEN
      CLOSE v_cur;
    END IF;
    DBMS_OUTPUT.PUT_LINE('Error in E1: ' || SQLERRM);
END;
/

-- ===========================================
-- TASK E1 (Run 3 of 4: v_report = 'NEW_INTAKE'): Cursor variable (SYS_REFCURSOR)
-- Student: Mpole Qketzia, Kamikazi Carmen Mignonne | ID: 29027, 28848
-- ===========================================
-- Approach: one SYS_REFCURSOR variable is OPENed FOR a different query depending on
-- v_report (IF/ELSIF). All queries return the same four columns, so one common loop
-- fetches into the same variables. An unknown report type prints a message and the
-- cursor is never opened (the loop is guarded with %ISOPEN). %ROWCOUNT of the cursor
-- variable gives the number of rows fetched; the cursor is closed afterwards, and also
-- in the EXCEPTION section if an error occurs while it is open.
DECLARE
  v_report     VARCHAR2(20) := 'NEW_INTAKE';  
  v_cur        SYS_REFCURSOR;
  v_student_id students.student_id%TYPE;
  v_full_name  VARCHAR2(101);              
  v_gpa        students.gpa%TYPE;
  v_enrolled   students.enrollment_date%TYPE;
BEGIN
  DBMS_OUTPUT.PUT_LINE('Report requested: ' || v_report);

  IF v_report = 'HONOURS' THEN
    OPEN v_cur FOR
      SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
      FROM   students
      WHERE  gpa >= 3.7
      ORDER  BY gpa DESC, student_id;
  ELSIF v_report = 'PROBATION' THEN
    OPEN v_cur FOR
      SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
      FROM   students
      WHERE  gpa < 3.0
      ORDER  BY gpa, student_id;
  ELSIF v_report = 'NEW_INTAKE' THEN
    OPEN v_cur FOR
      SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
      FROM   students
      WHERE  enrollment_date >= DATE '2024-09-01'
      ORDER  BY enrollment_date DESC, student_id;
  ELSE
    DBMS_OUTPUT.PUT_LINE('Unknown report type');   
  END IF;

  IF v_cur%ISOPEN THEN                              
    LOOP
      FETCH v_cur INTO v_student_id, v_full_name, v_gpa, v_enrolled;
      EXIT WHEN v_cur%NOTFOUND;
      DBMS_OUTPUT.PUT_LINE(v_cur%ROWCOUNT || '. ' || v_student_id || ' | ' ||
                           RPAD(v_full_name, 18) || ' | GPA ' || TO_CHAR(v_gpa, 'FM0.0') ||
                           ' | enrolled ' || TO_CHAR(v_enrolled, 'YYYY-MM-DD'));
    END LOOP;
    DBMS_OUTPUT.PUT_LINE('Rows returned: ' || v_cur%ROWCOUNT);  
    CLOSE v_cur;
  END IF;
EXCEPTION
  WHEN OTHERS THEN
    IF v_cur%ISOPEN THEN
      CLOSE v_cur;
    END IF;
    DBMS_OUTPUT.PUT_LINE('Error in E1: ' || SQLERRM);
END;
/

-- ===========================================
-- TASK E1 (Run 4 of 4: v_report = 'ARCHIVE'): Cursor variable (SYS_REFCURSOR)
-- Student: Mpole Qketzia, Kamikazi Carmen Mignonne | ID: 29027, 28848
-- ===========================================
-- Approach: one SYS_REFCURSOR variable is OPENed FOR a different query depending on
-- v_report (IF/ELSIF). All queries return the same four columns, so one common loop
-- fetches into the same variables. An unknown report type prints a message and the
-- cursor is never opened (the loop is guarded with %ISOPEN). %ROWCOUNT of the cursor
-- variable gives the number of rows fetched; the cursor is closed afterwards, and also
-- in the EXCEPTION section if an error occurs while it is open.
DECLARE
  v_report     VARCHAR2(20) := 'ARCHIVE';  
  v_cur        SYS_REFCURSOR;
  v_student_id students.student_id%TYPE;
  v_full_name  VARCHAR2(101);              
  v_gpa        students.gpa%TYPE;
  v_enrolled   students.enrollment_date%TYPE;
BEGIN
  DBMS_OUTPUT.PUT_LINE('Report requested: ' || v_report);

  IF v_report = 'HONOURS' THEN
    OPEN v_cur FOR
      SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
      FROM   students
      WHERE  gpa >= 3.7
      ORDER  BY gpa DESC, student_id;
  ELSIF v_report = 'PROBATION' THEN
    OPEN v_cur FOR
      SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
      FROM   students
      WHERE  gpa < 3.0
      ORDER  BY gpa, student_id;
  ELSIF v_report = 'NEW_INTAKE' THEN
    OPEN v_cur FOR
      SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
      FROM   students
      WHERE  enrollment_date >= DATE '2024-09-01'
      ORDER  BY enrollment_date DESC, student_id;
  ELSE
    DBMS_OUTPUT.PUT_LINE('Unknown report type');   
  END IF;

  IF v_cur%ISOPEN THEN                               
    LOOP
      FETCH v_cur INTO v_student_id, v_full_name, v_gpa, v_enrolled;
      EXIT WHEN v_cur%NOTFOUND;
      DBMS_OUTPUT.PUT_LINE(v_cur%ROWCOUNT || '. ' || v_student_id || ' | ' ||
                           RPAD(v_full_name, 18) || ' | GPA ' || TO_CHAR(v_gpa, 'FM0.0') ||
                           ' | enrolled ' || TO_CHAR(v_enrolled, 'YYYY-MM-DD'));
    END LOOP;
    DBMS_OUTPUT.PUT_LINE('Rows returned: ' || v_cur%ROWCOUNT);  
    CLOSE v_cur;
  END IF;
EXCEPTION
  WHEN OTHERS THEN
    IF v_cur%ISOPEN THEN
      CLOSE v_cur;
    END IF;
    DBMS_OUTPUT.PUT_LINE('Error in E1: ' || SQLERRM);
END;
/

-- ===========================================
-- TASK F1: FOR UPDATE and WHERE CURRENT OF - score curve for course 101
-- Student: Mpole Qketzia, Kamikazi Carmen Mignonne | ID: 29027, 28848
-- ===========================================
-- Approach: the cursor selects the graded course-101 enrollments below 80 and locks
-- them with FOR UPDATE OF score, grade. In a cursor FOR loop each row gets +3 points
-- (capped at 100 with LEAST) and a new letter grade from the Assignment 2 scale,
-- written back with UPDATE ... WHERE CURRENT OF, so no key lookup is needed.
-- The block ends with ROLLBACK so the lab data is unchanged. COMMIT would have made
-- the curved scores permanent and released the locks.
-- What FOR UPDATE protects against: while we read and change these rows, no other
-- session can update or delete them (lost updates / changes between our read and
-- our write). The row locks are released when the transaction ends, i.e. at the
-- ROLLBACK (or COMMIT) - not when the cursor or loop closes.
DECLARE
  CURSOR c_curve IS
    SELECT enrollment_id, student_id, score, grade
    FROM   enrollments
    WHERE  course_id = 101
    AND    score IS NOT NULL
    AND    score < 80
    ORDER  BY score
    FOR UPDATE OF score, grade;

  v_new_score enrollments.score%TYPE;
  v_new_grade enrollments.grade%TYPE;
  v_curved    PLS_INTEGER := 0;
BEGIN
  FOR r IN c_curve LOOP
    v_new_score := LEAST(r.score + 3, 100);          
    v_new_grade := CASE                            
                     WHEN v_new_score >= 90 THEN 'A'
                     WHEN v_new_score >= 80 THEN 'B'
                     WHEN v_new_score >= 70 THEN 'C'
                     WHEN v_new_score >= 60 THEN 'D'
                     ELSE 'F'
                   END;

    UPDATE enrollments
    SET    score = v_new_score,
           grade = v_new_grade
    WHERE CURRENT OF c_curve;                       

    v_curved := v_curved + 1;
    DBMS_OUTPUT.PUT_LINE('Student ' || r.student_id || ': ' ||
                         TO_CHAR(r.score, 'FM990.0') || ' (' || r.grade || ') -> ' ||
                         TO_CHAR(v_new_score, 'FM990.0') || ' (' || v_new_grade || ')');
  END LOOP;

  DBMS_OUTPUT.PUT_LINE('Enrollments curved: ' || v_curved);

  ROLLBACK;                                         
  DBMS_OUTPUT.PUT_LINE('Changes rolled back');
END;
/

-- ===========================================
-- TASK G1: Combined challenge - Computer Science course performance report
-- Student: Mpole Qketzia, Kamikazi Carmen Mignonne | ID: 29027, 28848
-- ===========================================
-- Approach: an explicit outer cursor (OPEN-FETCH-CLOSE) walks the Computer Science
-- courses in course_code order. For every course the parameterised inner cursor
-- c_enr is processed with a cursor FOR loop twice: pass 1 accumulates the head
-- count, graded count, sum, minimum and maximum; once the average is known, pass 2
-- finds the students scoring below it. A CASE assigns the performance label.
-- All figures are computed inside the loops - there is no separate aggregate query.
DECLARE
  CURSOR c_course IS
    SELECT course_id, course_code, course_name, instructor, max_students
    FROM   courses
    WHERE  department = 'Computer Science'
    ORDER  BY course_code;

  CURSOR c_enr (p_course_id courses.course_id%TYPE) IS
    SELECT s.first_name || ' ' || s.last_name AS full_name,
           e.score
    FROM   enrollments e
    JOIN   students s ON s.student_id = e.student_id
    WHERE  e.course_id = p_course_id
    ORDER  BY e.score DESC NULLS LAST, s.last_name;

  v_course      c_course%ROWTYPE;         
  v_enrolled    PLS_INTEGER;
  v_graded      PLS_INTEGER;
  v_score_sum   NUMBER;
  v_min_score   NUMBER;
  v_max_score   NUMBER;
  v_avg_score   NUMBER;
  v_label       VARCHAR2(20);
  v_below_count PLS_INTEGER;
  v_below_names VARCHAR2(4000);
  v_courses_done  PLS_INTEGER := 0;
  v_total_below   PLS_INTEGER := 0;
  v_best_avg      NUMBER;
  v_best_code     courses.course_code%TYPE;
  v_best_name     courses.course_name%TYPE;
BEGIN
  OPEN c_course;
  LOOP
    FETCH c_course INTO v_course;
    EXIT WHEN c_course%NOTFOUND;

    v_enrolled    := 0;
    v_graded      := 0;
    v_score_sum   := 0;
    v_min_score   := NULL;
    v_max_score   := NULL;
    v_avg_score   := NULL;
    v_below_count := 0;
    v_below_names := NULL;

    FOR r IN c_enr(v_course.course_id) LOOP
      v_enrolled := v_enrolled + 1;
      IF r.score IS NOT NULL THEN
        v_graded    := v_graded + 1;
        v_score_sum := v_score_sum + r.score;
        IF v_min_score IS NULL OR r.score < v_min_score THEN
          v_min_score := r.score;
        END IF;
        IF v_max_score IS NULL OR r.score > v_max_score THEN
          v_max_score := r.score;
        END IF;
      END IF;
    END LOOP;

    IF v_graded > 0 THEN
      v_avg_score := v_score_sum / v_graded;
    END IF;

    v_label := CASE
                 WHEN v_graded = 0       THEN 'No results yet'
                 WHEN v_avg_score >= 85  THEN 'Strong'
                 WHEN v_avg_score >= 75  THEN 'Satisfactory'
                 ELSE 'Needs Attention'
               END;

    IF v_graded > 0 THEN
      FOR r IN c_enr(v_course.course_id) LOOP
        IF r.score IS NOT NULL AND r.score < v_avg_score THEN
          v_below_count := v_below_count + 1;
          IF v_below_names IS NOT NULL THEN
            v_below_names := v_below_names || ', ';
          END IF;
          v_below_names := v_below_names || r.full_name ||
                           ' (' || TO_CHAR(r.score, 'FM990.0') || ')';
        END IF;
      END LOOP;
    END IF;

    DBMS_OUTPUT.PUT_LINE('=== ' || v_course.course_code || ' - ' || v_course.course_name || ' ===');
    DBMS_OUTPUT.PUT_LINE('  Instructor : ' || v_course.instructor);
    DBMS_OUTPUT.PUT_LINE('  Enrolled   : ' || v_enrolled || ' of ' || v_course.max_students || ' seats');
    DBMS_OUTPUT.PUT_LINE('  Graded     : ' || v_graded);
    IF v_graded > 0 THEN
      DBMS_OUTPUT.PUT_LINE('  Min / Max / Avg : ' || TO_CHAR(v_min_score, 'FM990.0') || ' / ' ||
                           TO_CHAR(v_max_score, 'FM990.0') || ' / ' ||
                           TO_CHAR(ROUND(v_avg_score, 2), 'FM990.00'));
    ELSE
      DBMS_OUTPUT.PUT_LINE('  Min / Max / Avg : n/a');
    END IF;
    DBMS_OUTPUT.PUT_LINE('  Label      : ' || v_label);
    IF v_graded = 0 THEN
      DBMS_OUTPUT.PUT_LINE('  Below average : n/a (no graded students)');
    ELSIF v_below_count = 0 THEN
      DBMS_OUTPUT.PUT_LINE('  Below average : none');
    ELSE
      DBMS_OUTPUT.PUT_LINE('  Below average (' || v_below_count || '): ' || v_below_names);
    END IF;
    DBMS_OUTPUT.PUT_LINE(' ');

    v_courses_done := v_courses_done + 1;
    v_total_below  := v_total_below + v_below_count;
    IF v_graded > 0 AND (v_best_avg IS NULL OR v_avg_score > v_best_avg) THEN
      v_best_avg  := v_avg_score;
      v_best_code := v_course.course_code;
      v_best_name := v_course.course_name;
    END IF;
  END LOOP;
  CLOSE c_course;

  DBMS_OUTPUT.PUT_LINE('========== SUMMARY ==========');
  DBMS_OUTPUT.PUT_LINE('Courses processed             : ' || v_courses_done);
  IF v_best_avg IS NULL THEN
    DBMS_OUTPUT.PUT_LINE('Course with highest average   : n/a (no graded results)');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Course with highest average   : ' || v_best_code || ' - ' || v_best_name ||
                         ' (' || TO_CHAR(ROUND(v_best_avg, 2), 'FM990.00') || ')');
  END IF;
  DBMS_OUTPUT.PUT_LINE('Below-average students found  : ' || v_total_below);
EXCEPTION
  WHEN OTHERS THEN
    IF c_course%ISOPEN THEN
      CLOSE c_course;
    END IF;
    DBMS_OUTPUT.PUT_LINE('Error in G1: ' || SQLERRM);
END;
/
