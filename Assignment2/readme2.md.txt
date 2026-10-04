Section A: SQL Recap
A1 .I started with the DEPARTMENTS table because the question requires every department to appear, including departments with no employees or courses. 
I used a LEFT JOIN with EMPLOYEES so departments without employees are still displayed. COUNT, 
SUM, and AVG are then used to calculate the employee count, total salary bill, and average salary. A correlated subquery counts the courses for each department. 
Finally, the results are ordered by the total salary bill from highest to lowest.
Why these commands were used:
- LEFT JOIN → keeps departments that have no employees.
- COUNT → counts employees.
- SUM → calculates the total salary bill.
- AVG → calculates the average salary.
- ROUND → displays the average salary to 2 decimal places.
- Correlated subquery → counts courses for each department separately.
- ORDER BY → sorts by total salary bill.

A1(b) — Departments Over Budget
I only need departments whose total employee salary is greater than their budget.
I joined DEPARTMENTS with EMPLOYEES because the salary information comes from the employees 
table. I grouped the employees by department so that SUM(e.salary) produces one salary total for each department.
I then used HAVING rather than WHERE because the condition depends on an aggregate calculation, SUM(e.salary). 
Finally, I calculated the amount over budget by subtracting the department budget from its total salary bill.


 #Explain in two or three sentences why joining EMPLOYEES and COURSES 
to DEPARTMENTS in the same query would give wrong counts

The reason we should not join EMPLOYEES and COURSES together in this query is that one employee can match multiple courses and one course can match multiple employees. 
This can duplicate rows and therefore make employee counts and salary totals incorrect.

SECTION B

B1.The question requires four variables of different data types.
I declared a VARCHAR2 variable for a course name, a NUMBER(1) variable for credits, a DATE variable initialized to September 1, 2024, and a BOOLEAN variable.
Because Oracle's DBMS_OUTPUT.PUT_LINE cannot directly print a Boolean, I converted the Boolean value into the text TRUE or FALSE using an IF statement.
For the course name, I retrieve a course from the COURSES table rather than inventing a course name.
Individual commands used
- VARCHAR2(100) → stores the course name.
- NUMBER(1) → stores the number of credits.
- DATE '2024-09-01' → initializes the semester date.
- BOOLEAN → stores TRUE/FALSE.
- SELECT INTO → obtains a course name from COURSES.
- IF → determines whether the course is a heavy course.
- DBMS_OUTPUT.PUT_LINE → prints the results.

B2.I declared four variables using %TYPE. This means that each variable automatically uses the same data type as the corresponding column in the COURSES table.
I then used SELECT INTO to retrieve course 110, which the question identifies as Machine Learning. The retrieved values are placed into the variables.
After displaying the information, an IF statement checks whether the maximum number of students is 25 or fewer. If it is, the required limited-seats message is printed.

B3.%ROWTYPE
nstead of declaring separate variables for every employee column, I used employees%ROWTYPE. This creates one record capable of holding an entire row from the EMPLOYEES table.
I then used SELECT * INTO to retrieve employee 22. The individual fields are accessed through the record, such as v_employee.first_name.
For the hire year, I used EXTRACT(YEAR FROM hire_date). To calculate complete years worked, I calculated the number of months between today's date 
and the employee's hire date and divided by 12, then used TRUNC to remove incomplete years.

SECTION C — IF / ELSIF / ELSE

C1. I first retrieved employee 1 into variables using %TYPE. I then used IF/ELSIF/ELSE to check the four conditions in the exact order given by the question.
The first condition checks whether the employee has a commission and earns more than 80,000. The second checks whether the employee has a commission but earns 80,000 or less. 
The third checks employees without a commission who earn more than 90,000. If none of these conditions is true, the final ELSE message is printed.
For total potential earnings, I used NVL(commission_pct, 0) so that a missing commission is treated as zero

C2.I first retrieved course 103 and its maximum capacity. I then counted the students enrolled in that course from the ENROLLMENTS table.
The IF/ELSIF structure compares the current enrollment against percentages of the maximum capacity. The conditions are checked from the lowest percentage to 
the highest so that exactly one availability message is selected

C3. I retrieved student 1020 and calculated the student's age using the exact formula required: TRUNC(MONTHS_BETWEEN(SYSDATE, date_of_birth) / 12).
I then used IF/ELSIF/ELSE to classify the student as a minor, traditional student, or mature student.
A separate IF checks the year of the student's enrollment date. If the year is 2023, the required first-year cohort message is printed; 
otherwise, the actual enrollment year is displayed.

SECTION D — CASE STATEMENTS

D1.I retrieved the score and stored grade for enrollment 5.
A searched CASE examines the score from highest to lowest. A NULL score is handled first because it does not represent a graded result.
After calculating the grade, I compare it with the stored grade. NVL is used during the comparison so 
that a NULL stored grade can still be compared with "Not yet graded".

D2. I first fetched the Computer Science department record. I then used a simple CASE based directly on the department name to select the correct building code.
A second CASE expression evaluates the budget. Since the question requires three budget categories, 
I check whether the budget is above 600,000, between 400,000 and 600,000, or below 400,000

D3. I retrieved employee 14, Nina. I then used a searched CASE because the categories are based on different conditions rather than exact equality.
For example, Full Professor receives rank 1, while titles containing Developer or Engineer receive rank 4.
After assigning the rank, I used an IF statement to check whether the employee is eligible for promotion. 
The assignment considers an employee eligible when the rank is 2 or better and the salary is below 100,000.

SECTION E — LOOPS
E1. The question specifically requires a basic LOOP ... EXIT WHEN ... END LOOP.
I begin with course ID 101 and retrieve one course at a time. For each course, I add its credits to the running total and calculate its tuition using the fixed rate of RWF 150,000 per credit.
After each course is added, I check whether the total credits have reached 15 or more. If they have, EXIT WHEN stops the loop. 
The final tuition and average cost per credit are printed after the loop.

E2. I used an explicit cursor to retrieve all employees whose department is Computer Science. The cursor is opened and the first employee is fetched.
The WHILE loop continues as long as a row has been found. For every employee, the program adds the salary to the total, 
checks whether the employee is a high or low earner, and compares the salary with the current highest salary.
After all employees have been processed, the program calculates the average salary and prints the report.
The resulting total employee count, salary bill, and average salary should agree with the Computer Science row from A1(a), as required by the assignment

E3 — FOR Loop
The question requires a numeric FOR loop over student IDs from 1001 to 1010.
The loop automatically takes each ID in that range. For each student, I retrieve the name and GPA and separately count the student's enrollments.
The first CASE converts GPA into the required academic performance category. The second CASE converts the enrollment count into the required course-load category.
I also keep counters for the number of students printed and each performance category so that totals can be displayed after the loop.

SECTION F
F1. Step 1 — Profile:
I use %ROWTYPE to retrieve the complete row for employee 5. I calculate years of service using MONTHS_BETWEEN and classify the service using IF/ELSIF/ELSE.
Step 2 — Salary Analysis:
I use a searched CASE to assign a pay grade. The assignment allows us to design the salary ranges, so the ranges are stated in the code comment. 
I then check whether the employee has more than three years of service and earns less than 85,000. 
If both are true, a 10% proposed raise is calculated.
Step 3 — Department Summary:
I use a FOR loop to process every employee in Tom's department. Tom himself is excluded from the colleague count. During the loop, 
I identify the highest salary and count colleagues who earn more than Tom.
Step 4 — Report:
Finally, I print all the information in the layout requested by the assignment, using TO_CHAR to format salaries with thousands separators. 
The assignment specifically requires all these four steps in one anonymous block.

SECTION G
G1. The purpose of this question is to produce the same main figures calculated in E2, but using one plain SQL query instead of a PL/SQL loop.
I use aggregate functions such as COUNT, SUM, and AVG to calculate the department totals.
For high earners and low earners, I use conditional counting with CASE.
For the highest-paid employee, I use Oracle's KEEP (DENSE_RANK FIRST ORDER BY salary DESC) technique. 
This allows the highest-paid employee's name to be returned in the same aggregate query.
This output should be compared with E2 in your PDF report, as the assignment specifically asks you to place the two outputs side by side.

Individual commands used
- COUNT(*) → total Computer Science employees.
- SUM(salary) → total salary bill.
- AVG(salary) → average salary.
- CASE inside SUM → counts high and low earners.
- MAX(salary) → highest salary.
- KEEP (DENSE_RANK FIRST...) → obtains the name associated with the highest salary.
- WHERE → restricts the query to Computer Science