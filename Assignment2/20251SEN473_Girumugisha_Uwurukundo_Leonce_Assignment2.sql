-- ===========================================
-- SECTION A: SQL Recap
-- Student: [GIRUMUGISHA UWURUKUNDO Leonce] | ID: [20251SEN473]
-- ===========================================
-- TASK A1: OUTPUT :DEPARTMENT_NAME, LOCATION, Employee Count, Total Salary, Average Salary, and Course Count || List of only the departments whose total salary bill is greater than their budget Using GROUP BY and HAVING
-- Student: [GIRUMUGISHA UWURUKUNDO Leonce] | ID: [20251SEN473]
-- ===========================================
-- TASK A1 Sub-question a: OUTPUT: DEPARTMENT_NAME, LOCATION, Employee Count, Total Salary, Average Salary, and Course Count
-- ===========================================
SELECT 
    d.department_name, 
    d.location, 
    COUNT(e.first_name) AS "Employee Count", 
    SUM(e.salary) AS "Total Salary",
    ROUND((AVG(e.salary)),2) AS "Average Salary",
    (SELECT COUNT(*) FROM courses c
        WHERE c.department = d.department_name) AS "Course Count"
    
FROM departments d

LEFT JOIN employees e 
ON d.department_name = e.department
GROUP BY d.department_name, d.location, d.department_id
ORDER BY SUM(e.salary) DESC;
-- ===========================================
-- TASK A1 Sub-question b: OUTPUT: List of only the departments whose total salary bill is greater than their budget Using GROUP BY and HAVING
-- ===========================================
SELECT 
    d.department_name, 
    d.budget,
    SUM(e.salary) AS "Total Salary",
    SUM(e.salary) - d.budget AS "Amount Over Budget"
    
FROM departments d

LEFT JOIN employees e 
ON d.department_name = e.department
GROUP BY d.department_name, d.budget
HAVING SUM(e.salary)>d.budget
ORDER BY SUM(e.salary) DESC;

-- ===========================================
-- SECTION B:  Variables, %TYPE, %ROWTYPE and DBMS_OUTPUT
-- Student: [GIRUMUGISHA UWURUKUNDO Leonce] | ID: [20251SEN473]
-- ===========================================
-- TASK B1: OUTPUT :Course name, Credits, Semester start, Heavy course.
-- Student: [GIRUMUGISHA UWURUKUNDO Leonce] | ID: [20251SEN473]
-- ===========================================
SET SERVEROUTPUT ON;

DECLARE
    v_course_name VARCHAR2(100);
    v_credits NUMBER(1);
    v_semester_start DATE:= DATE '2024-09-01';
    v_course_weight BOOLEAN:= v_credits>3;
    
BEGIN
SELECT course_name, credits INTO v_course_name, v_credits FROM courses where course_id = 102;
    
DBMS_OUTPUT.PUT_LINE('===============================');
DBMS_OUTPUT.PUT_LINE('Course: '||v_course_name);
DBMS_OUTPUT.PUT_LINE('Credits : '||v_credits);
DBMS_OUTPUT.PUT_LINE('Course: '||v_semester_start);
DBMS_OUTPUT.PUT_LINE('Heavy Course: '||CASE WHEN v_course_weight THEN 'TRUE' ELSE 'FALSE' END);
DBMS_OUTPUT.PUT_LINE('===============================');
END;
/

-- ===========================================
-- TASK B2: OUTPUT :FETCH: course name, instructor, credits and max_students of course_id 110 (Machine Learning) and print them, all using SELECT INTO and variables declared with %TYPE
-- Student: [GIRUMUGISHA UWURUKUNDO Leonce] | ID: [20251SEN473]
-- ===========================================
SET SERVEROUTPUT ON;

DECLARE
    v_course_name courses.course_name%TYPE;
    v_instructor courses.instructor%TYPE;
    v_credits courses.credits%TYPE;
    v_max_students courses.max_students%TYPE;
    v_seats_availability BOOLEAN;
    
BEGIN
SELECT course_name, instructor, credits, max_students 
INTO v_course_name, v_instructor, v_credits, v_max_students 
FROM courses 
WHERE course_id = 110;

v_seats_availability := v_max_students < 25;

DBMS_OUTPUT.PUT_LINE('===============================');
DBMS_OUTPUT.PUT_LINE('Course: '||v_course_name);
DBMS_OUTPUT.PUT_LINE('Instructor: '||v_instructor);
DBMS_OUTPUT.PUT_LINE('Credits: '||v_credits);
DBMS_OUTPUT.PUT_LINE('Max Students: '||v_max_students);
DBMS_OUTPUT.PUT_LINE('Seat: '|| CASE WHEN v_seats_availability THEN 'Limited seats available' ELSE 'Class is Full' END);
DBMS_OUTPUT.PUT_LINE('===============================');
END;
/

-- ===========================================
-- TASK B3: OUTPUT: fetch the full row for employee_id 22 using employees%ROWTYPE later calculate and print complete years she has worked at university
-- Student: [GIRUMUGISHA UWURUKUNDO Leonce] | ID: [20251SEN473]
-- ===========================================

SET SERVEROUTPUT ON;
DECLARE
    v_employee employees%ROWTYPE;
    v_year_worked NUMBER;
    
BEGIN
    SELECT * INTO v_employee FROM employees WHERE employee_id = 22;  
    SELECT ((EXTRACT (YEAR FROM SYSDATE))- (EXTRACT(YEAR FROM hire_date))) INTO v_year_worked FROM employees WHERE employee_id = 22;
    
    DBMS_OUTPUT.PUT_LINE('==================================');
    DBMS_OUTPUT.PUT_LINE('Full names: '||v_employee.first_name||' '||v_employee.last_name);
    DBMS_OUTPUT.PUT_LINE('Department: '||v_employee.department);
    DBMS_OUTPUT.PUT_LINE('Salary: '||v_employee.salary);
    DBMS_OUTPUT.PUT_LINE('Hire year: '||v_employee.hire_date);
    DBMS_OUTPUT.PUT_LINE('Complete years: '|| v_year_worked);
    DBMS_OUTPUT.PUT_LINE('==================================');
END;
/
-- ===========================================
-- SECTION C:   IF / ELSIF / ELSE Conditions
-- Student: [GIRUMUGISHA UWURUKUNDO Leonce] | ID: [20251SEN473]
-- ===========================================
-- TASK C1: Employee Commission Checker
-- Student: [GIRUMUGISHA UWURUKUNDO Leonce] | ID: [20251SEN473]
-- ===========================================
SET SERVEROUTPUT ON;
DECLARE
    v_commission_checker employees%ROWTYPE;
    v_commision_earnings NUMBER;
BEGIN
    SELECT *
    INTO v_commission_checker
    FROM employees
    WHERE employee_id = 1;
    

    DBMS_OUTPUT.PUT_LINE('==================================');

    IF v_commission_checker.commission_pct IS NOT NULL AND v_commission_checker.salary > 80000 THEN
        DBMS_OUTPUT.PUT_LINE('Message: High-value manager with commission');
    ELSIF v_commission_checker.commission_pct IS NOT NULL AND v_commission_checker.salary <= 80000 THEN
        DBMS_OUTPUT.PUT_LINE('Message: Manager with commission, standard tier');
    ELSIF v_commission_checker.commission_pct IS NULL AND v_commission_checker.salary > 90000 THEN
        DBMS_OUTPUT.PUT_LINE('Message: Senior employee, consider adding a commission incentive');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Message: Standard employee profile');
    END IF;
    
    
    DBMS_OUTPUT.PUT_LINE('Potential Earnings: '||(v_commission_checker.salary + (v_commission_checker.salary * (NVL(v_commission_checker.commission_pct,0)))));

    DBMS_OUTPUT.PUT_LINE('==================================');
    
END;
/
-- ===========================================
-- TASK C2:  Course Availability Check
-- Student: [GIRUMUGISHA UWURUKUNDO Leonce] | ID: [20251SEN473]
-- ===========================================
SET SERVEROUTPUT ON;
DECLARE
    v_enrollment_counter NUMBER;
    v_max_students NUMBER;
    v_point_eight NUMBER:=0.8;
    v_point_five NUMBER:=0.5;
    v_course_name courses.course_name%TYPE;    
        
BEGIN
    SELECT max_students, course_name INTO v_max_students, v_course_name FROM courses WHERE course_id = 103;
    SELECT COUNT(*) INTO v_enrollment_counter FROM enrollments e 
    LEFT JOIN courses c ON e.course_id = c.course_id
    WHERE c.course_id = 103;    
    
    DBMS_OUTPUT.PUT_LINE('===================================');
    
        DBMS_OUTPUT.PUT_LINE('Course_name: '||v_course_name);
        DBMS_OUTPUT.PUT_LINE('Maximum Capacity: '||v_max_students);
        DBMS_OUTPUT.PUT_LINE('Current Enrolled: '||v_enrollment_counter);
    
    IF v_enrollment_counter < v_max_students * v_point_five THEN
        DBMS_OUTPUT.PUT_LINE('Availability Status: Open, plenty of seats available');
    ELSIF  v_max_students * v_point_five < v_enrollment_counter AND v_enrollment_counter < v_max_students * v_point_eight THEN        
        DBMS_OUTPUT.PUT_LINE('Availability Status: Filling up, limited seats');
    ELSIF v_enrollment_counter > v_max_students * v_point_eight AND v_enrollment_counter < v_max_students THEN
        DBMS_OUTPUT.PUT_LINE('Availability Status: Almost full, enroll soon');
    ELSIF v_enrollment_counter >= v_max_students THEN
        DBMS_OUTPUT.PUT_LINE('Availability Status: FULL, enrollment closed');
    END IF;
    DBMS_OUTPUT.PUT_LINE('===================================');
END;
/
-- ===========================================
-- TASK C3:   Student Age Check
-- Student: [GIRUMUGISHA UWURUKUNDO Leonce] | ID: [20251SEN473]
-- ===========================================
SET SERVEROUTPUT ON;
DECLARE
    v_date_of_birth NUMBER;
    v_eighteen NUMBER:=18;
    v_twenty_five NUMBER:=25;
    v_enrollment_year NUMBER;
    v_first_year_cohort NUMBER:=2023;
    
BEGIN
    SELECT TRUNC(MONTHS_BETWEEN(SYSDATE, date_of_birth) / 12)  INTO v_date_of_birth FROM students WHERE student_id = 1020;    -- CHANGED
    SELECT EXTRACT(YEAR FROM enrollment_date)INTO v_enrollment_year FROM enrollments WHERE student_id = 1020; 
    

    DBMS_OUTPUT.PUT_LINE('==================================');    
    IF v_date_of_birth < v_eighteen THEN
        DBMS_OUTPUT.PUT_LINE('Minor student, parental consent required');        
    ELSIF v_date_of_birth >= v_eighteen AND v_date_of_birth <= v_twenty_five THEN   -- CHANGED
        DBMS_OUTPUT.PUT_LINE('Traditional student age');    
    ELSE DBMS_OUTPUT.PUT_LINE('Mature student, eligible for the evening program');
    END IF;    
    IF v_enrollment_year = v_first_year_cohort THEN
        DBMS_OUTPUT.PUT_LINE('First-year cohort (2023)');
    ELSE DBMS_OUTPUT.PUT_LINE('Joined in '||v_enrollment_year);   -- CHANGED
    END IF;
    DBMS_OUTPUT.PUT_LINE('==================================');    
END;
/
-- ===========================================
-- SECTION D:   CASE Statements and Expressions
-- Student: [GIRUMUGISHA UWURUKUNDO Leonce] | ID: [20251SEN473]
-- ===========================================
-- TASK D1:  Score to Grade Conversion
-- Student: [GIRUMUGISHA UWURUKUNDO Leonce] | ID: [20251SEN473]
-- ===========================================
SET SERVEROUTPUT ON;
DECLARE
    v_student enrollments%ROWTYPE;
BEGIN
    SELECT * INTO v_student FROM enrollments WHERE enrollment_id = 5;
    
    DBMS_OUTPUT.PUT_LINE('======================================');
    CASE 
        WHEN v_student.score >= 90 THEN DBMS_OUTPUT.PUT_LINE('Computed Y: A');
        WHEN v_student.score >= 80 THEN DBMS_OUTPUT.PUT_LINE('Computed Y: B');
        WHEN v_student.score >= 70 THEN DBMS_OUTPUT.PUT_LINE('Computed Y: C');
        WHEN v_student.score >= 60 THEN DBMS_OUTPUT.PUT_LINE('Computed Y: D');
        ELSE DBMS_OUTPUT.PUT_LINE('F');
    END CASE;
    
    DBMS_OUTPUT.PUT_LINE('Stored X: '||v_student.grade);
    CASE 
        WHEN v_student.score >= 90 AND v_student.grade != 'A' THEN DBMS_OUTPUT.PUT_LINE('Match: NO');
        WHEN v_student.score >= 90 AND v_student.grade = 'A' THEN DBMS_OUTPUT.PUT_LINE('Match: YES');
        
        WHEN v_student.score >= 80 AND v_student.grade != 'B' THEN DBMS_OUTPUT.PUT_LINE('Match: NO');
        WHEN v_student.score >= 80 AND v_student.grade = 'B' THEN DBMS_OUTPUT.PUT_LINE('Match: YES');
        
        WHEN v_student.score >= 70 AND v_student.grade != 'C' THEN DBMS_OUTPUT.PUT_LINE('Match: NO');
        WHEN v_student.score >= 70 AND v_student.grade = 'C' THEN DBMS_OUTPUT.PUT_LINE('Match: YES');
        
        WHEN v_student.score >= 60 AND v_student.grade != 'D' THEN DBMS_OUTPUT.PUT_LINE('Match: NO');
        WHEN v_student.score >= 60 AND v_student.grade = 'D' THEN DBMS_OUTPUT.PUT_LINE('Match: YES');
        
        WHEN v_student.score <  60 AND v_student.grade != 'F' THEN DBMS_OUTPUT.PUT_LINE('Match: NO');
        WHEN v_student.score < 60 AND v_student.grade = 'F' THEN DBMS_OUTPUT.PUT_LINE('Match: YES');
    END CASE;
    
    DBMS_OUTPUT.PUT_LINE('======================================');
    
END;
/
-- ===========================================
-- TASK D2:  Department Building Codes
-- Student: [GIRUMUGISHA UWURUKUNDO Leonce] | ID: [20251SEN473]
-- ===========================================
SET SERVEROUTPUT ON;
DECLARE
    v_department_name departments.department_name%TYPE;
    v_building_code VARCHAR(30);
    v_budget departments.budget%TYPE;
BEGIN

    SELECT department_name, budget INTO v_department_name, v_budget FROM departments WHERE department_name = 'Computer Science';
    DBMS_OUTPUT.PUT_LINE('======================================');
    CASE
        WHEN v_department_name = 'Computer Science' THEN v_building_code:= 'BLD-CS | ICT Wing';
        WHEN v_department_name = 'Mathematics' THEN v_building_code:= 'BLD-MT | Science Wing';
        WHEN v_department_name = 'Business' THEN v_building_code:= 'LD-BS | Commerce Wing';
        WHEN v_department_name = 'Engineering' THEN v_building_code:= 'BLD-EN | Technical Wing';
        WHEN v_department_name = 'Psychology' THEN v_building_code:= 'BLD-PS | Humanities Wing';
        ELSE v_building_code:= 'BLD-GN | General Wing';        
    END CASE;
    DBMS_OUTPUT.PUT_LINE('Building Code: '||v_building_code);
    DBMS_OUTPUT.PUT_LINE('Budget Status: '|| 
        CASE   
            WHEN v_budget > 600000 THEN 'Well Funded'
            WHEN v_budget > 400000 THEN 'Adequately Funded'
            WHEN v_budget <= 400000 THEN 'Underfunded'          
        END);
    DBMS_OUTPUT.PUT_LINE('======================================');
    
END;
/

-- ===========================================
-- TASK D3:  Job Title Rank
-- Student: [GIRUMUGISHA UWURUKUNDO Leonce] | ID: [20251SEN473]
-- ===========================================
SET SERVEROUTPUT ON;
DECLARE
    v_job_title employees.job_title%TYPE;
    v_employee_profile employees%ROWTYPE;
    v_rank NUMBER;
    v_rank_title VARCHAR2(20);
    v_promotion_eligibility VARCHAR2(20);
BEGIN
    SELECT job_title INTO v_job_title FROM employees WHERE employee_id = 14;
    SELECT * INTO v_employee_profile FROM employees WHERE employee_id = 14;
    
    CASE 
        WHEN v_job_title = 'Full Professor' THEN v_rank := 1; v_rank_title := 'Senior Academic';
        WHEN v_job_title = 'Associate Professor' THEN v_rank := 2; v_rank_title := 'Senior Academic';
        WHEN v_job_title = 'Assistant Professor' THEN v_rank := 3; v_rank_title := 'Senior Academic';
        WHEN v_job_title LIKE '%Developer%' OR v_job_title LIKE '%Engineer%' 
            THEN v_rank := 4; v_rank_title := 'Technical Staff';
        WHEN v_job_title LIKE '%Admin%' OR v_job_title LIKE '%Coordinator%' 
            THEN v_rank := 5; v_rank_title := 'Administrative Staff';
        ELSE  v_rank := 6; v_rank_title := 'General Staff';
    END CASE;
    
    DBMS_OUTPUT.PUT_LINE('======================================');
    DBMS_OUTPUT.PUT_LINE('Employee Names: '||v_employee_profile.first_name||' '||v_employee_profile.last_name);
    DBMS_OUTPUT.PUT_LINE('Job Title: '||v_employee_profile.job_title);
    DBMS_OUTPUT.PUT_LINE('Rank Number: '||v_rank);
    DBMS_OUTPUT.PUT_LINE('Rank Title: '||v_rank_title);
    DBMS_OUTPUT.PUT_LINE('Salary: '||v_employee_profile.salary);
    
    IF v_rank >= 2 AND v_employee_profile.salary < 100000 
        THEN v_promotion_eligibility := 'Promotion eligible';
        ELSE v_promotion_eligibility := 'Not eligible for promotion yet';
    END IF;
    
    DBMS_OUTPUT.PUT_LINE('Promotion Eligibility: '||v_promotion_eligibility);
    
    DBMS_OUTPUT.PUT_LINE('======================================');
    
END;
/
-- ===========================================
-- SECTION E:   LOOPS
-- Student: [GIRUMUGISHA UWURUKUNDO Leonce] | ID: [20251SEN473]
-- ===========================================
-- TASK E1:  Basic LOOP: Tuition Fee Calculator
-- Student: [GIRUMUGISHA UWURUKUNDO Leonce] | ID: [20251SEN473]
-- ===========================================
SET SERVEROUTPUT ON;
DECLARE
    v_course_id     NUMBER := 101;
    v_course_name   courses.course_name%TYPE;
    v_credits       courses.credits%TYPE;
    v_total_credits NUMBER := 0;
    v_total_tuition NUMBER := 0;
    c_credit_cost CONSTANT NUMBER := 150000;
        
BEGIN
    DBMS_OUTPUT.PUT_LINE('======================================');
    LOOP    
        SELECT course_name, credits INTO v_course_name, v_credits FROM courses
        WHERE course_id = v_course_id;
        
        v_total_credits := v_total_credits + v_credits;
        v_total_tuition := v_total_tuition + (v_credits * c_credit_cost);
        
        DBMS_OUTPUT.PUT_LINE('Added: '||v_course_name||'('||v_credits||') | Total: '||v_total_credits||' Credits | RWF '|| (v_total_tuition));
        
        v_course_id := v_course_id + 1;    
    EXIT WHEN v_total_credits >= 15;
    END LOOP;
    
    DBMS_OUTPUT.PUT_LINE('======================================');
    DBMS_OUTPUT.PUT_LINE('Total Credits: '||v_total_credits);
    DBMS_OUTPUT.PUT_LINE('Total Tuition: '||(v_total_tuition));
    DBMS_OUTPUT.PUT_LINE('Average Credit Cost: '||((v_total_tuition / v_total_credits)));    
    DBMS_OUTPUT.PUT_LINE('======================================');
    
END;
/
-- ===========================================
-- TASK E2:  WHILE Loop: Department Salary Report
-- Student: [GIRUMUGISHA UWURUKUNDO Leonce] | ID: [20251SEN473]
-- ===========================================
SET SERVEROUTPUT ON;
DECLARE
    CURSOR c_computer_science IS
        SELECT first_name, last_name, salary FROM employees WHERE department = 'Computer Science';

    v_emp c_computer_science%ROWTYPE;
    v_total_emp NUMBER := 0;
    v_total_salary NUMBER := 0;
    v_high_earners NUMBER := 0;
    v_low_earners NUMBER := 0;
    v_max_salary NUMBER := 0;
    v_high_paid_name VARCHAR2(100);
    v_avg_salary NUMBER := 0;
    
BEGIN
    OPEN c_computer_science;
    FETCH c_computer_science INTO v_emp;                  

    WHILE c_computer_science%FOUND LOOP
        v_total_emp    := v_total_emp + 1;
        v_total_salary := v_total_salary + v_emp.salary;

        IF v_emp.salary > 75000 THEN v_high_earners := v_high_earners + 1;
        ELSIF v_emp.salary < 65000 THEN v_low_earners := v_low_earners + 1;
        END IF;

        IF v_emp.salary > v_max_salary THEN 
            v_max_salary := v_emp.salary; 
            v_high_paid_name := v_emp.first_name || ' ' || v_emp.last_name;
        END IF;

        FETCH c_computer_science INTO v_emp;         
    END LOOP;

    CLOSE c_computer_science;

    IF v_total_emp > 0 THEN 
        v_avg_salary := v_total_salary / v_total_emp;
    END IF;

    DBMS_OUTPUT.PUT_LINE('===== Computer Science Salary Report =====');
    DBMS_OUTPUT.PUT_LINE('Total Employees: ' || v_total_emp);
    DBMS_OUTPUT.PUT_LINE('Total Salary Bill: RWF ' || v_total_salary);
    DBMS_OUTPUT.PUT_LINE('Average Salary: RWF ' || (ROUND(v_avg_salary,2)));
    DBMS_OUTPUT.PUT_LINE('High Earners (>75k): ' || v_high_earners);
    DBMS_OUTPUT.PUT_LINE('Low Earners (<65k): ' || v_low_earners);
    DBMS_OUTPUT.PUT_LINE('Highest Paid: ' || v_high_paid_name || ' - RWF '|| v_max_salary);
    DBMS_OUTPUT.PUT_LINE('=========================================');
END;
/
-- ===========================================
-- TASK E3:  FOR Loop: Academic Performance Table
-- Student: [GIRUMUGISHA UWURUKUNDO Leonce] | ID: [20251SEN473]
-- ===========================================
SET SERVEROUTPUT ON;
DECLARE
    v_first students.first_name%TYPE;
    v_last students.last_name%TYPE;
    v_gpa students.gpa%TYPE;
    v_enrolled NUMBER;
    v_label VARCHAR2(20);
    v_load VARCHAR2(20);
    v_printed NUMBER := 0;
    v_summa NUMBER := 0;
    v_magna NUMBER := 0;
    v_cum NUMBER := 0;
    v_satis NUMBER := 0;
    v_prob NUMBER := 0;
BEGIN
    FOR i IN 1001..1010 LOOP
        BEGIN
            SELECT first_name, last_name, gpa
            INTO v_first, v_last, v_gpa
            FROM students
            WHERE student_id = i;

            SELECT COUNT(*) INTO v_enrolled
            FROM enrollments
            WHERE student_id = i;

            CASE
                WHEN v_gpa >= 3.9 THEN
                    v_label := 'Summa Cum Laude';
                    v_summa := v_summa + 1;
                WHEN v_gpa >= 3.7 THEN
                    v_label := 'Magna Cum Laude';
                    v_magna := v_magna + 1;
                WHEN v_gpa >= 3.5 THEN
                    v_label := 'Cum Laude';
                    v_cum := v_cum + 1;
                WHEN v_gpa >= 3.0 THEN
                    v_label := 'Satisfactory';
                    v_satis := v_satis + 1;
                ELSE
                    v_label := 'Probation';
                    v_prob := v_prob + 1;
            END CASE;

            CASE
                WHEN v_enrolled >= 4 THEN v_load := 'Full Load';
                WHEN v_enrolled >= 2 THEN v_load := 'Normal Load';
                ELSE v_load := 'Under-enrolled';
            END CASE;

            DBMS_OUTPUT.PUT_LINE('ID:' || i
                || ' | ' || RPAD(v_first || ' ' || v_last, 18)
                || ' | GPA:' || v_gpa
                || ' | ' || RPAD(v_label, 16)
                || ' | ' || v_load);

            v_printed := v_printed + 1;

        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                DBMS_OUTPUT.PUT_LINE('ID:' || i || ' | not found');
        END;
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('=========================================');
    DBMS_OUTPUT.PUT_LINE('Students printed: ' || v_printed);
    DBMS_OUTPUT.PUT_LINE('Summa Cum Laude: ' || v_summa);
    DBMS_OUTPUT.PUT_LINE('Magna Cum Laude: ' || v_magna);
    DBMS_OUTPUT.PUT_LINE('Cum Laude: ' || v_cum);
    DBMS_OUTPUT.PUT_LINE('Satisfactory: ' || v_satis);
    DBMS_OUTPUT.PUT_LINE('Probation: ' || v_prob);
END;
/
-- ===========================================
-- SECTION F: Combined Challenge
-- Student: [GIRUMUGISHA UWURUKUNDO Leonce] | ID: [20251SEN473]
-- ===========================================
-- TASK F1
-- Student: [GIRUMUGISHA UWURUKUNDO Leonce] | ID: [20251SEN473]
-- ===========================================
SET SERVEROUTPUT ON;
DECLARE
    v_emp employees%ROWTYPE;
    v_years NUMBER;
    v_status VARCHAR2(20);
    v_grade NUMBER;
    v_raise_status VARCHAR2(20);
    v_proposed NUMBER;
    v_colleagues NUMBER := 0;
    v_dept_high NUMBER;
    v_earning_more NUMBER := 0;
BEGIN

    SELECT * INTO v_emp FROM employees WHERE employee_id = 5;

    v_years := MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12;

    IF v_years < 2 THEN v_status := 'Probationary';
    ELSIF v_years <= 5 THEN v_status := 'Confirmed';
    ELSE v_status := 'Senior Staff';
    END IF;



    CASE
        WHEN v_emp.salary < 50000 THEN v_grade := 1;
        WHEN v_emp.salary < 65000 THEN v_grade := 2;
        WHEN v_emp.salary < 80000 THEN v_grade := 3;
        WHEN v_emp.salary < 95000 THEN v_grade := 4;
        ELSE v_grade := 5;
    END CASE;

    IF v_years > 3 AND v_emp.salary < 85000 THEN
        v_raise_status := 'Raise recordommended';
        v_proposed := v_emp.salary * 1.10;
    ELSE
        v_raise_status := 'No raise due';
        v_proposed     := v_emp.salary;
    END IF;

    v_dept_high := v_emp.salary; 

    FOR record IN (SELECT salary
                FROM employees
                WHERE department = v_emp.department AND employee_id != v_emp.employee_id) 
                LOOP
                    v_colleagues := v_colleagues + 1;

                    IF record.salary > v_dept_high THEN
                       v_dept_high := record.salary;
                    END IF;

                    IF record.salary > v_emp.salary THEN
                      v_earning_more := v_earning_more + 1;
                    END IF;
                END LOOP;

    DBMS_OUTPUT.PUT_LINE('========================================');
    DBMS_OUTPUT.PUT_LINE('   EMPLOYEE PROFILE REPORT');
    DBMS_OUTPUT.PUT_LINE('   AUCA Staff recordords System');
    DBMS_OUTPUT.PUT_LINE('========================================');
    DBMS_OUTPUT.PUT_LINE('Employee: ' || v_emp.first_name || ' ' || v_emp.last_name
                         || ' (ID: ' || v_emp.employee_id || ')');
    DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp.department);
    DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_emp.job_title);
    DBMS_OUTPUT.PUT_LINE('Hire Date: ' || TO_CHAR(v_emp.hire_date, 'DD-MON-YY')
                         || ' | Years of Service: ' || TO_CHAR(v_years, 'FM990.0'));
    DBMS_OUTPUT.PUT_LINE('Service Status: ' || v_status);
    DBMS_OUTPUT.PUT_LINE('----------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_emp.salary, 'FM999,999')
                         || ' | Pay Grade: ' || v_grade);
    DBMS_OUTPUT.PUT_LINE('Raise Status: ' || v_raise_status);
    DBMS_OUTPUT.PUT_LINE('Proposed Salary: RWF ' || TO_CHAR(v_proposed, 'FM999,999'));
    DBMS_OUTPUT.PUT_LINE('----------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Dept. Colleagues: ' || v_colleagues);
    DBMS_OUTPUT.PUT_LINE('Dept. Highest Salary: RWF ' || TO_CHAR(v_dept_high, 'FM999,999'));
    DBMS_OUTPUT.PUT_LINE('Colleagues Earning More: ' || v_earning_more);
    DBMS_OUTPUT.PUT_LINE('========================================');
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('No employee with ID 5.');
END;
/
-- ===========================================
-- SECTION G: SQL
-- Student: [GIRUMUGISHA UWURUKUNDO Leonce] | ID: [20251SEN473]
-- ===========================================
-- TASK G1
-- Student: [GIRUMUGISHA UWURUKUNDO Leonce] | ID: [20251SEN473]
-- ===========================================
SELECT
    (SELECT COUNT(*) FROM employees
     WHERE department = 'Computer Science') AS "Total Employees",

    (SELECT SUM(salary) FROM employees
     WHERE department = 'Computer Science') AS "Total Salary Bill",

    (SELECT ROUND(AVG(salary), 2) FROM employees
     WHERE department = 'Computer Science') AS "Average Salary",

    (SELECT COUNT(*) FROM employees
     WHERE department = 'Computer Science' AND salary > 75000) AS "High Earners",

    (SELECT COUNT(*) FROM employees
     WHERE department = 'Computer Science' AND salary < 65000) AS "Low Earners",

    (SELECT first_name || ' ' || last_name FROM employees
     WHERE department = 'Computer Science'
       AND salary = (SELECT MAX(salary) FROM employees
                     WHERE department = 'Computer Science')
       AND ROWNUM = 1) AS "Highest Paid",

    (SELECT MAX(salary) FROM employees
     WHERE department = 'Computer Science') AS "Highest Salary"
FROM dual;