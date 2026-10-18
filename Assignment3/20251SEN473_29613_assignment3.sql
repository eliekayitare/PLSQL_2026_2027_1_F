-- ===========================================
-- SECTION A: Recap of Previous Chapters
-- Student: [GIRUMUGISHA UWURUKUNDO Leonce] | ID: [20251SEN473]
-- ===========================================
-- TASK A1: SQL
-- Student: [GIRUMUGISHA UWURUKUNDO Leonce] | ID: [20251SEN473] || [MUCYO Peace] | ID: [29613]
-- ===========================================
SELECT 
    s.first_name||' '||s.last_name AS "Names",
    e.student_id AS "Student ID", 
    COUNT(e.course_id) AS "Course Count", 
    ROUND((AVG(e.score)),1) AS "Average Score", 
    MAX(e.score) AS "Highest Score", 
    RANK() OVER(ORDER BY AVG(e.score) DESC) AS "Rank"
    
FROM enrollments e 
LEFT JOIN students s ON e.student_id = s.student_id
WHERE e.score IS NOT NULL AND e.score >= 85 
GROUP BY e.student_id, s.first_name, s.last_name
-- ===========================================
-- TASK A2: PL/SQL Fundamentals (no cursors)
-- Student: [GIRUMUGISHA UWURUKUNDO Leonce] | ID: [20251SEN473] || [MUCYO Peace] | ID: [29613]
-- ===========================================
SET SERVEROUTPUT ON;
DECLARE
    v_course_name courses.course_name%TYPE;
    v_max_students courses.max_students%TYPE;
    v_enrolled NUMBER;
    v_fill_rate NUMBER;
    fill_rate_comment VARCHAR2(50);
BEGIN
    FOR i IN 101..115 LOOP
        SELECT c.course_name, COUNT(e.student_id), c.max_students
        INTO   v_course_name, v_enrolled, v_max_students
        FROM   courses c
        LEFT JOIN enrollments e ON c.course_id = e.course_id
        WHERE  c.course_id = i
        GROUP BY c.course_id, c.course_name, c.max_students;
        
        IF v_max_students > 0 THEN
            v_fill_rate := ROUND((v_enrolled/v_max_students * 100),1);
        ELSE
            v_fill_rate := NULL;
        END IF;
        
        CASE 
            WHEN v_fill_rate >= 50 THEN fill_rate_comment := 'High Demand';
            WHEN v_fill_rate >= 20 THEN fill_rate_comment := 'Moderate Demand';
            WHEN v_fill_rate IS NOT NULL THEN fill_rate_comment := 'Low Demand';   
        END CASE;
        
        DBMS_OUTPUT.PUT_LINE(v_course_name);
        DBMS_OUTPUT.PUT_LINE('Enrolled: ' ||v_enrolled||' | '||'Fill rate: '||v_fill_rate||' | '||fill_rate_comment);
        DBMS_OUTPUT.PUT_LINE('');
    END LOOP;
END;
/
-- ===========================================
-- SECTION B: Implicit Cursors
-- Student: [GIRUMUGISHA UWURUKUNDO Leonce] | ID: [20251SEN473] || [MUCYO Peace] | ID: [29613]
-- ===========================================
-- TASK B1: SQL%ROWCOUNT and SQL%FOUND
-- Student: [GIRUMUGISHA UWURUKUNDO Leonce] | ID: [20251SEN473] || [MUCYO Peace] | ID: [29613]
-- ===========================================
SET SERVEROUTPUT ON;
DECLARE
BEGIN
    UPDATE enrollments SET status = 'Completed'
    WHERE score IS NOT NULL AND course_id IN (SELECT course_id FROM courses WHERE department = 'Mathematics');
    
        DBMS_OUTPUT.PUT_LINE('===============================================');
        
    IF SQL%FOUND THEN         
        DBMS_OUTPUT.PUT_LINE(SQL%ROWCOUNT||' enrollment(s) marked as Complete');
    ELSE
        DBMS_OUTPUT.PUT_LINE('No enrollments updates');
    END IF;
    
    ROLLBACK;
        DBMS_OUTPUT.PUT_LINE('===============================================');
END;
/
-- ===========================================
-- TASK B2: SQL%NOTFOUND
-- Student: [GIRUMUGISHA UWURUKUNDO Leonce] | ID: [20251SEN473] || [MUCYO Peace] | ID: [29613]
-- ===========================================

--For code 1
SET SERVEROUTPUT ON;
DECLARE
    v_student_id NUMBER := 1050;
    v_course_id NUMBER := 999;
BEGIN
    DELETE FROM enrollments WHERE
        student_id = v_student_id AND course_id = v_course_id;
    
    DBMS_OUTPUT.PUT_LINE('===============================================');
    IF SQL%NOTFOUND THEN
        DBMS_OUTPUT.PUT_LINE('No enrollment found for student '||v_student_id||' in course '||v_course_id);
    ELSE DBMS_OUTPUT.PUT_LINE('Enrollment removed');
    END IF;
        
    ROLLBACK;
    DBMS_OUTPUT.PUT_LINE('===============================================');
END;
/

--For code 2
SET SERVEROUTPUT ON;
DECLARE
    v_student_id NUMBER := 1050;
    v_course_id NUMBER := 105;
BEGIN
    DELETE FROM enrollments WHERE
        student_id = v_student_id AND course_id = v_course_id;
    
    DBMS_OUTPUT.PUT_LINE('===============================================');
    IF SQL%NOTFOUND THEN
        DBMS_OUTPUT.PUT_LINE('No enrollment found for student '||v_student_id||' in course '||v_course_id);
    ELSE DBMS_OUTPUT.PUT_LINE('Enrollment removed');
    END IF;
        
    ROLLBACK;
    DBMS_OUTPUT.PUT_LINE('===============================================');
END;
/

/*
 Why SQL%ISOPEN always returns FALSE:
      SQL%ISOPEN checks whether a cursor is currently open. For the implicit
      cursor Oracle opens it, runs the statement, and closes
      it automatically as soon as the DML statement finishes. 
      So, by the time I test SQL%ISOPEN, the cursor has already been closed, 
      so it is always FALSE. 

*/
-- ===========================================
-- SECTION C: Explicit Cursors and Cursor Attributes
-- Student: [GIRUMUGISHA UWURUKUNDO Leonce] | ID: [20251SEN473] || [MUCYO Peace] | ID: [29613]
-- ===========================================
-- TASK C1: OPEN, FETCH, CLOSE with %ROWTYPE
-- Student: [GIRUMUGISHA UWURUKUNDO Leonce] | ID: [20251SEN473] || [MUCYO Peace] | ID: [29613]
-- ===========================================

SET SERVEROUTPUT ON;
DECLARE
    CURSOR c_students IS
        SELECT student_id, first_name||last_name as full_name, email, gpa 
        FROM students WHERE enrollment_date = DATE '2024-09-01' ORDER BY gpa DESC;
        
        v_counter NUMBER:= 0;
        v_gpa_sum NUMBER := 0;
        
    v_students c_students%ROWTYPE;
BEGIN
    OPEN c_students;
        LOOP
            FETCH c_students INTO v_students;
            EXIT WHEN c_students%NOTFOUND;
            v_counter := v_counter + 1;
            v_gpa_sum := v_gpa_sum + v_students.gpa;
            DBMS_OUTPUT.PUT_LINE(v_counter||'. ['||v_students.full_name||']'||'['||v_students.student_id||'] | '||'['||v_students.email||']'||' | GPA ['||v_students.gpa||']');
        END LOOP;
           
            DBMS_OUTPUT.PUT_LINE('===============================================');
            DBMS_OUTPUT.PUT_LINE('Total GPA: '||v_gpa_sum||' | Total students: '||v_counter||' | Avarage GPA: '||ROUND((v_gpa_sum/v_counter),2));
    CLOSE c_students;
END;
/
-- ===========================================
-- TASK C2: Cursor Attributes
-- Student: [GIRUMUGISHA UWURUKUNDO Leonce] | ID: [20251SEN473] || [MUCYO Peace] | ID: [29613]
-- ===========================================
SET SERVEROUTPUT ON;
DECLARE
    CURSOR c_employees IS 
        SELECT first_name||' '||last_name as full_name, employee_id, salary FROM employees ORDER BY salary DESC; 
    
    v_employees c_employees%ROWTYPE;
    
    
    FUNCTION cursor_state RETURN VARCHAR2 IS
    BEGIN
        RETURN CASE WHEN c_employees%ISOPEN THEN 'OPEN'
        ELSE 'CLOSED' END;
    END;
BEGIN
DBMS_OUTPUT.PUT_LINE('===============================================');
DBMS_OUTPUT.PUT_LINE('Cursor state before OPEN: '||cursor_state);
DBMS_OUTPUT.PUT_LINE('===============================================');
    OPEN c_employees;
    DBMS_OUTPUT.PUT_LINE('Cursor state after OPEN: '||cursor_state);
        LOOP
            FETCH c_employees INTO v_employees;
            EXIT WHEN c_employees%ROWCOUNT > 5;
            DBMS_OUTPUT.PUT_LINE('ID: '||v_employees.employee_id||' | '||v_employees.full_name||' | Salary: '||v_employees.salary);
        END LOOP;
        DBMS_OUTPUT.PUT_LINE('===============================================');
        DBMS_OUTPUT.PUT_LINE('Cursor state after LOOP: '||cursor_state);
    CLOSE c_employees;
    DBMS_OUTPUT.PUT_LINE('===============================================');
    DBMS_OUTPUT.PUT_LINE('Cursor state after CLOSING CURSOR: '||cursor_state);
DBMS_OUTPUT.PUT_LINE('===============================================');
END;
/
-- ===========================================
-- SECTION D: Cursor FOR Loops and Cursors with Parameters
-- Student: [GIRUMUGISHA UWURUKUNDO Leonce] | ID: [20251SEN473] || [MUCYO Peace] | ID: [29613]
-- ===========================================
-- TASK D1: Course Roster
-- Student: [GIRUMUGISHA UWURUKUNDO Leonce] | ID: [20251SEN473] || [MUCYO Peace] | ID: [29613]
-- ===========================================
SET SERVEROUTPUT ON;

DECLARE
    CURSOR c_roster (p_course_id NUMBER) IS
        SELECT s.first_name || ' ' || s.last_name AS full_name, e.score, e.grade FROM   enrollments e
        JOIN   students s ON s.student_id = e.student_id
        WHERE  e.course_id = p_course_id
        ORDER  BY e.score DESC NULLS LAST;

    TYPE t_ids IS TABLE OF NUMBER;
    v_ids t_ids := t_ids(101, 103, 110);

    v_course_name courses.course_name%TYPE;
    v_count NUMBER;
    v_graded NUMBER;
    v_sum NUMBER;
BEGIN
    FOR i IN 1 .. v_ids.COUNT LOOP
        SELECT course_name INTO v_course_name
        FROM courses WHERE course_id = v_ids(i);
        
        
        DBMS_OUTPUT.PUT_LINE('============================================');
        DBMS_OUTPUT.PUT_LINE('      ' || v_course_name || ' (Course ' || v_ids(i) || ') ');
        DBMS_OUTPUT.PUT_LINE('============================================');
        
        v_count := 0; v_graded := 0; v_sum := 0;

        FOR r IN c_roster(v_ids(i)) LOOP
            v_count := v_count + 1;
            IF r.score IS NULL THEN
                DBMS_OUTPUT.PUT_LINE('  ' || RPAD(r.full_name, 25) || 'Not graded');
            ELSE
                v_graded := v_graded + 1;
                v_sum := v_sum + r.score;
                DBMS_OUTPUT.PUT_LINE('  ' || RPAD(r.full_name, 25) ||TO_CHAR(r.score, 'FM990.0') || ' (' || r.grade || ')');
            END IF;
        END LOOP;

        IF v_count = 0 THEN
            DBMS_OUTPUT.PUT_LINE('  No students enrolled');
        ELSE 
            DBMS_OUTPUT.PUT_LINE('--------------------------------------------');
            DBMS_OUTPUT.PUT_LINE('  Students: ' || v_count || ' | Graded: ' || v_graded ||' | Average: ' ||CASE WHEN v_graded > 0 THEN TO_CHAR(v_sum / v_graded, 'FM990.00')ELSE 'n/a' END);
        END IF;
        DBMS_OUTPUT.PUT_LINE(' ');
        DBMS_OUTPUT.PUT_LINE(' ');
        DBMS_OUTPUT.PUT_LINE(' ');
    END LOOP;
END;
/
-- ===========================================
-- TASK D2: Staff Above Their Department Average
-- Student: [GIRUMUGISHA UWURUKUNDO Leonce] | ID: [20251SEN473] || [MUCYO Peace] | ID: [29613]
-- ===========================================
SET SERVEROUTPUT ON;

DECLARE
    CURSOR c_emp (p_department VARCHAR2, p_min_salary NUMBER) IS
        SELECT first_name || ' ' || last_name AS full_name, salary
        FROM employees
        WHERE department = p_department
        AND salary > p_min_salary
        ORDER BY salary DESC;

    v_staff NUMBER;
    v_avg NUMBER;
    v_total NUMBER := 0;
BEGIN
    FOR d IN (SELECT department_name FROM departments ORDER BY department_name) LOOP
        SELECT COUNT(*), AVG(salary) INTO v_staff, v_avg
        FROM employees
        WHERE department = d.department_name;

        DBMS_OUTPUT.PUT_LINE('=== ' || d.department_name || ' ===');

        IF v_staff = 0 THEN
            DBMS_OUTPUT.PUT_LINE('  No staff in this department');
        ELSE
            DBMS_OUTPUT.PUT_LINE('  Average salary: ' || TO_CHAR(v_avg, 'FM999,999,990.00'));
            FOR e IN c_emp(d.department_name, v_avg) LOOP
                v_total := v_total + 1;
                DBMS_OUTPUT.PUT_LINE('  ' || RPAD(e.full_name, 25) || TO_CHAR(e.salary, 'FM999,999,990.00') || '  (+' || TO_CHAR(e.salary - v_avg, 'FM999,999,990.00') || ' above average)');
            END LOOP;
        END IF;
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('Total employees listed: ' || v_total);
END;
/
-- ===========================================
-- SECTION E: Cursor Variables
-- Student: [GIRUMUGISHA UWURUKUNDO Leonce] | ID: [20251SEN473] || [MUCYO Peace] | ID: [29613]
-- ===========================================
-- TASK E1: One Cursor, Three Reports
-- Student: [GIRUMUGISHA UWURUKUNDO Leonce] | ID: [20251SEN473] || [MUCYO Peace] | ID: [29613]
-- ===========================================
SET SERVEROUTPUT ON;

DECLARE
    v_cur SYS_REFCURSOR;
    v_report VARCHAR2(20) := 'HONOURS';   

    v_id students.student_id%TYPE;
    v_name VARCHAR2(100);
    v_gpa students.gpa%TYPE;
    v_date students.enrollment_date%TYPE;
BEGIN
    IF v_report = 'HONOURS' THEN
        OPEN v_cur FOR
            SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
            FROM students WHERE gpa >= 3.7 ORDER BY gpa DESC;
    ELSIF v_report = 'PROBATION' THEN
        OPEN v_cur FOR
            SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
            FROM students WHERE gpa < 3.0 ORDER BY gpa ASC;
    ELSIF v_report = 'NEW_INTAKE' THEN
        OPEN v_cur FOR
            SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
            FROM   students WHERE enrollment_date >= DATE '2024-09-01'
            ORDER  BY enrollment_date DESC;
    ELSE
        DBMS_OUTPUT.PUT_LINE('Unknown report type');
    END IF;

    IF v_cur%ISOPEN THEN
        DBMS_OUTPUT.PUT_LINE('--- Report: ' || v_report || ' ---');
        LOOP
            FETCH v_cur INTO v_id, v_name, v_gpa, v_date;
            EXIT WHEN v_cur%NOTFOUND;
            DBMS_OUTPUT.PUT_LINE(v_id || ' | ' || RPAD(v_name, 25) || ' | GPA ' || TO_CHAR(v_gpa, 'FM0.00') || ' | ' || TO_CHAR(v_date, 'YYYY-MM-DD'));
        END LOOP;
        DBMS_OUTPUT.PUT_LINE('Rows fetched: ' || v_cur%ROWCOUNT);
        CLOSE v_cur;
    END IF;
END;
/
-- ===========================================
-- SECTION F: FOR UPDATE and WHERE CURRENT OF
-- Student: [GIRUMUGISHA UWURUKUNDO Leonce] | ID: [20251SEN473] || [MUCYO Peace] | ID: [29613]
-- ===========================================
-- TASK F1: Score Curve for Introduction to Programming
-- Student: [GIRUMUGISHA UWURUKUNDO Leonce] | ID: [20251SEN473] || [MUCYO Peace] | ID: [29613]
-- ===========================================
SET SERVEROUTPUT ON;

DECLARE
    CURSOR c_curve IS
        SELECT student_id, score, grade
        FROM enrollments
        WHERE course_id = 101
        AND score IS NOT NULL
        AND score < 80
        FOR UPDATE OF score, grade;

    v_new_score NUMBER;
    v_new_grade VARCHAR2(2);
    v_curved NUMBER := 0;
BEGIN
    FOR r IN c_curve LOOP
        v_new_score := LEAST(r.score + 3, 100);
        v_new_grade := CASE 
            WHEN v_new_score >= 90 THEN 'A'
            WHEN v_new_score >= 80 THEN 'B'
            WHEN v_new_score >= 70 THEN 'C'
            WHEN v_new_score >= 60 THEN 'D'
            ELSE 'F' END;

        UPDATE enrollments
        SET score = v_new_score,
            grade = v_new_grade
        WHERE CURRENT OF c_curve;

        v_curved := v_curved + 1;
        DBMS_OUTPUT.PUT_LINE('Student ' || r.student_id || ': ' ||
            TO_CHAR(r.score, 'FM990.0') || ' (' || r.grade || ') -> ' ||
            TO_CHAR(v_new_score, 'FM990.0') || ' (' || v_new_grade || ')');
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('Enrollments curved: ' || v_curved);

    /*
      What FOR UPDATE protects against: it locks every row the cursor selects
      when the cursor is opened. Without the lock, another session could change
      or delete a row between our FETCH and our UPDATE, so we would be curving a
      stale score and overwriting their change (a lost update). With the lock,
      other sessions can read the rows but cannot modify them until we finish.
      The locks are released when the transaction ends, i.e. at COMMIT or
      ROLLBACK. That is why the ROLLBACK comes after the loop: doing it inside
      the loop would release the locks and invalidate the cursor.
    */
    ROLLBACK;
    DBMS_OUTPUT.PUT_LINE('Changes rolled back');
END;
/
-- ===========================================
-- SECTION G: Combined Challenge
-- Student: [GIRUMUGISHA UWURUKUNDO Leonce] | ID: [20251SEN473] || [MUCYO Peace] | ID: [29613]
-- ===========================================
-- TASK G1: Computer Science Course Performance Report
-- Student: [GIRUMUGISHA UWURUKUNDO Leonce] | ID: [20251SEN473] || [MUCYO Peace] | ID: [29613]
-- ===========================================
SET SERVEROUTPUT ON;

DECLARE
    CURSOR c_course IS
        SELECT course_id, course_code, course_name, instructor, max_students
        FROM courses
        WHERE department = 'Computer Science'
        ORDER BY course_code;

    CURSOR c_enr (p_course_id NUMBER) IS
        SELECT s.first_name || ' ' || s.last_name AS full_name, e.score
        FROM enrollments e
        JOIN students s ON s.student_id = e.student_id
        WHERE e.course_id = p_course_id;

    r_course     c_course%ROWTYPE;

    v_enrolled NUMBER;
    v_graded NUMBER;
    v_sum NUMBER;
    v_min NUMBER;
    v_max NUMBER;
    v_avg NUMBER;
    v_label VARCHAR2(20);
    v_below_list VARCHAR2(4000);
    v_below_cnt NUMBER;

    v_courses NUMBER := 0;
    v_total_below NUMBER := 0;
    v_best_avg NUMBER := NULL;
    v_best_course VARCHAR2(200);
BEGIN
    OPEN c_course;
    LOOP
        FETCH c_course INTO r_course;
        EXIT WHEN c_course%NOTFOUND;

        v_courses := v_courses + 1;
        v_enrolled := 0; v_graded := 0; v_sum := 0;
        v_min := NULL; v_max := NULL; v_avg := NULL;
        v_below_list := NULL; v_below_cnt := 0;

        -- Pass 1: count, min, max, sum
        FOR e IN c_enr(r_course.course_id) LOOP
            v_enrolled := v_enrolled + 1;
            IF e.score IS NOT NULL THEN
                v_graded := v_graded + 1;
                v_sum := v_sum + e.score;
                v_min := CASE WHEN v_min IS NULL OR e.score < v_min THEN e.score ELSE v_min END;
                v_max := CASE WHEN v_max IS NULL OR e.score > v_max THEN e.score ELSE v_max END;
            END IF;
        END LOOP;

        IF v_graded > 0 THEN
            v_avg := v_sum / v_graded;
        END IF;

        v_label := CASE WHEN v_graded = 0 THEN 'No results yet'
                        WHEN v_avg >= 85 THEN 'Strong'
                        WHEN v_avg >= 75 THEN 'Satisfactory'
                        ELSE 'Needs Attention' END;


        IF v_graded > 0 THEN
            FOR e IN c_enr(r_course.course_id) LOOP
                IF e.score IS NOT NULL AND e.score < v_avg THEN
                    v_below_cnt := v_below_cnt + 1;
                    v_below_list := v_below_list || CASE 
                                                        WHEN v_below_list IS NOT NULL THEN ', ' END || e.full_name;
                END IF;
            END LOOP;
            
            v_total_below := v_total_below + v_below_cnt;

            IF v_best_avg IS NULL OR v_avg > v_best_avg THEN
                v_best_avg := v_avg;
                v_best_course := r_course.course_code || ' - ' || r_course.course_name;
            END IF;
        END IF;

        DBMS_OUTPUT.PUT_LINE('==============================================');
        DBMS_OUTPUT.PUT_LINE(r_course.course_code || ' - ' || r_course.course_name);
        DBMS_OUTPUT.PUT_LINE('Instructor: ' || r_course.instructor);
        DBMS_OUTPUT.PUT_LINE('Enrolled: ' || v_enrolled || ' / ' || r_course.max_students);
        DBMS_OUTPUT.PUT_LINE('Graded: ' || v_graded);
        IF v_graded > 0 THEN
            DBMS_OUTPUT.PUT_LINE('Min: ' || TO_CHAR(v_min, 'FM990.0') ||
                                 ' | Max: ' || TO_CHAR(v_max, 'FM990.0') ||
                                 ' | Avg: ' || TO_CHAR(v_avg, 'FM990.00'));
        END IF;
        DBMS_OUTPUT.PUT_LINE('Label: ' || v_label);
        DBMS_OUTPUT.PUT_LINE('Below average: ' || NVL(v_below_list, 'None'));
    END LOOP;
    CLOSE c_course;

    DBMS_OUTPUT.PUT_LINE('==============================================');
    DBMS_OUTPUT.PUT_LINE('SUMMARY');
    DBMS_OUTPUT.PUT_LINE('Courses processed: ' || v_courses);
    DBMS_OUTPUT.PUT_LINE('Highest average: ' || NVL(v_best_course, 'n/a') ||
                         CASE WHEN v_best_avg IS NOT NULL
                              THEN ' (' || TO_CHAR(v_best_avg, 'FM990.00') || ')' END);
    DBMS_OUTPUT.PUT_LINE('Total below-average students: ' || v_total_below);
END;
/