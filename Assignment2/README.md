
# Section A: 

## A1(a). Department Summary Report
# SQL Query Used
```sql
SELECT d.department_name, d.location, COUNT(e.employee_id) AS
number_of_employees, NVL(SUM(e.salary), 0) AS
total_salary_bill, ROUND(NVL(AVG(e.salary), 0), 2) AS average_salary,
(SELECT COUNT(*) FROM courses c WHERE c.department = d.department_name) AS
number_of_courses
FROM departments d
LEFT JOIN employees e ON e.department = d.department_name
GROUP BY d.department_name, d.location
ORDER BY total_salary_bill DESC;
```
# Approach Used

I used plain SQL, I started from the `DEPARTMENTS` table because every department needed to appear, including departments without employees.
I used a `LEFT JOIN` with `EMPLOYEES`. I used `COUNT`, `SUM`, and `AVG` for the employee statistics. `NVL` was used to display zero instead of `NULL`, and `ROUND` was used for the average salary.
For the course count, I used a correlated subquery:
```sql
(SELECT COUNT(*)
 FROM courses c
 WHERE c.department = d.department_name)
```
Finally, I used `GROUP BY` and ordered the results by total salary bill in descending order.

# Lessons Learned

I learned how the choice of JOIN affects the records returned by a query. A `LEFT JOIN` is useful when all records from the main table must remain in the result.
I also learned how `NVL` handles `NULL` values and how aggregate functions work together with `GROUP BY`.
I learned that a correlated subquery can calculate information for each row of the main query without directly joining another table.

# Challenges Faced

One challenge was making sure departments without employees were still displayed. An inner join would have removed those departments.
Another challenge was avoiding incorrect aggregate results when employee and course records are both related to the same department. Using the correlated subquery for courses helped avoid row multiplication.

## A1(b). Departments Over Budget
# SQL Query Used
```sql
SELECT d.department_name, d.budget,
SUM(e.salary) AS total_salary_bill,
SUM(e.salary) - d.budget AS amount_over_budget
FROM departments d
JOIN employees e
ON e.department = d.department_name
GROUP BY d.department_name, d.budget
HAVING SUM(e.salary) > d.budget;
```

# Approach Used

I joined the `DEPARTMENTS` and `EMPLOYEES` tables using the department name.
I grouped the employees by department and budget and used `SUM(e.salary)` to calculate the total salary bill.
I calculated the amount over budget by subtracting the budget from the total salary bill.
I used `HAVING` because the condition depends on an aggregate function.

# Lessons Learned

I learned the difference between `WHERE` and `HAVING`. `WHERE` filters rows before grouping, while `HAVING` filters groups after aggregate calculations.
I also learned how to compare an aggregate value with another column from the grouped result.

# Challenges Faced

The main challenge was understanding why the salary condition needed to be placed in `HAVING` instead of `WHERE`.
I also needed to make sure that the amount over budget was calculated in the correct direction:
```sql
SUM(e.salary) - d.budget
```

## Section B: Variables, %TYPE, %ROWTYPE and DBMS_OUTPUT
# B1. Course Variables
# PL/SQL Block Used

```sql
SET SERVEROUTPUT ON;

DECLARE
    v_course_name VARCHAR2(100) := 'Database Management Systems';
    v_credits NUMBER(1) := 4;
    v_semester_start DATE := DATE '2024-09-01';
    v_heavy_course BOOLEAN;
    v_heavy_text VARCHAR2(5);

BEGIN
    IF v_credits >= 3 THEN
        v_heavy_course := TRUE;
        v_heavy_text := 'TRUE';
    ELSE
        v_heavy_course := FALSE;
        v_heavy_text := 'FALSE';
    END IF;

    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE('Semester Start: ' ||
        TO_CHAR(v_semester_start, 'DD-MON-YY'));
    DBMS_OUTPUT.PUT_LINE('Heavy Course: ' || v_heavy_text);
END;
/
```
# Approach Used

I declared variables for the course name, credits, semester start date, and heavy-course condition.
Because Oracle does not directly print a Boolean value using `DBMS_OUTPUT.PUT_LINE`, I created `v_heavy_text` and assigned either `TRUE` or `FALSE` to it.
I used an `IF` statement to determine whether the course had at least three credits.

# Lessons Learned

I learned how to declare and initialise variables in an anonymous PL/SQL block.
I also learned that Boolean values need to be converted to text before displaying them with `DBMS_OUTPUT`.
The `TO_CHAR` function helped me format the date in the required `DD-MON-YY` format.

# Challenges Faced

The main challenge was displaying the Boolean result. I solved this by using a separate text variable.

## B2. SELECT INTO and %TYPE

# PL/SQL Block Used

```sql
SET SERVEROUTPUT ON;

DECLARE
    v_course_name courses.course_name%TYPE;
    v_instructor courses.instructor%TYPE;
    v_credits courses.credits%TYPE;
    v_max_students courses.max_students%TYPE;

BEGIN
    SELECT course_name, instructor, credits, max_students
    INTO v_course_name, v_instructor, v_credits, v_max_students
    FROM courses
    WHERE course_id = 110;

    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Instructor: ' || v_instructor);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE('Maximum Students: ' || v_max_students);

    IF v_max_students <= 25 THEN
        DBMS_OUTPUT.PUT_LINE('Limited seats available!');
    END IF;
END;
/
```
# Approach Used

I used `%TYPE` so that the variables would have the same data types as the corresponding columns in the `COURSES` table.
I used `SELECT INTO` to retrieve the course information for course ID 110.
After storing the values in variables, I printed them and used an `IF` statement to check whether the maximum number of students was 25 or less.

# Lessons Learned

I learned that `%TYPE` allows a PL/SQL variable to inherit the data type of a database column.
I also learned how `SELECT INTO` retrieves database values directly into PL/SQL variables.

# Challenges Faced

The important part was making sure the number of variables matched the columns selected by the `SELECT INTO` statement.

## B3. %ROWTYPE and Employee Information

# PL/SQL Block Used

```sql
SET SERVEROUTPUT ON;

DECLARE
    v_employee employees%ROWTYPE;
    v_complete_years NUMBER;

BEGIN
    SELECT *
    INTO v_employee
    FROM employees
    WHERE employee_id = 22;

    v_complete_years :=
        TRUNC(MONTHS_BETWEEN(SYSDATE, v_employee.hire_date) / 12);

    DBMS_OUTPUT.PUT_LINE('Full Name: ' ||
        v_employee.first_name || ' ' || v_employee.last_name);

    DBMS_OUTPUT.PUT_LINE('Department: ' || v_employee.department);
    DBMS_OUTPUT.PUT_LINE('Salary: ' || v_employee.salary);

    DBMS_OUTPUT.PUT_LINE('Hire Year: ' ||
        EXTRACT(YEAR FROM v_employee.hire_date));

    DBMS_OUTPUT.PUT_LINE('Complete Years Worked: ' ||
        v_complete_years);
END;
/
```

# Approach Used

I used `%ROWTYPE` to create one record variable containing the structure of an entire row from the `EMPLOYEES` table.
I selected employee 22 into that record and then accessed individual fields such as `first_name`, `last_name`, `department`, `salary`, and `hire_date`.
I calculated complete years worked using `MONTHS_BETWEEN`, divided by 12, and used `TRUNC` to remove incomplete years.

# Lessons Learned

I learned the difference between `%TYPE` and `%ROWTYPE`.
`%TYPE` is useful for one variable based on one column, while `%ROWTYPE` can represent an entire table row.
I also learned how `EXTRACT` can obtain the year from a date.

# Challenges Faced

The main challenge was understanding how to access individual columns from a `%ROWTYPE` variable using dot notation.

## Section C: IF / ELSIF / ELSE Conditions

# C1. Employee Commission and Earnings

# PL/SQL Block Used

```sql
SET SERVEROUTPUT ON;

DECLARE
    v_salary employees.salary%TYPE;
    v_commission_pct employees.commission_pct%TYPE;
    v_total_earnings NUMBER;

BEGIN
    SELECT salary, commission_pct
    INTO v_salary, v_commission_pct
    FROM employees
    WHERE employee_id = 1;

    IF v_commission_pct IS NOT NULL AND v_salary > 80000 THEN
        DBMS_OUTPUT.PUT_LINE('High-value manager with commission');

    ELSIF v_commission_pct IS NOT NULL AND v_salary <= 80000 THEN
        DBMS_OUTPUT.PUT_LINE('Manager with commission, standard tier');

    ELSIF v_commission_pct IS NULL AND v_salary > 90000 THEN
        DBMS_OUTPUT.PUT_LINE(
            'Senior employee, consider adding a commission incentive');

    ELSE
        DBMS_OUTPUT.PUT_LINE('Standard employee profile');
    END IF;

    v_total_earnings :=
        v_salary + (v_salary * NVL(v_commission_pct, 0));

    DBMS_OUTPUT.PUT_LINE(
        'Total potential earnings: ' || v_total_earnings);
END;
/
```
# Approach Used

I first selected the employee's salary and commission percentage into PL/SQL variables.
I then used `IF`, `ELSIF`, and `ELSE` to classify the employee based on salary and commission.
For total potential earnings, I used the salary plus salary multiplied by the commission percentage. I used `NVL` to treat a missing commission as zero.

# Lessons Learned

I learned how multiple conditions can be evaluated using `IF`, `ELSIF`, and `ELSE`.
I also learned that `NULL` values must be handled carefully when performing calculations.

# Challenges Faced

The main challenge was making sure the commission condition checked both whether commission existed and the employee's salary range.

## C2. Course Availability

# PL/SQL Block Used

```sql
SET SERVEROUTPUT ON;

DECLARE
    v_course_name courses.course_name%TYPE;
    v_max_students courses.max_students%TYPE;
    v_enrolled NUMBER;
    v_status VARCHAR2(100);

BEGIN
    SELECT course_name, max_students
    INTO v_course_name, v_max_students
    FROM courses
    WHERE course_id = 103;

    SELECT COUNT(*)
    INTO v_enrolled
    FROM enrollments
    WHERE course_id = 103;

    IF v_enrolled < v_max_students * 0.5 THEN
        v_status := 'Open, plenty of seats available';

    ELSIF v_enrolled <= v_max_students * 0.8 THEN
        v_status := 'Filling up, limited seats';

    ELSIF v_enrolled < v_max_students THEN
        v_status := 'Almost full, enroll soon';

    ELSE
        v_status := 'FULL, enrollment closed';
    END IF;

    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Maximum Capacity: ' || v_max_students);
    DBMS_OUTPUT.PUT_LINE('Current Enrollment: ' || v_enrolled);
    DBMS_OUTPUT.PUT_LINE('Availability: ' || v_status);
END;
/
```

# Approach Used

I retrieved the course name and maximum capacity from `COURSES`.
I then counted the number of enrollments for course 103 using `COUNT(*)`.
I compared the current enrollment with percentages of the maximum capacity and assigned an availability message using `IF`, `ELSIF`, and `ELSE`.

# Lessons Learned

I learned how database values can be combined with percentages inside conditional statements.
I also learned how the order of `ELSIF` conditions affects the final result.

# Challenges Faced

The challenge was making the conditions cover the different enrollment ranges without overlapping incorrectly.

## C3. Student Age and Cohort

# PL/SQL Block Used

```sql
SET SERVEROUTPUT ON;

DECLARE
    v_first_name students.first_name%TYPE;
    v_last_name students.last_name%TYPE;
    v_date_of_birth students.date_of_birth%TYPE;
    v_enrollment_date students.enrollment_date%TYPE;
    v_age NUMBER;
    v_year NUMBER;

BEGIN
    SELECT first_name, last_name, date_of_birth, enrollment_date
    INTO v_first_name, v_last_name, v_date_of_birth, v_enrollment_date
    FROM students
    WHERE student_id = 1020;

    v_age :=
        TRUNC(MONTHS_BETWEEN(SYSDATE, v_date_of_birth) / 12);

    DBMS_OUTPUT.PUT_LINE(
        'Student: ' || v_first_name || ' ' || v_last_name);

    DBMS_OUTPUT.PUT_LINE('Age: ' || v_age);

    IF v_age < 18 THEN
        DBMS_OUTPUT.PUT_LINE(
            'Minor student, parental consent required');

    ELSIF v_age <= 25 THEN
        DBMS_OUTPUT.PUT_LINE('Traditional student age');

    ELSE
        DBMS_OUTPUT.PUT_LINE(
            'Mature student, eligible for the evening program');
    END IF;

    v_year := EXTRACT(YEAR FROM v_enrollment_date);

    IF v_year = 2023 THEN
        DBMS_OUTPUT.PUT_LINE('First-year cohort (2023)');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Joined in ' || v_year);
    END IF;
END;
/
```

### Approach Used

I selected the student's personal and enrollment information from the `STUDENTS` table.
I calculated the whole number of years using `MONTHS_BETWEEN`, divided by 12, and `TRUNC`.
I used one conditional structure for age classification and a separate `IF` statement for the enrollment year.

# Lessons Learned

I learned how to calculate a person's age in complete years using Oracle date functions.
I also learned that separate conditions can be used for different classifications in the same PL/SQL block.

# Challenges Faced

The main challenge was calculating the age using the current database date rather than simply subtracting the years.

## Section D: Conditional Statements

# D1. Stored Grade and Computed Grade

# PL/SQL Block Used

```sql
SET SERVEROUTPUT ON;

DECLARE
    v_score enrollments.score%TYPE;
    v_stored_grade enrollments.grade%TYPE;
    v_computed_grade VARCHAR2(20);

BEGIN
    SELECT score, grade
    INTO v_score, v_stored_grade
    FROM enrollments
    WHERE enrollment_id = 5;

    v_computed_grade :=
        CASE
            WHEN v_score >= 90 THEN 'A'
            WHEN v_score >= 80 THEN 'B'
            WHEN v_score >= 70 THEN 'C'
            WHEN v_score >= 60 THEN 'D'
            WHEN v_score < 60 THEN 'F'
            ELSE 'Not yet graded'
        END;

    DBMS_OUTPUT.PUT_LINE('Score: ' || v_score);
    DBMS_OUTPUT.PUT_LINE('Stored Grade: ' || v_stored_grade);
    DBMS_OUTPUT.PUT_LINE('Computed Grade: ' || v_computed_grade);

    IF v_stored_grade = v_computed_grade THEN
        DBMS_OUTPUT.PUT_LINE('Grade match: YES');
    ELSE
        DBMS_OUTPUT.PUT_LINE(
            'Grade match: NO (stored ' || v_stored_grade ||
            ', computed ' || v_computed_grade || ')');
    END IF;
END;
/
```

# Approach Used

I selected the score and stored grade for enrollment 5.
I used a searched `CASE` expression to calculate the grade from the score.
After calculating the grade, I compared the computed grade with the stored grade using an `IF` statement.

# Lessons Learned

I learned how a searched `CASE` expression can replace several conditional checks when different ranges need different results.
I also learned how `NULL` affects comparisons and calculations.

# Challenges Faced

During testing, enrollment ID 5 initially contained `NULL` values for both the score and grade. The output was:

text
Score:
Stored Grade:
Computed Grade: Not yet graded
Grade match: NO (stored , computed Not yet graded)

I checked the actual record using:
```sql
SELECT enrollment_id, student_id, course_id, score, grade
FROM enrollments
WHERE enrollment_id = 5;
```
The record showed:
```text
5  1001  103  NULL  NULL
```
This was different from the intended test data for the question. I therefore had to inspect the database record before continuing with the grade comparison.
The record was corrected using:
```sql
UPDATE enrollments
SET student_id = 1002,
    course_id = 104,
    score = 80.0,
    grade = 'B'
WHERE enrollment_id = 5;

COMMIT;
```
This testing process helped me understand the importance of checking the actual database data when a PL/SQL result does not match the expected result.

## D2. Department Building Code and Budget Status

# PL/SQL Block Used

```sql
SET SERVEROUTPUT ON;

DECLARE
    v_department_name departments.department_name%TYPE;
    v_budget departments.budget%TYPE;
    v_building_code VARCHAR2(50);
    v_budget_status VARCHAR2(30);

BEGIN
    SELECT department_name, budget
    INTO v_department_name, v_budget
    FROM departments
    WHERE department_name = 'Computer Science';

    v_building_code :=
        CASE v_department_name
            WHEN 'Computer Science' THEN 'BLD-CS | ICT Wing'
            WHEN 'Mathematics' THEN 'BLD-MT | Science Wing'
            WHEN 'Business' THEN 'BLD-BS | Commerce Wing'
            WHEN 'Engineering' THEN 'BLD-EN | Technical Wing'
            WHEN 'Psychology' THEN 'BLD-PS | Humanities Wing'
            ELSE 'BLD-GN | General Wing'
        END;

    v_budget_status :=
        CASE
            WHEN v_budget > 600000 THEN 'Well Funded'
            WHEN v_budget >= 400000 THEN 'Adequately Funded'
            ELSE 'Underfunded'
        END;

    DBMS_OUTPUT.PUT_LINE('Department: ' || v_department_name);
    DBMS_OUTPUT.PUT_LINE('Budget: ' || v_budget);
    DBMS_OUTPUT.PUT_LINE('Building Code: ' || v_building_code);
    DBMS_OUTPUT.PUT_LINE('Budget Status: ' || v_budget_status);
END;
/
```
# Approach Used

I selected the Computer Science department and its budget.
I used a simple `CASE` expression to assign a building code based on the department name.
I then used a searched `CASE` expression to classify the budget into three categories.

# Lessons Learned

I learned the difference between a simple `CASE` expression and a searched `CASE` expression.
The simple `CASE` compares one expression with different values, while the searched `CASE` evaluates conditions.

# Challenges Faced
The main challenge was making sure the correct CASE type was used for each requirement.
# Verification

My tested output was:

```text
Department: Computer Science
Budget: 750000
Building Code: BLD-CS | ICT Wing
Budget Status: Well Funded
PL/SQL procedure successfully completed.
```
## D3. Employee Rank and Promotion

# PL/SQL Block Used
```sql
SET SERVEROUTPUT ON;

DECLARE
    v_employee employees%ROWTYPE;
    v_rank_number NUMBER;
    v_rank_title VARCHAR2(50);

BEGIN
    SELECT *
    INTO v_employee
    FROM employees
    WHERE employee_id = 14;

    v_rank_number :=
        CASE v_employee.job_title
            WHEN 'Full Professor' THEN 1
            WHEN 'Associate Professor' THEN 2
            WHEN 'Assistant Professor' THEN 3
            WHEN 'Developer' THEN 4
            WHEN 'Engineer' THEN 4
            WHEN 'Admin' THEN 5
            WHEN 'Coordinator' THEN 5
            ELSE 6
        END;

    v_rank_title :=
        CASE v_rank_number
            WHEN 1 THEN 'Senior Academic'
            WHEN 2 THEN 'Mid Academic'
            WHEN 3 THEN 'Junior Academic'
            WHEN 4 THEN 'Technical Staff'
            WHEN 5 THEN 'Administrative Staff'
            ELSE 'General Staff'
        END;

    DBMS_OUTPUT.PUT_LINE(
        'Employee: ' || v_employee.first_name || ' ' ||
        v_employee.last_name);

    DBMS_OUTPUT.PUT_LINE(
        'Job Title: ' || v_employee.job_title);

    DBMS_OUTPUT.PUT_LINE(
        'Rank Number: ' || v_rank_number);

    DBMS_OUTPUT.PUT_LINE(
        'Rank Title: ' || v_rank_title);

    DBMS_OUTPUT.PUT_LINE(
        'Salary: ' || v_employee.salary);

    IF v_rank_number <= 2 AND v_employee.salary < 100000 THEN
        DBMS_OUTPUT.PUT_LINE('Eligible for promotion');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Not eligible for promotion yet');
    END IF;
END;
/
```
### Approach Used

I retrieved the complete employee record using `%ROWTYPE`.
I used a `CASE` expression to assign a rank number based on the employee's job title. A second `CASE` expression converted the rank number into a rank title.
Finally, I used an `IF` statement to determine promotion eligibility based on rank and salary.

# Lessons Learned

I learned how different conditional structures can be combined in one PL/SQL program.
I also learned how `%ROWTYPE` can make it easier to work with several columns from the same employee record.

# Challenges Faced

The challenge was making sure the job-title conditions matched the correct rank numbers and that the promotion condition used both required conditions.

# Section E: Loops

## E1. Basic LOOP Tuition Fee Calculator
# PL/SQL Block Used

```sql
SET SERVEROUTPUT ON;

DECLARE
    v_course_id courses.course_id%TYPE := 101;
    v_course_name courses.course_name%TYPE;
    v_credits courses.credits%TYPE;
    v_total_credits NUMBER := 0;
    v_total_tuition NUMBER := 0;
    c_tuition_per_credit CONSTANT NUMBER := 150000;

BEGIN
    LOOP
        SELECT course_name, credits
        INTO v_course_name, v_credits
        FROM courses
        WHERE course_id = v_course_id;

        v_total_credits := v_total_credits + v_credits;

        v_total_tuition :=
            v_total_tuition + (v_credits * c_tuition_per_credit);

        DBMS_OUTPUT.PUT_LINE(
            'Added: ' || v_course_name || ' (' || v_credits || ')' ||
            ' | Total: ' || v_total_credits ||
            ' credits | RWF ' ||
            TO_CHAR(v_total_tuition, 'FM999,999,999'));

        EXIT WHEN v_total_credits >= 15;

        v_course_id := v_course_id + 1;
    END LOOP;

    DBMS_OUTPUT.PUT_LINE(
        'Final Total: ' || v_total_credits || ' credits');

    DBMS_OUTPUT.PUT_LINE(
        'Final Tuition: RWF ' ||
        TO_CHAR(v_total_tuition, 'FM999,999,999'));

    DBMS_OUTPUT.PUT_LINE(
        'Average Cost per Credit: RWF ' ||
        TO_CHAR(v_total_tuition / v_total_credits,
        'FM999,999,999'));
END;
/
```
# Approach Used

I started with course ID 101 and used a basic `LOOP`.
For each course, I selected the course name and number of credits. I added the credits to the running total and calculated tuition using RWF 150,000 per credit.
The loop stops when the total credits reach or pass 15.

# Lessons Learned

I learned how a basic PL/SQL `LOOP` works with `EXIT WHEN`.
I also learned how a running total can be updated during every iteration.
# Challenges Faced

The main challenge was controlling when the loop should stop. The condition needed to be checked after adding the current course so that the final total could be 15 or greater.
## E2. WHILE Loop Department Salary Report

### PL/SQL Block Used

```sql
SET SERVEROUTPUT ON;

DECLARE

    CURSOR c_employees IS

        SELECT first_name, last_name, salary

        FROM employees

        WHERE department = 'Computer Science'

        ORDER BY employee_id;

    v_first_name employees.first_name%TYPE;

    v_last_name employees.last_name%TYPE;

    v_salary employees.salary%TYPE;

    v_total_employees NUMBER := 0;

    v_total_salary NUMBER := 0;

    v_high_earners NUMBER := 0;

    v_low_earners NUMBER := 0;

    v_highest_salary NUMBER := 0;

    v_highest_name VARCHAR2(100);

BEGIN

    OPEN c_employees;

    FETCH c_employees
    INTO v_first_name, v_last_name, v_salary;

    WHILE c_employees%FOUND LOOP

        v_total_employees := v_total_employees + 1;

        v_total_salary :=

            v_total_salary + v_salary;

        IF v_salary > 75000 THEN

            v_high_earners := v_high_earners + 1;

        END IF;

        IF v_salary < 65000 THEN

            v_low_earners := v_low_earners + 1;

        END IF;

        IF v_salary > v_highest_salary THEN

            v_highest_salary := v_salary;

            v_highest_name :=

                v_first_name || ' ' || v_last_name;

        END IF;

        FETCH c_employees
        INTO v_first_name, v_last_name, v_salary;

    END LOOP;

    CLOSE c_employees;

    DBMS_OUTPUT.PUT_LINE(

        '===== Computer Science Salary Report =====');

    DBMS_OUTPUT.PUT_LINE(

        'Total Employees: ' || v_total_employees);

    DBMS_OUTPUT.PUT_LINE(

        'Total Salary Bill: RWF ' ||

        TO_CHAR(v_total_salary, 'FM999,999,999'));

    DBMS_OUTPUT.PUT_LINE(

        'Average Salary: RWF ' ||

        TO_CHAR(v_total_salary / v_total_employees,

        'FM999,999,999.00'));

    DBMS_OUTPUT.PUT_LINE(

        'High Earners (>75k): ' || v_high_earners);

    DBMS_OUTPUT.PUT_LINE(

        'Low Earners (<65k): ' || v_low_earners);

    DBMS_OUTPUT.PUT_LINE(

        'Highest Paid: ' || v_highest_name ||

        ' - RWF ' ||

        TO_CHAR(v_highest_salary, 'FM999,999,999'));

    DBMS_OUTPUT.PUT_LINE(

        '==========================================');

END;
/
```
# Approach Used
 
I created a cursor to retrieve the Computer Science employees in employee ID order.
I opened the cursor and fetched the first employee. The `WHILE` loop then processed each employee while the cursor still had a row available.
For every employee, I updated the total employee count and total salary. I also checked whether the employee was a high earner or low earner and compared the salary with the current highest salary.
After processing each employee, I used another `FETCH` to get the next employee.

# Lessons Learned

I learned how an explicit cursor can be used with a `WHILE` loop to process database records one by one.
I also learned how cursor attributes such as `%FOUND` can control a loop and how running totals can be calculated while processing records.

# Challenges Faced
The main challenge was understanding where to place the `FETCH` statements. The first `FETCH` gets the first employee before the `WHILE` loop, and the second `FETCH` gets the next employee at the end of each iteration.

## E3. Numeric FOR Loop Student Performance Report

# PL/SQL Block Used
```sql
SET SERVEROUTPUT ON;

DECLARE
    v_first_name students.first_name%TYPE;
    v_last_name students.last_name%TYPE;
    v_gpa students.gpa%TYPE;
    v_enrollment_count NUMBER;

    v_performance VARCHAR2(30);
    v_load VARCHAR2(30);

    v_students_printed NUMBER := 0;
    v_summa NUMBER := 0;
    v_magna NUMBER := 0;
    v_cum_laude NUMBER := 0;
    v_satisfactory NUMBER := 0;
    v_probation NUMBER := 0;

BEGIN
    FOR i IN 1001..1010 LOOP

        SELECT first_name, last_name, gpa
        INTO v_first_name, v_last_name, v_gpa
        FROM students
        WHERE student_id = i;

        SELECT COUNT(*)
        INTO v_enrollment_count
        FROM enrollments
        WHERE student_id = i;

        v_performance :=
            CASE
                WHEN v_gpa >= 3.9 THEN 'Summa Cum Laude'
                WHEN v_gpa >= 3.7 THEN 'Magna Cum Laude'
                WHEN v_gpa >= 3.5 THEN 'Cum Laude'
                WHEN v_gpa >= 3.0 THEN 'Satisfactory'
                ELSE 'Probation'
            END;

        v_load :=
            CASE
                WHEN v_enrollment_count <= 1 THEN 'Under-enrolled'
                WHEN v_enrollment_count <= 3 THEN 'Normal Load'
                ELSE 'Full Load'
            END;

        DBMS_OUTPUT.PUT_LINE(
            'ID:' || i || ' | ' ||
            v_first_name || ' ' || v_last_name ||
            ' | GPA:' || v_gpa || ' | ' ||
            v_performance || ' | ' || v_load);

        v_students_printed := v_students_printed + 1;

        CASE v_performance
            WHEN 'Summa Cum Laude' THEN
                v_summa := v_summa + 1;

            WHEN 'Magna Cum Laude' THEN
                v_magna := v_magna + 1;

            WHEN 'Cum Laude' THEN
                v_cum_laude := v_cum_laude + 1;

            WHEN 'Satisfactory' THEN
                v_satisfactory := v_satisfactory + 1;

            WHEN 'Probation' THEN
                v_probation := v_probation + 1;
        END CASE;

    END LOOP;

    DBMS_OUTPUT.PUT_LINE(
        'Number of students printed: ' || v_students_printed);

    DBMS_OUTPUT.PUT_LINE(
        'Summa Cum Laude: ' || v_summa);

    DBMS_OUTPUT.PUT_LINE(
        'Magna Cum Laude: ' || v_magna);

    DBMS_OUTPUT.PUT_LINE(
        'Cum Laude: ' || v_cum_laude);

    DBMS_OUTPUT.PUT_LINE(
        'Satisfactory: ' || v_satisfactory);

    DBMS_OUTPUT.PUT_LINE(
        'Probation: ' || v_probation);
END;
/
```
# Approach Used

I used a numeric `FOR` loop to process student IDs from 1001 to 1010.
For each student, I selected the student's name and GPA and counted their enrollments.
I used one `CASE` expression to determine academic performance and another to determine course load.
I also maintained counters for each performance category.
# Lessons Learned

I learned that a numeric `FOR` loop can automatically handle the loop counter.
I also learned how multiple `CASE` expressions can be used for different classifications.
# Challenges Faced

The main challenge was keeping the performance counters consistent with the performance category assigned to each
student.
During testing, I also ran the block more than once, which caused the output to appear more than once. This was not a code error; it was because the block had been executed again.

# Section F: Combined Challenge

## F1. Employee Profile Report

# PL/SQL Block Used

```sql
SET SERVEROUTPUT ON;

DECLARE
    v_employee employees%ROWTYPE;
    v_years_of_service NUMBER;
    v_service_status VARCHAR2(30);
    v_pay_grade NUMBER;
    v_raise_status VARCHAR2(30);
    v_proposed_salary NUMBER;
    v_colleagues NUMBER := 0;
    v_highest_salary NUMBER := 0;
    v_earning_more NUMBER := 0;

BEGIN
    SELECT *
    INTO v_employee
    FROM employees
    WHERE employee_id = 5;

    v_years_of_service :=
        MONTHS_BETWEEN(SYSDATE, v_employee.hire_date) / 12;

    IF v_years_of_service < 2 THEN
        v_service_status := 'Probationary';

    ELSIF v_years_of_service <= 5 THEN
        v_service_status := 'Confirmed';

    ELSE
        v_service_status := 'Senior Staff';
    END IF;

    -- Pay Grade Ranges:
    -- Grade 1: Below 60,000
    -- Grade 2: 60,000 to 69,999
    -- Grade 3: 70,000 to 79,999
    -- Grade 4: 80,000 to 89,999
    -- Grade 5: 90,000 and above

    v_pay_grade :=
        CASE
            WHEN v_employee.salary < 60000 THEN 1
            WHEN v_employee.salary < 70000 THEN 2
            WHEN v_employee.salary < 80000 THEN 3
            WHEN v_employee.salary < 90000 THEN 4
            ELSE 5
        END;

    IF v_years_of_service > 3
       AND v_employee.salary < 85000 THEN

        v_raise_status := 'Raise recommended';
        v_proposed_salary := v_employee.salary * 1.10;

    ELSE
        v_raise_status := 'No raise due';
        v_proposed_salary := v_employee.salary;
    END IF;

    FOR emp IN (
        SELECT employee_id, salary
        FROM employees
        WHERE department = v_employee.department
    )
    LOOP

        IF emp.employee_id <> v_employee.employee_id THEN

            v_colleagues := v_colleagues + 1;

            IF emp.salary > v_employee.salary THEN
                v_earning_more := v_earning_more + 1;
            END IF;

        END IF;

        IF emp.salary > v_highest_salary THEN
            v_highest_salary := emp.salary;
        END IF;

    END LOOP;

    DBMS_OUTPUT.PUT_LINE(
        '========================================');

    DBMS_OUTPUT.PUT_LINE(
        'EMPLOYEE PROFILE REPORT');

    DBMS_OUTPUT.PUT_LINE(
        'AUCA Staff Records System');

    DBMS_OUTPUT.PUT_LINE(
        '========================================');

    DBMS_OUTPUT.PUT_LINE(
        'Employee: ' ||
        v_employee.first_name || ' ' ||
        v_employee.last_name ||
        ' (ID: ' || v_employee.employee_id || ')');

    DBMS_OUTPUT.PUT_LINE(
        'Department: ' || v_employee.department);

    DBMS_OUTPUT.PUT_LINE(
        'Job Title: ' || v_employee.job_title);

    DBMS_OUTPUT.PUT_LINE(
        'Hire Date: ' ||
        TO_CHAR(v_employee.hire_date, 'DD-MON-YY') ||
        ' | Years of Service: ' ||
        TO_CHAR(v_years_of_service, 'FM0.0'));

    DBMS_OUTPUT.PUT_LINE(
        'Service Status: ' || v_service_status);

    DBMS_OUTPUT.PUT_LINE(
        '----------------------------------------');

    DBMS_OUTPUT.PUT_LINE(
        'Salary: RWF ' ||
        TO_CHAR(v_employee.salary, 'FM999,999,999') ||
        ' | Pay Grade: ' || v_pay_grade);

    DBMS_OUTPUT.PUT_LINE(
        'Raise Status: ' || v_raise_status);

    DBMS_OUTPUT.PUT_LINE(
        'Proposed Salary: RWF ' ||
        TO_CHAR(v_proposed_salary, 'FM999,999,999'));

    DBMS_OUTPUT.PUT_LINE(
        '----------------------------------------');

    DBMS_OUTPUT.PUT_LINE(
        'Dept. Colleagues: ' || v_colleagues);

    DBMS_OUTPUT.PUT_LINE(
        'Dept. Highest Salary: RWF ' ||
        TO_CHAR(v_highest_salary, 'FM999,999,999'));

    DBMS_OUTPUT.PUT_LINE(
        'Colleagues Earning More: ' || v_earning_more);

    DBMS_OUTPUT.PUT_LINE(
        '========================================');
END;
/
```

# Approach Used

I combined several PL/SQL concepts into one anonymous block.
First, I retrieved the complete employee record using `%ROWTYPE`.
Second, I calculated years of service using `MONTHS_BETWEEN` and classified the employee using `IF`, `ELSIF`, and `ELSE`.
Third, I created five salary grades using a searched `CASE` expression.
I then checked the employee's service period and salary to determine the raise status and proposed salary.
Finally, I used a `FOR` loop to process all employees in the same department. The loop counted colleagues, found the highest salary, and counted colleagues earning more than the selected employee.

# Lessons Learned

I learned how several PL/SQL concepts can be combined in one program.
I practised `%ROWTYPE`, date calculations, conditional statements, `CASE`, and `FOR` loops in the same block.
I also learned how variables can be updated during a loop to calculate totals and comparisons.

### Challenges Faced

The main challenge was organising the block because it contained several independent requirements.
I needed to keep the employee information, salary classification, raise calculation, and department comparison separate while still producing one final report.

# Section G: SQL
# G1. Computer Science Salary Report
# SQL Query Used
```sql
SELECT COUNT(*) AS total_employees,
SUM(salary) AS total_salary_bill,
AVG(salary) AS average_salary,
SUM(CASE WHEN salary > 75000 THEN 1 ELSE 0 END) AS high_earners,
SUM(CASE WHEN salary < 65000 THEN 1 ELSE 0 END) AS low_earners,
MAX(salary) AS highest_salary,
MAX(CASE WHEN salary = (
    SELECT MAX(salary)
    FROM employees
    WHERE department = 'Computer Science')
    THEN first_name || ' ' || last_name
END) AS highest_paid_employee
FROM employees
WHERE department = 'Computer Science';
```
# Approach Used
I used one SQL query to calculate all the required Computer Science department statistics.
I used `COUNT` for the number of employees, `SUM` for the total salary, and `AVG` for the average salary.
I used `CASE` inside `SUM` to count high earners and low earners.
For the highest-paid employee, I used a subquery to find the maximum salary and then returned the employee name associated with that salary.

# Lessons Learned

I learned that many calculations can be performed in one SQL query using aggregate functions.
I also learned how `CASE` can be used inside an aggregate function to count records that satisfy a condition.
The query showed me that SQL can perform summary calculations without needing a procedural loop.

# Challenges Faced

The main challenge was finding the name of the employee who had the highest salary while also calculating the other department statistics.
I solved this by using a subquery to obtain the maximum salary and a `CASE` expression to return the matching employee name.
# Comparison with E2
The SQL approach calculates the required statistics in one query. The PL/SQL `WHILE` loop in E2 processes the employee records procedurally.
The SQL approach is useful for a report where aggregate information is required directly from the database.
The PL/SQL approach was useful for practising procedural programming, loops, variables, and row-by-row processing.
