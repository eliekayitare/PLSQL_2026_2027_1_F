SET SERVEROUTPUT ON SIZE UNLIMITED;
-- ============================================
-- TASK A1(a): Department Overview
-- ============================================
-- Student: Qketzia Mpole | ID: 29027
-- ============================================
SELECT
    d.department_name,
    d.location,
    COUNT(e.employee_id) AS num_employees,
    NVL(SUM(e.salary), 0) AS total_salary_bill,
    ROUND(NVL(AVG(e.salary), 0), 2) AS avg_salary,
    (
        SELECT COUNT(*)
        FROM COURSES c
        WHERE c.department = d.department_name
    ) AS num_courses
FROM DEPARTMENTS d
LEFT JOIN EMPLOYEES e
    ON d.department_name = e.department
GROUP BY d.department_name, d.location
ORDER BY total_salary_bill DESC;

-- ============================================
-- TASK A1(b): Over-Budget Departments
-- ============================================
-- Student: Qketzia Mpole | ID: 29027
-- ============================================
SELECT
    d.department_name,
    d.budget,
    SUM(e.salary) AS total_salary_bill,
    (SUM(e.salary) - d.budget) AS amount_over_budget
FROM DEPARTMENTS d
JOIN EMPLOYEES e
    ON d.department_name = e.department
GROUP BY d.department_name, d.budget
HAVING SUM(e.salary) > d.budget;
-- ============================================
-- TASK B1: Variables and DBMS_OUTPUT
-- ============================================
-- Student: Qketzia Mpole | ID: 29027
-- ============================================
DECLARE
    v_course_title VARCHAR2(100);
    v_credit_count NUMBER(1);
    v_start_date   DATE := DATE '2024-09-01';
    v_is_heavy     BOOLEAN;
    v_heavy_status VARCHAR2(5);
BEGIN
    -- Pull a real course so the printed values come from the database
    -- rather than being typed in by hand.
    SELECT course_name, credits
    INTO v_course_title, v_credit_count
    FROM COURSES
    WHERE course_id = 101;

    -- BOOLEAN cannot be sent straight to DBMS_OUTPUT, so the flag is
    -- evaluated first and then translated into a printable string.
    v_is_heavy := (v_credit_count >= 3);

    IF v_is_heavy THEN
        v_heavy_status := 'TRUE';
    ELSE
        v_heavy_status := 'FALSE';
    END IF;

    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_title);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credit_count);
    DBMS_OUTPUT.PUT_LINE('Semester Start: ' || TO_CHAR(v_start_date, 'DD-MON-YY'));
    DBMS_OUTPUT.PUT_LINE('Heavy Course: ' || v_heavy_status);
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('Task B1: no course found with course_id = 101 - skipped.');
END;
/

-- ============================================
-- TASK B2: %TYPE and Seat Check
-- ============================================
-- Student: Qketzia Mpole | ID: 29027
-- ============================================
DECLARE
    -- %TYPE binds each variable to the column's own data type, so if the
    -- column width or type changes in the table these follow automatically
    -- and the block still compiles.
    v_name       COURSES.course_name%TYPE;
    v_instructor COURSES.instructor%TYPE;
    v_credits    COURSES.credits%TYPE;
    v_capacity   COURSES.max_students%TYPE;
BEGIN
    -- SELECT INTO moves one row of the query result into the variables.
    SELECT course_name, instructor, credits, max_students
    INTO v_name, v_instructor, v_credits, v_capacity
    FROM COURSES
    WHERE course_id = 110;

    DBMS_OUTPUT.PUT_LINE('Course: ' || v_name);
    DBMS_OUTPUT.PUT_LINE('Instructor: ' || v_instructor);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE('Max Students: ' || v_capacity);

    IF v_capacity <= 25 THEN
        DBMS_OUTPUT.PUT_LINE('Limited seats available!');
    END IF;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('Task B2: no course found with course_id = 110 - skipped.');
END;
/

-- ============================================
-- TASK B3: %ROWTYPE and Service Calculation
-- ============================================
-- Student: Qketzia Mpole | ID: 29027
-- ============================================
DECLARE
    -- %ROWTYPE gives one variable that mirrors the whole row, so a single
    -- SELECT * can replace separate queries for each column.
    v_emp_rec EMPLOYEES%ROWTYPE;
    v_h_year  NUMBER;
    v_service NUMBER;
BEGIN
    SELECT * INTO v_emp_rec
    FROM EMPLOYEES
    WHERE employee_id = 22;

    v_h_year := EXTRACT(YEAR FROM v_emp_rec.hire_date);
    -- MONTHS_BETWEEN returns months including the fraction, so dividing by 12
    -- and applying TRUNC leaves only the completed years.
    v_service := TRUNC(MONTHS_BETWEEN(SYSDATE, v_emp_rec.hire_date) / 12);

    DBMS_OUTPUT.PUT_LINE('Name: ' || v_emp_rec.first_name || ' ' || v_emp_rec.last_name);
    DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp_rec.department);
    DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_emp_rec.salary, 'FM999,999'));
    DBMS_OUTPUT.PUT_LINE('Hire Year: ' || v_h_year);
    DBMS_OUTPUT.PUT_LINE('Complete Years Worked: ' || v_service);
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('Task B3: no employee found with employee_id = 22 - skipped.');
END;
/

-- ============================================
-- TASK C1: Employee Commission Checker
-- ============================================
-- Student: Qketzia Mpole | ID: 29027
-- ============================================
DECLARE
    v_sal  EMPLOYEES.salary%TYPE;
    v_comm EMPLOYEES.commission_pct%TYPE;
    v_pay  NUMBER;
BEGIN
    SELECT salary, commission_pct
    INTO v_sal, v_comm
    FROM EMPLOYEES
    WHERE employee_id = 1;

    -- commission_pct is NULL for employees who do not earn commission, so
    -- each branch tests it explicitly rather than assuming a value.
    IF v_comm IS NOT NULL AND v_sal > 80000 THEN
        DBMS_OUTPUT.PUT_LINE('High-value manager with commission');
    ELSIF v_comm IS NOT NULL AND v_sal <= 80000 THEN
        DBMS_OUTPUT.PUT_LINE('Manager with commission, standard tier');
    ELSIF v_comm IS NULL AND v_sal > 90000 THEN
        DBMS_OUTPUT.PUT_LINE('Senior employee, consider adding a commission incentive');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Standard employee profile');
    END IF;

    v_pay := v_sal + (v_sal * NVL(v_comm, 0));
    DBMS_OUTPUT.PUT_LINE('Total Potential Earnings: RWF ' || TO_CHAR(v_pay, 'FM999,999'));
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('Task C1: no employee found with employee_id = 1 - skipped.');
END;
/

-- ============================================
-- TASK C2: Course Availability Check
-- ============================================
-- Student: Qketzia Mpole | ID: 29027
-- ============================================
DECLARE
    v_title    COURSES.course_name%TYPE;
    v_max_cap  COURSES.max_students%TYPE;
    v_enrolled NUMBER;
    v_status   VARCHAR2(60);
BEGIN
    -- Capacity comes from COURSES, the actual headcount from counting
    -- ENROLLMENTS rows, so neither figure is typed in by hand.
    SELECT course_name, max_students INTO v_title, v_max_cap
    FROM COURSES WHERE course_id = 103;

    SELECT COUNT(*) INTO v_enrolled
    FROM ENROLLMENTS WHERE course_id = 103;

    IF v_enrolled < (v_max_cap * 0.5) THEN
        v_status := 'Open, plenty of seats available';
    ELSIF v_enrolled BETWEEN (v_max_cap * 0.5) AND (v_max_cap * 0.8) THEN
        v_status := 'Filling up, limited seats';
    ELSIF v_enrolled > (v_max_cap * 0.8) AND v_enrolled < v_max_cap THEN
        v_status := 'Almost full, enroll soon';
    ELSE
        v_status := 'FULL, enrollment closed';
    END IF;

    DBMS_OUTPUT.PUT_LINE('Course: ' || v_title);
    DBMS_OUTPUT.PUT_LINE('Max Capacity: ' || v_max_cap);
    DBMS_OUTPUT.PUT_LINE('Enrolled: ' || v_enrolled);
    DBMS_OUTPUT.PUT_LINE('Status: ' || v_status);
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('Task C2: no course found with course_id = 103 - skipped.');
END;
/

-- ============================================
-- TASK C3: Student Age Check
-- ============================================
-- Student: Qketzia Mpole | ID: 29027
-- ============================================
DECLARE
    v_dob    STUDENTS.date_of_birth%TYPE;
    v_joined STUDENTS.enrollment_date%TYPE;
    v_age    NUMBER;
    v_year   NUMBER;
BEGIN
    SELECT date_of_birth, enrollment_date
    INTO v_dob, v_joined
    FROM STUDENTS WHERE student_id = 1020;

   
    v_age := TRUNC(MONTHS_BETWEEN(SYSDATE, v_dob) / 12);

    IF v_age < 18 THEN
        DBMS_OUTPUT.PUT_LINE('Minor student, parental consent required');
    ELSIF v_age BETWEEN 18 AND 25 THEN
        DBMS_OUTPUT.PUT_LINE('Traditional student age');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Mature student, eligible for the evening program');
    END IF;

   
    v_year := EXTRACT(YEAR FROM v_joined);
    IF v_year = 2023 THEN
        DBMS_OUTPUT.PUT_LINE('First-year cohort (2023)');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Joined in ' || v_year);
    END IF;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('Task C3: no student found with student_id = 1020 - skipped.');
END;
/


-- ============================================
-- TASK D1: Score to Grade Conversion
-- ============================================
-- Student: Qketzia Mpole | ID: 29027
-- ============================================
DECLARE
    v_raw_score  ENROLLMENTS.score%TYPE;
    v_db_grade   ENROLLMENTS.grade%TYPE;
    v_calc_grade VARCHAR2(20);
BEGIN
    SELECT score, grade INTO v_raw_score, v_db_grade
    FROM ENROLLMENTS WHERE enrollment_id = 5;

    -- Searched CASE: no expression after CASE, just tested conditions.
    -- The NULL test has to come first, because every other comparison
    -- against a NULL score evaluates to UNKNOWN and would fall through.
    CASE
        WHEN v_raw_score IS NULL THEN v_calc_grade := 'Not yet graded';
        WHEN v_raw_score >= 90 THEN v_calc_grade := 'A';
        WHEN v_raw_score >= 80 THEN v_calc_grade := 'B';
        WHEN v_raw_score >= 70 THEN v_calc_grade := 'C';
        WHEN v_raw_score >= 60 THEN v_calc_grade := 'D';
        ELSE v_calc_grade := 'F';
    END CASE;

    IF v_db_grade = v_calc_grade
       OR (v_db_grade IS NULL AND v_calc_grade = 'Not yet graded') THEN
        DBMS_OUTPUT.PUT_LINE('Grade match: YES');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Grade match: NO (stored ' || NVL(v_db_grade, 'NULL') || ', computed ' || v_calc_grade || ')');
    END IF;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('Task D1: no enrollment found with enrollment_id = 5 - skipped.');
END;
/

-- ============================================
-- TASK D2: Department Building Codes
-- ============================================
-- Student: Qketzia Mpole | ID: 29027
-- ============================================
DECLARE
    v_dept_info DEPARTMENTS%ROWTYPE;
    v_bld_tag   VARCHAR2(50);
    v_funding   VARCHAR2(30);
BEGIN
    SELECT * INTO v_dept_info
    FROM DEPARTMENTS
    WHERE department_name = 'Computer Science';

    -- Simple CASE: the selector is department_name and each WHEN compares
    -- it for equality against a literal.
    CASE v_dept_info.department_name
        WHEN 'Computer Science' THEN v_bld_tag := 'BLD-CS | ICT Wing';
        WHEN 'Mathematics'      THEN v_bld_tag := 'BLD-MT | Science Wing';
        WHEN 'Business'         THEN v_bld_tag := 'BLD-BS | Commerce Wing';
        WHEN 'Engineering'      THEN v_bld_tag := 'BLD-EN | Technical Wing';
        WHEN 'Psychology'       THEN v_bld_tag := 'BLD-PS | Humanities Wing';
        ELSE                         v_bld_tag := 'BLD-GN | General Wing';
    END CASE;

    -- CASE expression: evaluated immediately and the result is stored
    -- in v_funding. Ranges, so it has to be a searched CASE.
    v_funding := CASE
        WHEN v_dept_info.budget > 600000 THEN 'Well Funded'
        WHEN v_dept_info.budget BETWEEN 400000 AND 600000 THEN 'Adequately Funded'
        ELSE 'Underfunded'
    END;

    DBMS_OUTPUT.PUT_LINE('Department: ' || v_dept_info.department_name);
    DBMS_OUTPUT.PUT_LINE('Building Code: ' || v_bld_tag);
    DBMS_OUTPUT.PUT_LINE('Budget: RWF ' || TO_CHAR(v_dept_info.budget, 'FM999,999,999'));
    DBMS_OUTPUT.PUT_LINE('Budget Status: ' || v_funding);
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('Task D2: department ''Computer Science'' not found - skipped.');
END;
/

-- ============================================
-- TASK D3: Job Title Rank
-- ============================================
-- Student: Qketzia Mpole | ID: 29027
-- ============================================
DECLARE
    v_staff_rec EMPLOYEES%ROWTYPE;
    v_rank_num  NUMBER;
    v_rank_lbl  VARCHAR2(30);
BEGIN
    SELECT * INTO v_staff_rec FROM EMPLOYEES WHERE employee_id = 14;

    -- Searched CASE again, but the last two branches cannot use equality
    -- because the requirement is "any title containing" those words,
    -- so LIKE with % wildcards is used.
    CASE
        WHEN v_staff_rec.job_title = 'Full Professor' THEN
            v_rank_num := 1; v_rank_lbl := 'Senior Academic';
        WHEN v_staff_rec.job_title = 'Associate Professor' THEN
            v_rank_num := 2; v_rank_lbl := 'Mid Academic';
        WHEN v_staff_rec.job_title = 'Assistant Professor' THEN
            v_rank_num := 3; v_rank_lbl := 'Junior Academic';
        WHEN v_staff_rec.job_title LIKE '%Developer%' OR v_staff_rec.job_title LIKE '%Engineer%' THEN
            v_rank_num := 4; v_rank_lbl := 'Technical Staff';
        WHEN v_staff_rec.job_title LIKE '%Admin%' OR v_staff_rec.job_title LIKE '%Coordinator%' THEN
            v_rank_num := 5; v_rank_lbl := 'Administrative Staff';
        ELSE
            v_rank_num := 6; v_rank_lbl := 'General Staff';
    END CASE;

    DBMS_OUTPUT.PUT_LINE('Name: ' || v_staff_rec.first_name || ' ' || v_staff_rec.last_name);
    DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_staff_rec.job_title);
    DBMS_OUTPUT.PUT_LINE('Rank: ' || v_rank_num || ' (' || v_rank_lbl || ')');
    DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_staff_rec.salary, 'FM999,999'));

    IF v_rank_num <= 2 AND v_staff_rec.salary < 100000 THEN
        DBMS_OUTPUT.PUT_LINE('Promotion eligible');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Not eligible for promotion yet');
    END IF;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('Task D3: no employee found with employee_id = 14 - skipped.');
END;
/


-- ============================================
-- TASK E1: Basic LOOP - Tuition Fee Calculator
-- ============================================
-- Student: Qketzia Mpole | ID: 29027
-- ============================================
DECLARE
    v_id            COURSES.course_id%TYPE := 101;
    v_cname         COURSES.course_name%TYPE;
    v_ccred         COURSES.credits%TYPE;
    v_running_cred  NUMBER := 0;
    v_total_cost    NUMBER := 0;
    c_rate_per_cred CONSTANT NUMBER := 150000;
BEGIN
    LOOP
        BEGIN
            SELECT course_name, credits INTO v_cname, v_ccred
            FROM COURSES WHERE course_id = v_id;

            v_running_cred := v_running_cred + v_ccred;
            v_total_cost   := v_total_cost + (v_ccred * c_rate_per_cred);

            DBMS_OUTPUT.PUT_LINE('Added: ' || v_cname || ' (' || v_ccred || ') | Total: '
                || v_running_cred || ' credits | RWF ' || TO_CHAR(v_total_cost, 'FM999,999,999'));

            EXIT WHEN v_running_cred >= 15;
            v_id := v_id + 1;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                DBMS_OUTPUT.PUT_LINE('No course found at course_id = ' || v_id || ' - stopping loop.');
                EXIT;
        END;
    END LOOP;

    IF v_running_cred > 0 THEN
        DBMS_OUTPUT.PUT_LINE('Final Total Credits: ' || v_running_cred);
        DBMS_OUTPUT.PUT_LINE('Final Total Tuition: RWF ' || TO_CHAR(v_total_cost, 'FM999,999,999'));
        DBMS_OUTPUT.PUT_LINE('Average Cost per Credit: RWF ' || TO_CHAR(v_total_cost / v_running_cred, 'FM999,999.00'));
    ELSE
        DBMS_OUTPUT.PUT_LINE('No courses found from course_id = 101 onwards - nothing to total.');
    END IF;
END;
/

-- ============================================
-- TASK E2: WHILE Loop - Department Salary Report
-- ============================================
-- Student: Qketzia Mpole | ID: 29027
-- ============================================
DECLARE
    CURSOR c_cs IS
        SELECT first_name || ' ' || last_name AS full_name, salary
        FROM EMPLOYEES
        WHERE department = 'Computer Science';

    v_emp_name   VARCHAR2(100);
    v_emp_sal    EMPLOYEES.salary%TYPE;
    v_headcount  NUMBER := 0;
    v_sum_sal    NUMBER := 0;
    v_avg_sal    NUMBER := 0;
    v_hi_earners NUMBER := 0;
    v_lo_earners NUMBER := 0;
    v_max_sal    NUMBER := -1;
    v_top_paid   VARCHAR2(100);
BEGIN
    OPEN c_cs;
    FETCH c_cs INTO v_emp_name, v_emp_sal;

    -- The final FETCH raises NO_DATA_FOUND once the cursor is exhausted, which
    -- would abort the block before the report below is printed. Trap it here so
    -- an exhausted cursor is treated as normal loop termination.
    BEGIN
        WHILE c_cs%FOUND LOOP
            v_headcount := v_headcount + 1;
            v_sum_sal   := v_sum_sal + v_emp_sal;

            IF v_emp_sal > 75000 THEN
                v_hi_earners := v_hi_earners + 1;
            END IF;

            IF v_emp_sal < 65000 THEN
                v_lo_earners := v_lo_earners + 1;
            END IF;

            IF v_emp_sal > v_max_sal THEN
                v_max_sal  := v_emp_sal;
                v_top_paid := v_emp_name;
            END IF;

            FETCH c_cs INTO v_emp_name, v_emp_sal;
        END LOOP;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            NULL;
    END;

    CLOSE c_cs;

    IF v_headcount > 0 THEN
        v_avg_sal := ROUND(v_sum_sal / v_headcount, 2);
    END IF;

    DBMS_OUTPUT.PUT_LINE('===== Computer Science Salary Report =====');
    DBMS_OUTPUT.PUT_LINE('Total Employees: ' || v_headcount);
    DBMS_OUTPUT.PUT_LINE('Total Salary Bill: RWF ' || TO_CHAR(v_sum_sal, 'FM999,999,999'));
    DBMS_OUTPUT.PUT_LINE('Average Salary: RWF ' || TO_CHAR(v_avg_sal, 'FM999,999.00'));
    DBMS_OUTPUT.PUT_LINE('High Earners (>75k): ' || v_hi_earners);
    DBMS_OUTPUT.PUT_LINE('Low Earners (<65k): ' || v_lo_earners);
    DBMS_OUTPUT.PUT_LINE('Highest Paid: ' || v_top_paid || ' - RWF ' || TO_CHAR(v_max_sal, 'FM999,999'));
    DBMS_OUTPUT.PUT_LINE('==========================================');
END;
/

-- ============================================
-- TASK E3: FOR Loop - Academic Performance Table
-- ============================================
-- Student: Qketzia Mpole | ID: 29027
-- ============================================
DECLARE
    v_sname    STUDENTS.first_name%TYPE;
    v_sgpa     STUDENTS.gpa%TYPE;
    v_courses  NUMBER;
    v_honor    VARCHAR2(30);
    v_load_tag VARCHAR2(20);
    v_total_p  NUMBER := 0;

    v_summa NUMBER := 0;
    v_magna NUMBER := 0;
    v_cum   NUMBER := 0;
    v_sat   NUMBER := 0;
    v_prob  NUMBER := 0;
BEGIN
    FOR st_id IN 1001..1010 LOOP
        BEGIN
            SELECT first_name || ' ' || last_name, gpa INTO v_sname, v_sgpa
            FROM STUDENTS WHERE student_id = st_id;

            SELECT COUNT(*) INTO v_courses
            FROM ENROLLMENTS WHERE student_id = st_id;

            CASE
                WHEN v_sgpa >= 3.9 THEN v_honor := 'Summa Cum Laude'; v_summa := v_summa + 1;
                WHEN v_sgpa >= 3.7 THEN v_honor := 'Magna Cum Laude'; v_magna := v_magna + 1;
                WHEN v_sgpa >= 3.5 THEN v_honor := 'Cum Laude';       v_cum   := v_cum + 1;
                WHEN v_sgpa >= 3.0 THEN v_honor := 'Satisfactory';    v_sat   := v_sat + 1;
                ELSE                    v_honor := 'Probation';       v_prob  := v_prob + 1;
            END CASE;

            CASE
                WHEN v_courses <= 1 THEN v_load_tag := 'Under-enrolled';
                WHEN v_courses BETWEEN 2 AND 3 THEN v_load_tag := 'Normal Load';
                ELSE v_load_tag := 'Full Load';
            END CASE;

            v_total_p := v_total_p + 1;

            -- RPAD lines the columns up so the table reads as a table.
            DBMS_OUTPUT.PUT_LINE('ID:' || st_id
                || ' | ' || RPAD(v_sname, 15)
                || ' | GPA:' || TO_CHAR(v_sgpa, '0.0')
                || ' | ' || RPAD(v_honor, 18)
                || ' | ' || v_load_tag);
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                DBMS_OUTPUT.PUT_LINE('No student found with student_id = ' || st_id || ' - skipped.');
        END;
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('----------------------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Total Students Processed: ' || v_total_p);
    DBMS_OUTPUT.PUT_LINE('Summa Cum Laude: ' || v_summa || ' | Magna Cum Laude: ' || v_magna || ' | Cum Laude: ' || v_cum || ' | Satisfactory: ' || v_sat || ' | Probation: ' || v_prob);
END;
/
