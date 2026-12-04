# ASSIGNMENT 1: SQL QUERIES

Student Name:Lynda Karinijabo  
Student ID:*20251IMA041

 About This Assignment

This assignment consists of six sections, A to F. Each section tests a different aspect of SQL. Section A focuses on filtering and sorting, Section B on grouping and aggregate functions, Section C on joins, Section D on subqueries, Section E on data manipulation and views, and Section F on ranking.

Section A: Filtering and Sorting

 A1. Students with a GPA of 3.5 or Higher, Highest GPA First

Approach:I used a WHERE clause to filter students with a GPA of 3.5 or higher and ORDER BY with DESC to display the highest GPA first. Although the GPA was not required in the output, I still used it for sorting.

Result: 25 rows returned. Emma Davis and Opal Turner are among the students near the top.

 A2. Computer Science Courses That Carry 4 Credits

Approach:I used two conditions joined with AND to filter Computer Science courses that have 4 credits.

Result: 5 rows returned: Database Management Systems (CS201), Data Structures (CS301), Algorithms (CS401), Operating Systems (CS404), and Machine Learning (CS501).

A3. Student Standing Using CASE

Approach: I used a CASE statement with three conditions to categorize students according to their GPA. The ELSE condition handles all students with a GPA below 3.0, ensuring that every student is assigned a standing.

Result: 50 rows returned. For example, Alice Johnson is classified as honours, Carol White as good, and David Green as probation.
 A4. Students with an Email.com Address Who Enrolled on or After 1 January 2024

Approach: I used the LIKE operator with the percentage wildcard (%) to identify email addresses ending in email.com. I also used a date comparison to select students who enrolled on or after 1 January 2024. I used the enrollment_date column from the STUDENTS table as required.

Result:25 rows returned.

 Section B: Grouping and Totals

 B1. Average Salary for Each Department
Approach: I used GROUP BY to group employees by department, AVG to calculate the average salary, and ROUND to display the results to two decimal places.

Result: 5 rows returned. Mathematics has the highest average salary of 82,500, while Business has the lowest average salary of 57,444.44.

 B2. Number of Students in Each Course, Including Courses with No Enrollments

Approach: I used a LEFT JOIN from COURSES to ENROLLMENTS to ensure that every course appears in the result, even if it has no enrollments. I counted e.student_id instead of using COUNT(*) so that courses without enrollments would display zero.

Result: 15 rows returned. Introduction to Programming and PL/SQL Programming have 9 students each. Introduction to Psychology has 2 students. No course had zero enrollments.

 B3. Courses with More Than 5 Enrollments

Approach: I used GROUP BY to group enrollments by course and HAVING to filter courses with more than 5 enrollments. HAVING is appropriate because it filters grouped results, unlike WHERE, which filters individual rows.

Result: 5 rows returned: Introduction to Programming (9), Database Management Systems (8), PL/SQL Programming (9), Data Structures (6), and Web Development (6).

 B4. Average Score for Each Student

Approach: I joined STUDENTS and ENROLLMENTS, grouped the results by student, and used AVG to calculate each student's average score. I also used the concatenation operator (||) to combine the first and last names. AVG automatically ignores NULL scores.

Result: 47 rows returned. Three students are missing because they have no enrollments, as identified in C4.

 B5. Highest, Lowest, and Average GPA in One Query

**Approach:** I used three aggregate functions in one SELECT statement: MAX to find the highest GPA, MIN to find the lowest GPA, and AVG to calculate the average GPA. Each result has its own column label.

Result: One row returned, showing a highest GPA of 3.9, a lowest GPA of 2.7, and an average GPA of 3.386.
 Section C: Joins

 C1. Every Enrollment with Student Name, Course Name, and Grade

Approach: I used ENROLLMENTS as the central table because it connects STUDENTS and COURSES. I used two INNER JOIN statements to retrieve the student names and course names associated with each enrollment.

Result: 70 rows returned. Some grades display NULL, for example, Alice Johnson in PL/SQL Programming.

 C2. Every Course with Its Department Budget

Approach: I used a LEFT JOIN to ensure that every course appears in the result, even if its department does not have a matching record in DEPARTMENTS. The tables were joined using the department name rather than an ID.

Result: 15 rows returned, representing all courses.

 C3. Each Employee with Their Manager Using a Self-Join

Approach: I used the EMPLOYEES table twice with different aliases: e represents the employee, while m represents the manager. I used a LEFT JOIN to include employees who do not have managers. I also used CASE to replace NULL manager values with descriptive text.

Result: 40 rows returned. Nine employees have no manager, including John Manager, Emma Coordinator, and David Professor.

 C4. Students with No Enrollments

Approach: I used a LEFT JOIN between STUDENTS and ENROLLMENTS and then filtered the results using IS NULL on the enrollment side. This identifies students who do not have any enrollments.

Result:3 students returned: Nick Roberts, Jack Anderson, and Paul Thompson.

 C5. Each Department with Its Manager and Number of Employees

Approach: I joined the EMPLOYEES table twice. The first join identifies the department manager, while the second join counts the employees in each department. I used LEFT JOIN statements to ensure that departments without employees are also included.

Result: 6 rows returned. Computer Science has 16 employees, while English has zero employees.

 Section D: Subqueries

 D1. Students Enrolled in PL/SQL Programming (CS202)

Approach: I used an inner query to retrieve the student IDs enrolled in the specified course. The outer query then uses those IDs to retrieve the corresponding student names.

Result: 9 rows returned. This matches the 9 enrollments identified in B2 for PL/SQL Programming.

 D2. Courses with an Average Score Above the Overall Average

Approach: I used two subqueries. The first is a correlated subquery that calculates the average score for each course using c.course_id. The second calculates the overall average score across all courses. The outer query then selects courses whose average scores are higher than the overall average.

Result: 7 courses returned, including Database Management Systems, PL/SQL Programming, and Algorithms.

 D3. Highest-Paid Employee in Each Department

Approach: I used a correlated subquery to find the highest salary within each employee's department. The outer query then selects employees whose salaries match the highest salary in their respective departments. If two or more employees share the highest salary, they are all included.

Result: 5 rows returned: Chris Analyst, Amy Professor, Kyle Researcher, Laura Professor, and Tina Professor.

 D4. Courses That Have Never Had an Enrollment

Approach: I used NOT IN with a subquery to identify course IDs that do not appear in the ENROLLMENTS table.

Result: 0 rows returned. This agrees with B2, where every course had at least one enrollment.

Section E: Changing Data and Views

 E1. Add an Advisor Column to STUDENTS

This task involves modifying the STUDENTS table by adding a new column called advisor.

 E2. Raise Engineering Salaries by 5%

*Approach: I used an UPDATE statement to increase the salaries of employees in the Engineering department by 5%. The WHERE clause ensures that the update only affects employees belonging to that department.

Result:6 rows updated. This matches the 6 Engineering employees identified in C5.

 E3. Delete Active Enrollments with Grade C and Score Below 73

Before performing the DELETE statement, I first executed a SELECT statement to identify the records that would be affected.

Approach: I used the same WHERE conditions in both the SELECT and DELETE statements. This allowed me to check the records before removing them from the table.

Result The SELECT statement returned 0 rows, and the DELETE statement removed 0 rows. No enrollment matched all three conditions.

 E4. Create the Honor_Roll View

This task involves creating a view called HONOR_ROLL to display the required student information based on the assignment conditions.

 Section F: Ranking

 F1. Rank Students by GPA Within Their Enrollment Cohort

Approach: treated each distinct enrollment date as a separate cohort. For every student, I used a correlated subquery to count how many students in the same cohort have a higher GPA and added 1 to calculate the rank. This produces the same ranking behavior as RANK(), where students with equal GPAs share the same rank and the next rank is skipped.

Result:50 rows returned across three cohorts: 01-SEP-23, 15-JAN-24, and 01-SEP-24. In the first cohort, Sara Robinson and Kate Thomas share rank 1 with a GPA of 3.9. The next student receives rank 3 instead of rank 2.

 Challenges I Faced

1. Joins: Initially, it was difficult to understand when to use INNER JOIN and LEFT JOIN. I learned that LEFT JOIN is necessary when all records must be included, even when there is no matching record. For example, B2, C2, C3, and C5 required LEFT JOIN to avoid excluding certain records.

2. NULL Values: Some grades and scores were NULL. I learned that NULL is different from an empty string or zero. I used IS NULL instead of = NULL and learned that AVG automatically ignores NULL values.

3. Counting Correctly: I learned the difference between COUNT(*) and COUNT(column). When using LEFT JOIN, counting a column from the joined table helps return zero for groups without matching records.

4. Self-Join: Using the same table twice in C3 was initially confusing. However, assigning different aliases helped me understand how to compare employees with their managers.

5. Correlated Subqueries:** D2 and D3 were challenging because the inner query depends on the current row of the outer query. I understood them better by thinking of the process as checking each outer row individually.

6. Ranking: Ranking students within separate cohorts required careful thinking. I learned how students with equal GPAs share the same rank and why the next rank skips a number.

7. Risky Statements:UPDATE and DELETE statements modify existing data. I learned the importance of executing a SELECT statement with the same WHERE conditions before making changes.

8. Reading Long Results: Some queries returned between 40 and 70 rows. This required careful checking and comparing the returned row counts with the expected results.

Lessons I Learned

1. Read each question carefully and pay attention to words such as including, only, at least, and do not use because they determine the appropriate SQL conditions and joins.

2. WHERE filters individual rows before grouping, while HAVING filters groups after GROUP BY.

3. LEFT JOIN is useful when all records must be included, even when there is no matching record. Combining LEFT JOIN with IS NULL helps identify records without matches.

4. Always consider NULL values when working with grades, scores, and manager IDs.

5. NOT IN can produce unexpected results if the subquery returns NULL. NOT EXISTS is another option that can be considered.

6. Always execute a SELECT statement with the same WHERE conditions before performing UPDATE or DELETE operations.

7. Build SQL queries step by step and check the results after each stage.

8. Cross-checking results between different queries helps confirm accuracy. For example, the 9 PL/SQL students identified in B2 and D1 and the 6 Engineering employees identified in C5 and E2 helped me verify my results.

9. Use the exact column labels and values required by the questions to make the output clear and accurate.

10. Window functions such as RANK() OVER (PARTITION BY ...) provide a cleaner way to perform ranking, while correlated subqueries can also produce similar ranking results when required.
