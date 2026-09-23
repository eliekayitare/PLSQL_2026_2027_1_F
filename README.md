# SQL Queries Testing Report

# Testing Process

The queries were tested section by section. For each query, I:

1. Ran the SQL statement in Oracle SQL Developer
2. Checked whether the query executed successfully without errors
3. Checked the returned rows and columns
4. Compared the results with the question was asking for
5. For queries that changed the database, I used 'commit' after confirming the operation
6. For the delete operation, I first used a 'select' with the same conditions to preview the records before deleting them

# Section A: Filtering, Sorting, and Expressions

### A1 – Students with GPA of 3.5 or higher

The query was tested by filtering students using: WHERE gpa >= 3.5
The results were then sorted using: ORDER BY gpa DESC

This confirmed that only students with a GPA of 3.5 or higher were returned and that the students with the highest GPA appeared first


### A2 – Computer Science courses with 4 credits

The query was tested using two conditions:
* Credits must be 4
* Department must be Computer Science

The results displayed the course name, course code, and instructor

### A3 – Student academic standing

The `case` statement was tested to classify students based on their GPA:

* GPA 3.7 or higher → `Honors`
* GPA 3.0 to 3.69 → `Good`
* GPA below 3.0 → `Probation`

The results showed each student's name together with the calculated standing

### A4 – Students with specific email domain

The query was tested using `like` to find emails ending with `@email.com`
It also checked that the enrollment date was on or after January 1, 2024. The results were sorted by enrollment date


# Section B: Aggregation and Grouping
### B1 – Average salary by department

The employees and departments tables were joined using the department name

The query used:

* `avg()` to calculate the average salary
* `round()` to display the average with two decimal places
* `group by` to calculate the average separately for each department
* `order by` to show the highest average salary first

The results were checked to make sure each department appeared with its calculated average salary

### B2 – Number of students enrolled in each course

A `left join` was used between courses and enrollments
`count()` was used to count the enrollments for each course
The results were grouped by course and sorted from the highest number of enrollments to the lowest

### B3 – Courses with more than 5 enrollments

The query used `count()` together with `group by`
The `having` condition:
HAVING COUNT(e.student_id) > 5
was tested to make sure only courses with more than five enrollments were returned

### B4 – Average score for each student

The query joined students with enrollments and ignored records where the score was `null`
`avg()` was used to calculate the average score and `round()` was used to display it to one decimal place
The results were checked to make sure each student had their average score displayed correctly

### B5 – Highest, lowest, and average GPA

The query was tested using:

* `max()` for the highest GPA
* `min()` for the lowest GPA
* `avg()` for the average GPA

The results returned the three values in one row

# Section C: Joins

### C1 – Students, courses, and grades

An inner join was used across:

* Students
* Enrollments
* Courses

The query returned the student's full name, course name, and grade
The results were checked to make sure the student and course information matched the enrollment records

### C2 – Courses and department budgets

A `left join` was used to connect courses with departments

The query returned:

* Course name
* Department
* Department budget

The results were checked to make sure the department budget was displayed where a matching department existed

### C3 – Employees and their managers

The employees table was joined to itself using a self-join

`nvl2()` was used so that employees without a manager displayed:

No Manager
instead of `null`
The results were checked to make sure each employee was shown with the correct manager or the `No Manager` message

### C4 – Students without enrollments

A `left join` was used to find students who do not have a matching enrollment record

The condition:

WHERE e.student_id IS NULL
was used to identify students with no enrollments
The returned list was checked to make sure only students without enrollments were included

### C5 – Departments and managers

The query joined departments with employees twice:

* Once to find the department manager
* Once to count employees in the department

`count()` and `group by` were used to produce the total number of employees for each department

The results were checked for the department name, manager name, and employee count

# Section D: Subqueries

### D1 – Students enrolled in PL/SQL Programming

Nested subqueries were used to first find the course ID for course code `CS202` and then find the students enrolled in that course

The results were checked to make sure only students enrolled in that course were returned
### D2 – Courses with above-average scores

The query used two subqueries:

* One to calculate the average score for each individual course
* One to calculate the overall average score across all enrollments

The course was returned only when its average score was higher than the overall average

### D3 – Highest-paid employee in each department

A correlated subquery was used to compare each employee's salary with the highest salary in their department
The results were checked to make sure employees with the highest salary in their respective departments were returned
If two employees had the same highest salary in a department, both could be returned

### D4 – Courses with no enrollments

A subquery was used to find course IDs that exist in the enrollments table
The main query then returned courses whose IDs were not found in those enrollment records
This was used to identify courses that have never had an enrollment

# Section E: Data Definition and Manipulation

### E1 – Adding an advisor column

The `alter table` statement was tested to add:

advisor_id

to the students table

A foreign key constraint was also added to connect `advisor_id` with `employee_id` in the employees table
The statement was committed after execution

### E2 – Increasing Engineering salaries

The `update` statement increased salaries for employees in the Engineering department by 5%
The calculation used:

salary = salary * 1.05

The change was committed after the update

### E3 – Deleting selected enrollments

Before deleting any records, a `select` query was used with the same conditions as the `delete` statement
This allowed the records to be previewed first

The records had to satisfy all three conditions:

* Status is `Active`
* Grade is `C`
* Score is below `73`

After checking the records, the `delete` statement was executed and committed
This helped reduce the risk of deleting unintended records

### E4 – Creating and testing the Honor Roll view

A view called `honor_roll` was created

It contains:

* Student full name
* GPA
* Enrollment date

Only students with a GPA of 3.7 or higher were included
After creating the view, a separate `select` query was used to check its contents and confirm that the expected students were displayed


# Section F: Bonus – Ranking

### F1 – Ranking students by GPA

The `rank()` window function was tested together with: PARTITION BY enrollment_date

* This means students were ranked separately within each enrollment date
* The GPA was sorted in descending order, so students with higher GPAs received better ranks
* Students with the same GPA received the same rank
* The results were checked to make sure the ranking restarted for each different enrollment date
