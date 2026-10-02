SET SERVEROUTPUT ON
SET LINESIZE 200

-- TASK A1(a): SQL Recap - Department overview

SELECT d.department_name,
       d.location,
       COUNT(e.employee_id)             AS num_employees,
       NVL(SUM(e.salary), 0)            AS total_salary_bill,
       NVL(ROUND(AVG(e.salary), 2), 0)  AS avg_salary,
       (SELECT COUNT(*)
          FROM courses c
         WHERE c.department = d.department_name) AS num_courses
FROM departments d
LEFT JOIN employees e
       ON e.department = d.department_name
GROUP BY d.department_name, d.location
ORDER BY total_salary_bill DESC;

-- TASK A1(b): Departments over budget

SELECT d.department_name,
       d.budget,
       SUM(e.salary)            AS total_salary_bill,
       SUM(e.salary) - d.budget AS amount_over_budget
FROM departments d
JOIN employees e
  ON e.department = d.department_name
GROUP BY d.department_name, d.budget
HAVING SUM(e.salary) > d.budget;

-- TASK B1: Variables and DBMS_OUTPUT

DECLARE
    v_course_name  VARCHAR2(100) := 'Database Management Systems';  a course that exists in COURSES
    v_credits      NUMBER(1)     := 4;                              -- credits between 1 and-- 5
    v_sem_start    DATE          := DATE '2024-09-01';
    v_heavy        BOOLEAN;
BEGIN
    -- BOOLEAN is TRUE when credits are 3 or more
    v_heavy := (v_credits >= 3);

    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE('Semester Start: ' || TO_CHAR(v_sem_start, 'DD-MON-YY'));
    -- DBMS_OUTPUT cannot print a BOOLEAN, so convert it to text with CASE
    DBMS_OUTPUT.PUT_LINE('Heavy Course: ' || CASE WHEN v_heavy THEN 'TRUE' ELSE 'FALSE' END);
END;
/

-- TASK B2: SELECT INTO with %TYPE

DECLARE

    v_name        courses.course_name%TYPE;
    v_instructor  courses.instructor%TYPE;
    v_credits     courses.credits%TYPE;
    v_max         courses.max_students%TYPE;
BEGIN
    SELECT course_name, instructor, credits, max_students
      INTO v_name, v_instructor, v_credits, v_max
      FROM courses
     WHERE course_id = 110;

    DBMS_OUTPUT.PUT_LINE('Course: ' || v_name);
    DBMS_OUTPUT.PUT_LINE('Instructor: ' || v_instructor);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE('Max Students: ' || v_max);

    
    IF v_max <= 25 THEN
        DBMS_OUTPUT.PUT_LINE('Limited seats available!');
    END IF;
END;
/


-- TASK B3: %ROWTYPE

DECLARE
    v_emp        employees%ROWTYPE;  
    v_hire_year  NUMBER;
    v_years      NUMBER;
BEGIN
    SELECT * INTO v_emp FROM employees WHERE employee_id = 22;

    v_hire_year := EXTRACT(YEAR FROM v_emp.hire_date);
   
    v_years := TRUNC(MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12);

    DBMS_OUTPUT.PUT_LINE('Name: ' || v_emp.first_name || ' ' || v_emp.last_name);
    DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp.department);
    DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_emp.salary, 'FM999,999,990'));
    DBMS_OUTPUT.PUT_LINE('Hire Year: ' || v_hire_year);
    DBMS_OUTPUT.PUT_LINE('Complete Years Worked: ' || v_years);
END;
/


-- TASK C1: Employee Commission Checker (IF/ELSIF/ELSE)

DECLARE
    v_emp    employees%ROWTYPE;
    v_total  NUMBER;
BEGIN
    SELECT * INTO v_emp FROM employees WHERE employee_id = 1;


    IF v_emp.commission_pct IS NOT NULL AND v_emp.salary > 80000 THEN
        DBMS_OUTPUT.PUT_LINE('High-value manager with commission');
    ELSIF v_emp.commission_pct IS NOT NULL AND v_emp.salary <= 80000 THEN
        DBMS_OUTPUT.PUT_LINE('Manager with commission, standard tier');
    ELSIF v_emp.commission_pct IS NULL AND v_emp.salary > 90000 THEN
        DBMS_OUTPUT.PUT_LINE('Senior employee, consider adding a commission incentive');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Standard employee profile');
    END IF;

   
    v_total := v_emp.salary + (v_emp.salary * NVL(v_emp.commission_pct, 0));
    DBMS_OUTPUT.PUT_LINE('Total potential earnings: RWF ' || TO_CHAR(v_total, 'FM999,999,990.00'));
END;
/


-- TASK C2: Course Availability Check (IF/ELSIF)

DECLARE
    v_course    courses%ROWTYPE;
    v_enrolled  NUMBER;
    v_status    VARCHAR2(60);
BEGIN
    SELECT * INTO v_course FROM courses WHERE course_id = 103;

   
    SELECT COUNT(*) INTO v_enrolled FROM enrollments WHERE course_id = 103;

    
    IF v_enrolled >= v_course.max_students THEN
        v_status := 'FULL, enrollment closed';
    ELSIF v_enrolled > v_course.max_students * 0.8 THEN
        v_status := 'Almost full, enroll soon';
    ELSIF v_enrolled >= v_course.max_students * 0.5 THEN
        v_status := 'Filling up, limited seats';
    ELSE
        v_status := 'Open, plenty of seats available';
    END IF;

    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course.course_name);
    DBMS_OUTPUT.PUT_LINE('Maximum Capacity: ' || v_course.max_students);
    DBMS_OUTPUT.PUT_LINE('Current Enrollment: ' || v_enrolled);
    DBMS_OUTPUT.PUT_LINE('Status: ' || v_status);
END;
/


-- TASK C3: Student Age Check (IF/ELSIF/ELSE)

DECLARE
    v_stu  students%ROWTYPE;
    v_age  NUMBER;
BEGIN
    SELECT * INTO v_stu FROM students WHERE student_id = 1020;

    
    v_age := TRUNC(MONTHS_BETWEEN(SYSDATE, v_stu.date_of_birth) / 12);

    DBMS_OUTPUT.PUT_LINE('Student: ' || v_stu.first_name || ' ' || v_stu.last_name);
    DBMS_OUTPUT.PUT_LINE('Age: ' || v_age);

    IF v_age < 18 THEN
        DBMS_OUTPUT.PUT_LINE('Minor student, parental consent required');
    ELSIF v_age <= 25 THEN
        DBMS_OUTPUT.PUT_LINE('Traditional student age');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Mature student, eligible for the evening program');
    END IF;

    
    IF EXTRACT(YEAR FROM v_stu.enrollment_date) = 2023 THEN
        DBMS_OUTPUT.PUT_LINE('First-year cohort (2023)');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Joined in ' || EXTRACT(YEAR FROM v_stu.enrollment_date));
    END IF;
END;
/

-- TASK D1: Score to Grade Conversion (searched CASE)

DECLARE
    v_score     enrollments.score%TYPE;
    v_stored    enrollments.grade%TYPE;
    v_computed  VARCHAR2(20);
BEGIN
    SELECT score, grade INTO v_score, v_stored
      FROM enrollments
     WHERE enrollment_id = 5;

    
    CASE
        WHEN v_score IS NULL THEN v_computed := 'Not yet graded';
        WHEN v_score >= 90   THEN v_computed := 'A';
        WHEN v_score >= 80   THEN v_computed := 'B';
        WHEN v_score >= 70   THEN v_computed := 'C';
        WHEN v_score >= 60   THEN v_computed := 'D';
        ELSE v_computed := 'F';
    END CASE;

    DBMS_OUTPUT.PUT_LINE('Score: ' || NVL(TO_CHAR(v_score), 'NULL'));
    DBMS_OUTPUT.PUT_LINE('Computed grade: ' || v_computed);

    IF v_stored = v_computed THEN
        DBMS_OUTPUT.PUT_LINE('Grade match: YES');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Grade match: NO (stored ' || v_stored || ', computed ' || v_computed || ')');
    END IF;
END;
/


-- TASK D2: Department Building Codes (simple CASE + CASE expression)

DECLARE
    v_dept    departments%ROWTYPE;
    v_code    VARCHAR2(40);
    v_status  VARCHAR2(30);
BEGIN
    SELECT * INTO v_dept FROM departments WHERE department_name = 'Computer Science';


    CASE v_dept.department_name
        WHEN 'Computer Science' THEN v_code := 'BLD-CS | ICT Wing';
        WHEN 'Mathematics'      THEN v_code := 'BLD-MT | Science Wing';
        WHEN 'Business'         THEN v_code := 'BLD-BS | Commerce Wing';
        WHEN 'Engineering'      THEN v_code := 'BLD-EN | Technical Wing';
        WHEN 'Psychology'       THEN v_code := 'BLD-PS | Humanities Wing';
        ELSE v_code := 'BLD-GN | General Wing';
    END CASE;

    
    v_status := CASE
                    WHEN v_dept.budget > 600000  THEN 'Well Funded'
                    WHEN v_dept.budget >= 400000 THEN 'Adequately Funded'
                    ELSE 'Underfunded'
                END;

    DBMS_OUTPUT.PUT_LINE('Department: ' || v_dept.department_name);
    DBMS_OUTPUT.PUT_LINE('Building Code: ' || v_code);
    DBMS_OUTPUT.PUT_LINE('Budget: RWF ' || TO_CHAR(v_dept.budget, 'FM999,999,990'));
    DBMS_OUTPUT.PUT_LINE('Budget Status: ' || v_status);
END;
/

-- ===========================================
-- TASK D3: Job Title Rank (searched CASE + IF)
-- Student: Munyurangabo Manzi Sonny | ID: 20251SEN186
-- ===========================================
DECLARE
    v_emp         employees%ROWTYPE;
    v_rank        NUMBER;
    v_rank_title  VARCHAR2(30);
BEGIN
    SELECT * INTO v_emp FROM employees WHERE employee_id = 14;

    -- Searched CASE on job_title; LIKE handles "contains" rules
    CASE
        WHEN v_emp.job_title = 'Full Professor'      THEN v_rank := 1; v_rank_title := 'Senior Academic';
        WHEN v_emp.job_title = 'Associate Professor' THEN v_rank := 2; v_rank_title := 'Mid Academic';
        WHEN v_emp.job_title = 'Assistant Professor' THEN v_rank := 3; v_rank_title := 'Junior Academic';
        WHEN v_emp.job_title LIKE '%Developer%' OR v_emp.job_title LIKE '%Engineer%'
                                                     THEN v_rank := 4; v_rank_title := 'Technical Staff';
        WHEN v_emp.job_title LIKE '%Admin%' OR v_emp.job_title LIKE '%Coordinator%'
                                                     THEN v_rank := 5; v_rank_title := 'Administrative Staff';
        ELSE v_rank := 6; v_rank_title := 'General Staff';
    END CASE;

    DBMS_OUTPUT.PUT_LINE('Employee: ' || v_emp.first_name || ' ' || v_emp.last_name);
    DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_emp.job_title);
    DBMS_OUTPUT.PUT_LINE('Rank: ' || v_rank || ' (' || v_rank_title || ')');
    DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_emp.salary, 'FM999,999,990'));

    -- Rank 2 or better (1 or 2) and salary below 100,000
    IF v_rank <= 2 AND v_emp.salary < 100000 THEN
        DBMS_OUTPUT.PUT_LINE('Promotion eligible');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Not eligible for promotion yet');
    END IF;
END;
/

-- ===========================================
-- TASK E1: Basic LOOP - Tuition Fee Calculator
-- Student: Munyurangabo Manzi Sonny | ID: 20251SEN186
-- ===========================================
DECLARE
    c_rate           CONSTANT NUMBER := 150000;   -- RWF per credit
    v_next_id        courses.course_id%TYPE := 101;
    v_id             courses.course_id%TYPE;
    v_name           courses.course_name%TYPE;
    v_credits        courses.credits%TYPE;
    v_total_credits  NUMBER := 0;
    v_total_tuition  NUMBER := 0;
BEGIN
    LOOP
        -- Next existing course_id at or after v_next_id (safe if IDs have gaps)
        SELECT MIN(course_id) INTO v_id FROM courses WHERE course_id >= v_next_id;
        EXIT WHEN v_id IS NULL;                   -- no more courses

        SELECT course_name, credits INTO v_name, v_credits
          FROM courses WHERE course_id = v_id;

        v_total_credits := v_total_credits + v_credits;
        v_total_tuition := v_total_credits * c_rate;

        DBMS_OUTPUT.PUT_LINE('Added: ' || v_name || ' (' || v_credits || ') | Total: '
                             || v_total_credits || ' credits | RWF '
                             || TO_CHAR(v_total_tuition, 'FM999,999,999'));

        v_next_id := v_id + 1;
        EXIT WHEN v_total_credits >= 15;          -- stop at 15 credits or more
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('Final total: ' || v_total_credits || ' credits | RWF '
                         || TO_CHAR(v_total_tuition, 'FM999,999,999'));
    IF v_total_credits > 0 THEN
        DBMS_OUTPUT.PUT_LINE('Average cost per credit: RWF '
                             || TO_CHAR(v_total_tuition / v_total_credits, 'FM999,999,999'));
    END IF;
END;
/

-- ===========================================
-- TASK E2: WHILE Loop - Department Salary Report
-- Student: Munyurangabo Manzi Sonny | ID: 20251SEN186
-- ===========================================
DECLARE
    -- Explicit cursor over Computer Science employees
    CURSOR c_cs IS
        SELECT first_name, last_name, salary
          FROM employees
         WHERE department = 'Computer Science';

    v_row        c_cs%ROWTYPE;
    v_count      NUMBER := 0;
    v_total      NUMBER := 0;
    v_high       NUMBER := 0;   -- salary > 75,000
    v_low        NUMBER := 0;   -- salary < 65,000
    v_top_name   VARCHAR2(101);
    v_top_sal    NUMBER := -1;
BEGIN
    OPEN c_cs;
    FETCH c_cs INTO v_row;                 -- first fetch before the loop
    WHILE c_cs%FOUND LOOP
        v_count := v_count + 1;
        v_total := v_total + v_row.salary;

        IF v_row.salary > 75000 THEN v_high := v_high + 1; END IF;
        IF v_row.salary < 65000 THEN v_low  := v_low  + 1; END IF;

        -- track the highest paid employee
        IF v_row.salary > v_top_sal THEN
            v_top_sal  := v_row.salary;
            v_top_name := v_row.first_name || ' ' || v_row.last_name;
        END IF;

        FETCH c_cs INTO v_row;             -- fetch next row at the end of each pass
    END LOOP;
    CLOSE c_cs;

    DBMS_OUTPUT.PUT_LINE('===== Computer Science Salary Report =====');
    DBMS_OUTPUT.PUT_LINE('Total Employees: ' || v_count);
    DBMS_OUTPUT.PUT_LINE('Total Salary Bill: RWF ' || TO_CHAR(v_total, 'FM999,999,990'));
    IF v_count > 0 THEN
        DBMS_OUTPUT.PUT_LINE('Average Salary: RWF ' || TO_CHAR(ROUND(v_total / v_count, 2), 'FM999,999,990.00'));
    ELSE
        DBMS_OUTPUT.PUT_LINE('Average Salary: RWF 0');
    END IF;
    DBMS_OUTPUT.PUT_LINE('High Earners (>75k): ' || v_high);
    DBMS_OUTPUT.PUT_LINE('Low Earners (<65k): ' || v_low);
    DBMS_OUTPUT.PUT_LINE('Highest Paid: ' || v_top_name || ' - RWF ' || TO_CHAR(v_top_sal, 'FM999,999,990'));
    DBMS_OUTPUT.PUT_LINE('==========================================');
END;
/

-- ===========================================
-- TASK E3: FOR Loop - Academic Performance Table
-- Student: Munyurangabo Manzi Sonny | ID: 20251SEN186
-- ===========================================
DECLARE
    v_name     VARCHAR2(101);
    v_gpa      students.gpa%TYPE;
    v_enr      NUMBER;
    v_label    VARCHAR2(30);
    v_load     VARCHAR2(30);
    v_found    BOOLEAN;
    v_printed  NUMBER := 0;
    -- one counter per performance label
    v_summa NUMBER := 0; v_magna NUMBER := 0; v_cum NUMBER := 0;
    v_sat   NUMBER := 0; v_prob  NUMBER := 0;
BEGIN
    FOR i IN 1001 .. 1010 LOOP
        v_found := TRUE;
        BEGIN
            SELECT first_name || ' ' || last_name, gpa
              INTO v_name, v_gpa
              FROM students WHERE student_id = i;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN v_found := FALSE;   -- skip IDs that do not exist
        END;

        IF v_found THEN
            SELECT COUNT(*) INTO v_enr FROM enrollments WHERE student_id = i;

            -- CASE 1: performance label (and counter) from GPA
            CASE
                WHEN v_gpa >= 3.9 THEN v_label := 'Summa Cum Laude'; v_summa := v_summa + 1;
                WHEN v_gpa >= 3.7 THEN v_label := 'Magna Cum Laude'; v_magna := v_magna + 1;
                WHEN v_gpa >= 3.5 THEN v_label := 'Cum Laude';       v_cum   := v_cum + 1;
                WHEN v_gpa >= 3.0 THEN v_label := 'Satisfactory';    v_sat   := v_sat + 1;
                ELSE v_label := 'Probation'; v_prob := v_prob + 1;
            END CASE;

            -- CASE 2: course load from enrollment count
            CASE
                WHEN v_enr <= 1 THEN v_load := 'Under-enrolled';
                WHEN v_enr <= 3 THEN v_load := 'Normal Load';
                ELSE v_load := 'Full Load';
            END CASE;

            DBMS_OUTPUT.PUT_LINE('ID:' || i || ' | ' || v_name || ' | GPA:' || v_gpa
                                 || ' | ' || v_label || ' | ' || v_load);
            v_printed := v_printed + 1;
        END IF;
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('Students printed: ' || v_printed);
    DBMS_OUTPUT.PUT_LINE('Summa Cum Laude: ' || v_summa);
    DBMS_OUTPUT.PUT_LINE('Magna Cum Laude: ' || v_magna);
    DBMS_OUTPUT.PUT_LINE('Cum Laude: ' || v_cum);
    DBMS_OUTPUT.PUT_LINE('Satisfactory: ' || v_sat);
    DBMS_OUTPUT.PUT_LINE('Probation: ' || v_prob);
END;
/

-- ===========================================
-- TASK F1: Employee Profile Report (combined challenge)
-- Student: Munyurangabo Manzi Sonny | ID: 20251SEN186
-- ===========================================
DECLARE
    v_emp          employees%ROWTYPE;
    v_years        NUMBER;
    v_service      VARCHAR2(20);
    v_grade        NUMBER;
    v_raise        VARCHAR2(30);
    v_proposed     VARCHAR2(20);
    v_colleagues   NUMBER := 0;
    v_max_sal      NUMBER := 0;
    v_earn_more    NUMBER := 0;
BEGIN
    -- STEP 1: Profile (full row with %ROWTYPE)
    SELECT * INTO v_emp FROM employees WHERE employee_id = 5;
    v_years := MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12;

    IF v_years < 2 THEN
        v_service := 'Probationary';
    ELSIF v_years <= 5 THEN
        v_service := 'Confirmed';
    ELSE
        v_service := 'Senior Staff';
    END IF;

    -- STEP 2: Salary analysis
    -- Pay grade ranges (my design): grade 1 < 50,000 | grade 2 < 65,000 |
    -- grade 3 < 80,000 | grade 4 < 100,000 | grade 5 >= 100,000
    v_grade := CASE
                   WHEN v_emp.salary < 50000  THEN 1
                   WHEN v_emp.salary < 65000  THEN 2
                   WHEN v_emp.salary < 80000  THEN 3
                   WHEN v_emp.salary < 100000 THEN 4
                   ELSE 5
               END;

    IF v_years > 3 AND v_emp.salary < 85000 THEN
        v_raise    := 'Raise recommended';
        v_proposed := TO_CHAR(v_emp.salary * 1.10, 'FM999,999');
    ELSE
        v_raise    := 'No raise due';
        v_proposed := 'N/A';
    END IF;

    -- STEP 3: Department summary with a FOR loop over the department's employees
    FOR r IN (SELECT employee_id, salary
                FROM employees
               WHERE department = v_emp.department) LOOP
        IF r.salary > v_max_sal THEN
            v_max_sal := r.salary;               -- highest salary in the department
        END IF;
        IF r.employee_id <> v_emp.employee_id THEN
            v_colleagues := v_colleagues + 1;    -- colleagues exclude Tom himself
            IF r.salary > v_emp.salary THEN
                v_earn_more := v_earn_more + 1;  -- colleagues earning more than Tom
            END IF;
        END IF;
    END LOOP;

    -- STEP 4: Report
    DBMS_OUTPUT.PUT_LINE('========================================');
    DBMS_OUTPUT.PUT_LINE(' EMPLOYEE PROFILE REPORT');
    DBMS_OUTPUT.PUT_LINE(' AUCA Staff Records System');
    DBMS_OUTPUT.PUT_LINE('========================================');
    DBMS_OUTPUT.PUT_LINE('Employee: ' || v_emp.first_name || ' ' || v_emp.last_name
                         || ' (ID: ' || v_emp.employee_id || ')');
    DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp.department);
    DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_emp.job_title);
    DBMS_OUTPUT.PUT_LINE('Hire Date: ' || TO_CHAR(v_emp.hire_date, 'DD-MON-YY')
                         || ' | Years of Service: ' || TO_CHAR(v_years, 'FM990.0'));
    DBMS_OUTPUT.PUT_LINE('Service Status: ' || v_service);
    DBMS_OUTPUT.PUT_LINE('----------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_emp.salary, 'FM999,999')
                         || ' | Pay Grade: ' || v_grade);
    DBMS_OUTPUT.PUT_LINE('Raise Status: ' || v_raise);
    DBMS_OUTPUT.PUT_LINE('Proposed Salary: RWF ' || v_proposed);
    DBMS_OUTPUT.PUT_LINE('----------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Dept. Colleagues: ' || v_colleagues);
    DBMS_OUTPUT.PUT_LINE('Dept. Highest Salary: RWF ' || TO_CHAR(v_max_sal, 'FM999,999'));
    DBMS_OUTPUT.PUT_LINE('Colleagues Earning More: ' || v_earn_more);
    DBMS_OUTPUT.PUT_LINE('========================================');
END;
/

-- ===========================================
-- TASK G1: Plain SQL equivalent of the E2 report
-- Student: Munyurangabo Manzi Sonny | ID: 20251SEN186
-- ===========================================
-- COUNT(CASE ...) counts only the rows matching the condition.
-- KEEP (DENSE_RANK LAST ORDER BY salary) picks the name of the highest-paid employee.
SELECT COUNT(*)                         AS total_employees,
       SUM(salary)                      AS total_salary_bill,
       ROUND(AVG(salary), 2)            AS average_salary,
       COUNT(CASE WHEN salary > 75000 THEN 1 END) AS high_earners,
       COUNT(CASE WHEN salary < 65000 THEN 1 END) AS low_earners,
       MAX(first_name || ' ' || last_name)
           KEEP (DENSE_RANK LAST ORDER BY salary) AS highest_paid_name,
       MAX(salary)                      AS highest_paid_salary
FROM employees
WHERE department = 'Computer Science';
