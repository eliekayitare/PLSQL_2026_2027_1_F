ASSIGNMENT 1

Umulisa Rugira Cynthia
ID:29581


1. Introduction

In this practical PL/SQL assignment, I worked with SQL DEVELOPER containing tables such as STUDENTS, COURSES, DEPARTMENTS, EMPLOYEES, and ENROLLMENTS. The exercises helped me practice different SQL concepts, starting from basic data retrieval and filtering and progressing to joins, subqueries, data manipulation, views, and window functions.

The main purpose of the Assignment was to develop my ability to write SQL queries that can retrieve, analyze, modify, and organize information from a relational database and understand how they work.

My work covers a wide range of Oracle SQL and PL/SQL concepts, so your review should not only say whether the queries worked, but explain what you used, what you learned, challenges you faced, how you solved them.

2. What I Used in Testing or Running 

Throughout the assignment, I used the following SQL concepts:

Basic SQL commands I used:
SELECT,FROM,WHERE,ORDER BY,GROUP BY,HAVING

These were mainly used in Section A and Section B.

* Operators and conditions I used: >=,>,<,=  and conditions I used: AND,IN,NOT IN,LIKE,IS NULL,IS NOT NULL
These helped me filter records according to specific conditions.

* String functions and concatenation I used: ||

to combine first and last names:

→ "first_name || ' ' || last_name"

I also used: NVL()

to replace NULL values with "No Manager".

* Conditional expressions

* In A3, I used:

CASE
    WHEN ...
    THEN ...
    ELSE ...
END

This allowed me to classify students into:

~Honors
~Good
~Probation

based on their GPA.

* Aggregate functions I used:
COUNT(), AVG(), MAX(), MIN(), ROUND()

These were important in calculating enrollment numbers, average scores, salaries, and GPAs.

* Joins I used several types of joins:

~ INNER JOIN
~ LEFT JOIN
~ Self join

These allowed me to combine information from different tables.

* Subqueries

In Section D, I used:

~ Data manipulation
~ Nested subqueries
~ Correlated subqueries

~ IN

~ NOT IN: SELECT course_name
FROM courses 
WHERE course_id NOT IN(
    SELECT course_id 
    FROM enrollments 
);


* In Section E, I used with examples on some:

~ ALTER TABLE

~ UPDATE: → UPDATE EMPLOYEES 
SET salary=salary*1.05
WHERE department='Engineering';

~ DELETE

~ CREATE VIEW: → Create view honor_roll as 
select first_name || ' ' || last_name as full_name, gpa, enrollment_date from students 
where gpa >= 3.7 order by gpa desc;

~ Window functions

* In Section F, I used:

DENSE_RANK() OVER(...)
→ to rank students according to GPA within their enrollment cohorts.

select first_name || ' ' || last_name AS student_name,
    enrollment_date,
    gpa,
    DENSE_RANK() over (
        partition by enrollment_date 
        order by gpa DESC
    ) as cohort_rank
from students
order by enrollment_date , cohort_rank;


3. Review of Section A

* Section A focused mainly on retrieving and filtering data.

For example, in A1 I selected students with a GPA of at least 3.5 and sorted them from the highest GPA to the lowest:

WHERE gpa >= 3.5
ORDER BY gpa DESC;

* In A2, I used multiple conditions with AND to find four-credit Computer Science courses.

* In A3, I used a CASE statement to create student standings based on GPA.

* In A4, I combined:
LIKE, AND, >=, ORDER BY

→ to filter students according to their email domain and enrollment date.

<> What I learned

I learned how to:

Select specific columns instead of using SELECT *.
Filter records using WHERE.
Combine multiple conditions using AND.
Sort results using ORDER BY.
Create calculated categories using CASE.
Work with dates using Oracle's DATE literal.
Combine columns using ||.

* Challenge
1) One challenge was understanding how multiple conditions work together.

For example:

WHERE email LIKE '%email.com'
AND enrollment_date >= DATE '2024-01-01'

Note: Both conditions must be true for a record to appear.
-----

2) Another challenge was creating the GPA categories using CASE.

4. Review of Section B
What I did

* Section B introduced aggregate functions and grouping. I used:

AVG()
COUNT()
MAX()
MIN()
ROUND()
GROUP BY
HAVING

For example, B1 calculated the average salary for every department:

ROUND(AVG(e.salary),2)

* B2 used a LEFT JOIN to include courses even when they had zero enrollments.

* B3 introduced HAVING to filter grouped results:

 HAVING COUNT(e.student_id) > 5

* B4 calculated the average score for each student.

* B5 calculated the highest, lowest, and average GPA.

<> What I learned
I learned the difference between:

"WHERE and HAVING"

→ WHERE filters individual rows before grouping, while HAVING filters groups after GROUP BY.

I also learned why a LEFT JOIN is useful when I need to include records that have no matching records.

* Challenge

The main challenge was understanding how GROUP BY works with aggregate functions.

For example:

SELECT c.course_name,
       COUNT(e.student_id)
FROM courses c
LEFT JOIN enrollments e
ON c.course_id = e.course_id
GROUP BY c.course_name;

I had to understand that the courses are grouped first and then the number of enrollments is calculated for each group.

5. Review of Section C
What I did

* Section C focused mainly on joins. I used:

1)Inner join
In C1:

INNER JOIN enrollments
INNER JOIN courses

This allowed me to combine student, enrollment, and course information.

2)Left join
In C2:

LEFT JOIN departments
This allowed courses to remain in the result even when a matching department was unavailable.

3)Self join
C3 was particularly important because I joined the EMPLOYEES table to itself:

FROM employees emp
LEFT JOIN employees em
ON emp.manager_id = em.employee_id

This allowed me to display an employee together with their manager.

* I also used:

NVL()
to display: No Manager

instead of NULL.

<> What I learned

→ I learned that joins allow information stored in different tables to be combined.

→ I also learned that a self join is useful when records in the same table have relationships with each other, such as:

Employee → Manager

* Challenge

→ The self join was one of the more challenging parts because the same table had to be given two different aliases:

~  employees emp
~  employees em

I had to understand which alias represented the employee and which represented the manager.

6. Review of Section D

* Section D focused on subqueries.
In D1, I used nested subqueries to find students enrolled in the course with code CS202.

The query followed this logic:

Course code CS202
       ↓
Find course_id
       ↓
Find student_id in ENROLLMENTS
       ↓
Find student name

* In D2, I used a correlated subquery to compare each course's average score with the overall average score.

* In D3, I used another correlated subquery to find employees earning the highest salary in their department.

* D4 used a subquery with NOT IN to find courses with no enrollments.

<> What I learned
I learned the difference between:

A normal subquery
A correlated subquery
→ A correlated subquery depends on the current row of the outer query.

For example, D3 compares the employee's department with the department of the employees inside the subquery.

* Challenge

→ Correlated subqueries were one of the most difficult concepts because the inner query refers to the outer query.

For example:

" WHERE ep.department = emp.department "

Understanding the relationship between emp and ep was important.

7. Review of Section E

* Section E focused on changing database structures and data. I used:

~ ALTER TABLE
~ UPDATE
~ DELETE
~ CREATE VIEW

* E1

I added a new column:  advisor_id
and created a foreign-key relationship with:  employees(employee_id)

This helped me understand referential integrity and foreign keys.

* E2

I increased Engineering salaries by 5%:

SET salary = salary * 1.05

* E3

I first used a SELECT query to check the records that would be deleted:

SELECT *
FROM enrollments
WHERE status = 'Active'
AND grade = 'C'
AND score < 73;

Then I used the equivalent DELETE.
This was a good practice because it allows me to verify the affected rows before deleting them.

* E4: I created a view called:  honor_roll  which contains students with a GPA of at least 3.7.
<> What I learned
I learned that database modification should be done carefully, especially with:
~  UPDATE
~  DELETE

I also learned that a view can store a query that can later be accessed as if it were a table.

* Challenge
The biggest challenge in this section was understanding the consequences of UPDATE and DELETE.
For example:  DELETE FROM enrollments
              WHERE status = 'Active'
              AND grade = 'C'
              AND score < 73;
Could permanently remove multiple records. Therefore, checking with SELECT first is an important safety step.

8. Review of Section F
Section F introduced window functions.I used:
 DENSE_RANK() OVER (
    PARTITION BY enrollment_date
    ORDER BY gpa DESC
 )
This ranks students according to their GPA within each enrollment-date cohort.
The logic is:

Enrollment date
       ↓
Create a cohort
       ↓
Compare GPAs within that cohort
       ↓
Assign rank

For example:

Date         GPA     Rank
01-Jan-24    3.9       1
01-Jan-24    3.7       2
01-Jan-24    3.7       2
01-Jan-24    3.2       3

Because I used DENSE_RANK(), students with the same GPA receive the same rank.

<> What I learned: I learned how window functions can perform calculations across related 
rows without collapsing the rows like GROUP BY does. This was one of the more advanced concepts 
in the exercise.

12. Conclusion

To sum up, this exercise improved my understanding of Oracle SQL and relational database operations. I started with basic SELECT, WHERE, and ORDER BY queries and progressed to more advanced concepts such as aggregate functions, joins, subqueries, correlated subqueries, data manipulation, views, and window functions. One of the main challenges was understanding how different tables are related and deciding which type of join or subquery to use. I also learned the importance of checking data before performing UPDATE and DELETE operations. The exercise helped me develop better problem-solving skills because I had to break each question into smaller steps and translate the requirements into SQL statements. I also learned that writing a query is not only about getting an output but also about making sure the query is accurate, efficient, safe, and appropriate for the database structure.