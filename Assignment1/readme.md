How to Run These SQL Queries

Prerequisites
Oracle Database (XEPDB1 pluggable database)
Oracle SQL Developer (or any Oracle-compatible SQL client)
The lecturer schema already set up with the STUDENTS, COURSES, ENROLLMENTS, EMPLOYEES, and DEPARTMENTS tables and sample data (50 students, 15 courses, ~90 enrollments, 40 employees, 6 departments)

Steps to run

Open Oracle SQL Developer and connect to your XEPDB1 database.

Open the SQL file. `28345_irakoze_chance_irene_assignment1`

Start by running sections A through D in order. All of these are read-only SELECT queries (including filtering, aggregation, joins, and subqueries) and may be run one at a time or all at once since they do not depend on one another and do not alter any data. Highlight each query and then run it using the green 'Run Statement' button (or F9), or else run the entire script using F5.

Carefully carry out Section E in the prescribed order, one statement at a time—since these queries alter the actual data and structure of the database, it is necessary to observe the order:
E1 (ALTER TABLE) includes the `advisor_id` column in the STUDENTS table. This statement should only be executed once because an error will occur if it is run a second time since the column will already be there.
E2(`UPDATE`) increases Engineering salaries by 5 per cent; if this command is executed more than once the salary rise will compound, so it should only be run once.
At E3 there is a SELECT followed by a DELETE; you should first run the SELECT in order to preview the rows that will be affected and check that the output appears correct, and then run the DELETE. The rows will be permanently removed — it is not possible to undo this action.
E4(`CREATE VIEW`) is used to create the `honor_roll` view; if you want to run this command again, you must first execute `DROP VIEW honor_roll;` since Oracle does not allow a view to be created if one already exists.

Run Section F(bonus) — a SELECT statement that is read-only and uses a window function, and can be run at any time.

In order to reset all the steps and start them again (for example, if you are grading several times), you may need to:
sql
ALTER TABLE students DROP COLUMN advisor_id;
DROP VIEW honor_roll;
and restore the original salary/enrollment data from the original schema setup script since E2 and E3 make permanent changes to the data.

Notes
I prepared and tested all the queries using my own XEPDB1 instance in Oracle SQL Developer.
The full explanations of the method employed for each question, together with the difficulties encountered and what I have learned, are set out in the accompanying PDF report: 28345_irakoze_chance_irene_assignment1.pdf
Section A: Filtering, Sorting, and Expressions
A1:
Selected the firstname, lastname and email of students with GPA >= 3.5 used order by to arrange them in a descending order. Ran it in the sql developer and it showed students with GPA >= 3.5 also sorted from highest to lowest.
Example from output: opal turner opal.t@email.com

A2:
Selected coursename, coursecode, instructor from courses where departments ='computer science' and credits = 4 both of this conditions had to be true.
Example from output: 
Database Management Systems CS201    Dr. Smith

A3:
Used a CASE expression to create a new "standing" column based on GPA ranges 'Honors' 
for 3.7+, 'Good' for 3.0–3.69, 'Probation' below 3.0. when testing i kept the gpa visible in order to verify.
Example from output: 
Carol	White	Good
Alice	Johnson	Honors
David	Green	Probation

A4:
Selected name and enrollment_date from students, filtered with LIKE '%@email.com' for 
the email domain and enrollment_date >= DATE '2024-01-01' for the date range, sorted by 
enrollment_date. I had originally wrote '2024-01-01' without the date as i run it showed an error, realized a string comparison depends on date-format settings added DATE.
Example from output: 
Ben                                                Wright                                             15-JAN-24
Carol                                              White                                              15-JAN-24

Section B: Aggregation and Grouping
B1: 
Grouped employees by department, used AVG(salary) rounded to 2 decimal places to get 
each department's average salary, sorted descending.
Run it and the salary was arranged in a descending order as shown below.
Example from output:
Mathematics                                             82500
Computer Science                                     72133.33
Engineering                                          69666.67

B2:
Used a LEFT JOIN from courses to enrollments so courses with zero enrollments still 
appear, and COUNT(e.student_id) instead of COUNT(*), since COUNT(*) would have incorrectly 
counted 1 for courses with no matching enrollment rows.
I used left join in order for every course to appear.
Used e.student_id since it doesnt count null courses.
example for outcome:
PL/SQL Programming                                                                                                 10
Database Management Systems                                                                                         9

 B3:
Used HAVING instead of WHERE since the filter needed to happen after aggregation.
used HAVING COUNT(e.student_id) > 5 to keep only courses with more than five enrollments.
Tested the query and got the outcome as shown below.
Example from outcome:
PL/SQL Programming                                                                                                 10
Web Development                                                                                                     6

B4:
Joined students and enrollment using student_id.
Removed enrollments where the score is missing by using WHERE e.score IS NOT NULL.
AVG(e.score) was used to calculate each student's average.
ROUND is used to round it to one decimal place
Example from output:
Ben Wright                                                                                                     94.5
Bob Smith                                                                                                      86.5

B5:
For the highest GPA i used MAX(gpa)
For the lowest GPA i used MIN(gpa)
For the average GPA i used AVG(gpa)
Rounded the average to two decimal places by ROUND(AVG(gpa),2)
used it all in the same select for the output to be in a single row.
Example from output:
HIGHEST_GPA LOWEST_GPA AVERAGE_GPA

3.9        2.7        3.39


Section C: Joins
C1:
Used INNER JOIN across enrollments, students, and courses to show student full name, 
course name, and grade for every enrollment. 
Joined enrollments to student using student_id
Used || to output the full name.
Tested it but had forgot || ' ' || the quotes that put spaces between the names.
Example from output:
Henry Moore                                                                                           Web Development                                                                                      A 
Henry Moore                                                                                           Operating Systems

C2:
The LEFT JOIN ensures that all courses remain in the result, even if their department does not have a matching record in departments.
Run it and Checked for a NULL budget and it is included
Example from outcome:
Linear Algebra                                                                                           450000
Business Communication                                                                                   550000

C3:
e represents employees
m represents manager
used a self-join.
The self-join allows a table to be joined to itself when they have a relation in records.
Used COALESCE to replace NULL with No MANAGER.
Run it and the Null had been changed.
Example from outputs:
Rita Coordinator                                                                                      Anna Researcher                                                                                      
Sam Technician                                                                                        Daniel Technician   

C4:
Used a left join from students to enrollments.
This makes the columns without enrollment NULL
Where e.student_id IS NULL helps keep students with that specific column.
Run it and it returned Xander Morris who has no enrollment.
Example from outcome:
Xander Morris

C5:
Joined departments to employees as m to find the department manager using left join
Joined departments to employees as e to count employees belonging to the department using left join
used COALESCE() to display No manager when a department has no manager.
used COUNT(e.employee_id) to count employees in each department.
GROUP BY is used because the query uses COUNT() together with department.
Checked for the count of employees manually to confirm.
Example from outcome:
Business                                           Emma Coordinator                                                                                                   9
Computer Science                                   John Manager     

Section D: Subqueries
D1:
A subquery was used to find the student_id values of students enrolled in course CS202.
IN was used to find students whose ids were returned by the subquery.
Run it and below are some of the outputs:
Alice Johnson
Bob Smith

D2:
Used a correlated subquery to calculate the average score for each course.
c.course_id is used to calculate the average score for the current course.
Run it and compared it to the results of another subquery that calculates avaerage score across all enrolments.
Example from outcome:
Database Management Systems
PL/SQL Programming
Web Development
Computer Networks
Machine Learning

D3:
The correlated subquery finds the maximum salary among employees in the same department.
The outer query keeps employees whose salary equals that departments maximum salary.
Run it and realised employees cannot have the same highest salary in a department.
Example from outcome:
Mike Analyst                                                                                               65000 Computer                                        Science                                           

Chris Analyst                                                                                              68000 Business                                          
Amy Professor                                                                                             102000 Computer Science

D4:
The subquery finds all course_id values that appear in the enrollments table.
The outer query uses NOT IN to return courses whose ids are not on the list.
IN checks whether the value exists, its the opposite of the NOT IN.
Ran the query and every course has an enrollment.
Example from outcome:
no rows selected

Section E: Data Definition & Manipulation
E1:
Used alter table to add a new column advisor_id to an already existing student table, with a refernce from employee(employees_id) to make it a foreign key matching a student to an advisor staff.
Ran it and an example from outcome:
Table STUDENTS altered.
This confirms that the advisor_id was added successfully.

E2:
Used update to raise the salary of the employees part of the engineering department.
This was done by using * 1.05 and filtering with where department  = 'engineering' so that its the only department affected.
Confirmed by checking the salary before the query and after the query.
Example of the outcome:
6 rows updated.

E3:
First ran the select query without the delete to identify which rows will be affected.
This output 5 rows.
I ran the query with delete included and the output was 5 rows deleted.

E4:
A view was created called honor_roll using create view showing full_name thats a combination of first_name and last_name, gpa and enrollment date of the students whose gpa >= 3.7 arranged in a descending order.
A view can now be called upon using a simple select query.
Ran select * from honor_roll.
Example from outcome:
Willow Sanchez                                                                                               3.7 01-SEP-24
Kara Carter                                                                                                  3.7 01-SEP-24
Grace Wilson                                                                                                 3.7 01-SEP-23
Queenie Campbell                                                                                             3.7 01-SEP-23
Olivia Perez                                                                                                 3.7 01-SEP-23
Yara Allen                                                                                                   3.7 01-SEP-24

Section F: Bonus
F1:
(RANK()) is used instead of GROUP BY since i need to keep every student row while adding a ranking column.
PARTITION BY enrollment_date restarts the ranking for distinct enrollment date.
ORDER BY gpa ranks the gpa from highest to lowest.
ORDER BY enrollment_date displays grouped by cohort, making it easier to read
Ran it and in each enrollment_date the student with the highest gpa showed rank 1 and ranking restarted from 1 on the next date.
Example from outcome:
Sophia Evans                                                                                          01-SEP-24        3.6          8
Gina Adams                                                                                            01-SEP-24        3.6          8
Quinn Garcia                                                                                          01-SEP-24        3.5         12