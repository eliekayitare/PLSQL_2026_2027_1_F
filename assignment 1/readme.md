#### ASSIGNMENT 1 REASONING  AND VERIFICATION REPORT
### 1. SUMMARY
This report contain how I tested and reasoning of queries I used to solve all SQL questions in this assignment.
I have use schema containing these tables:
•	Students
•	Courses
•	Enrollments
•	Employees
•	Departments
### 2. ALL QUESTIONS BREAKDOWN
 ## Section A
A1. 
	Reasoning: I used a WHERE clause to filter only students meeting the minimum 3.5 GPA threshold. The ORDER BY gpa DESC clause sorts the output from highest to lowest.
	Testing & Verification: I ran the query and checked the top and bottom rows of the result set. All returned GPAs were at or above 3.5, and the highest GPA appeared first.
A2.
	Reasoning: I used  AND operator in WHERE clause to apply both conditions at same time.
	Testing & Verification: I verified that every course returned belongs to Computer Science and had a credit value of four.
A3.
	Reasoning: I used CASE expression to allows categorization of GPA using rules given in question 
	Testing & Verification: I checked boundary values state in question to see if it match  the output to ensure no student was misclassified.
A4.
	Reasoning: I used LIKE pattern filters to check email domain(%@email.com')  ,used DATE to filter date from student  table
	Testing & Verification: I checked the output dates to confirm every row had an enrollment date on or after January 1, 2024 and checked if all rows has email domain. 
## Section B
B1.
	Reasoning: I used GROUP BY to group rows by department, AVG () to calculate average salary and ROUND (, 2) to format the output into two decimal places.
	Testing & Verification: I ran a manual SUM/COUNT check on one department to confirm the calculated average matched the query result.
B2.
	Reasoning: I used LEFT JOIN   because it preserves all courses even if there are no matching rows in ENROLLMENTS. Counting e.enrollment_id returns 0 for courses without enrollment.
	Testing & Verification: I verified that all 15 courses from the COURSES table appeared in the result set, including those with zero enrollments.
B3.
	Reasoning: I used HAVING clause  because aggregated count filtering must happen after grouping and I used INNER JOIN to get that are in both course table and enrollment table
	Testing & Verification: I compared this output with Question B2 to confirm that only courses with an enrollment count strictly greater than 5 were included.

B4.
	Reasoning: Used this WHERE e.score IS NOT NULL to excludes missing grades before finding average score per student 
	Testing & Verification: I checked students who had NULL scores in ENROLLMENTS
B5.
    Reasoning: Aggregating without a GROUP BY clause produces a single summary row containing global metrics (MAX, MIN, AVG).
	Testing & Verification: I verified that the query returned exactly one summary row with  boundaries I set.

## Section c

C1.
	Reasoning: Connecting three table using INNER JOIN by foreign keys that links student I and course to each enrollment record.
	Testing & Verification: Checked that the output row count matched the total number of enrollment records in the system.
C2.
	Reasoning: Used   LEFT JOIN because it guarantees that every course appears in the result set even if a matching department budget is missing.
	Testing & Verification: Confirmed that all 15 courses were listed and unmatched department rows correctly displayed NULL for budget.
C3.
	Reasoning:  Joining EMPLOYEES to itself on manager_id = employee_id  to link employee to their managers.
	Testing & Verification: Watched  top-level employees without managers in the  data and verified that their manager_name column displayed 'No Manager'.
C4.
	Reasoning: Using  LEFT JOIN combined with WHERE e.student_id IS NULL filters for rows where no matching enrollment record exists.
	Testing & Verification: Located in data where there is student_id with no enrollment
C5.
	Reasoning: Joining DEPARTMENTS to EMPLOYEES twice handles two distinct relationships(manager_id and department-name)
	Testing & Verification: Confirmed that the sum of employee counts across all departments matched the total row count in EMPLOYEES.
## Section D

D1.
	Reasoning: Nested subqueries will retrieve the course_id first, then find corresponding student_id , and finally we get student names.
	Testing & Verification: Solving this question using JOIN to see if result are the same.
D2.
	Reasoning: The correlated subquery computes each course's average score and compares it against the overall average score calculated by the second subquery.

	Testing & Verification: Calculated overall average score separately  and verified that each course returned had an individual average above this value.
D3.  
	Reasoning: The subquery calculates the maximum salary for the current employee's department and compares it to the employee's salary.

    Testing & Verification: Grouping salaries by department manually to verify that returned employees really held the top salary in their respective departments
D4.
	Reasoning: WHERE course_id IS NOT NULL-> inside the subquery prevents NULL values from breaking the NOT IN comparison..

	Testing & Verification: Running Question B2  again to confirm their enrollment counts were 0.

## Section E
E1.
	Reasoning: ALTER TABLE modifies table structure to add the new column and enforce referential integrity with a foreign key constraint.

	Testing & Verification: Verified column addition by checking table structure details
E2.
	Reasoning: Multiplying salary by 1.05 applies a 5% raise restricted to rows matching department = 'Engineering'.

	Testing & Verification: I checked salaries before and after execution to confirm that only Engineering staff received the raise.
E3.
	Reasoning: Running the SELECT query first confirms which rows will be deleted before executing the DELETE statement.

	Testing & Verification: Executed SELECT to record candidate row count, ran DELETE, and then re-ran SELECT to confirm 0 matching rows remained.
E4.
	Reasoning: Views store query  for reuse then calling SELECT execute the store query

    Testing & Verification: Confirmed that the view returned only students with GPA >= 3.7 ordered from highest to lowest.
## Section F
F1.
	Reasoning: PARTITION BY enrollment_date is for separating students into cohorts group by date and RANK() OVER (... ORDER BY gpa DESC) calculate the  GPA rank  within each cohort.

	Testing & Verification: Inspected cohort groups with multiple students to verify ranks restarted at 1 for each distinct enrollment date.



