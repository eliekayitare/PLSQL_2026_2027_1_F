Section A: Filtering, Sorting, and Expressions 
The basic structure of a query:
SELECT   -- Which columns do you want?
FROM     -- Which table are they in?
WHERE    -- Which rows do you want to filter?
ORDER BY -- How do you want to sort the result?

A1. I used SELECT first_name, last_name, email to return just the three columns needed, 
not the whole row. I used WHERE gpa >= 3.5 to filter for students at or above that GPA threshold. 
I used ORDER BY gpa DESC to list the highest GPAs first.
ORDER BY is  used to sort the final output

A2.I used SELECT course_name, course_code, instructor to return just those three columns. 
I used WHERE department = 'Computer Science' AND credits = 4 
because both conditions had to be true at once — 
the course had to be in that specific department and worth exactly 4 credits.

A3. I used SELECT first_name, last_name  and a  standing column, 
so the result is one row per student showing their name alongside a label instead of the raw GPA. 
I used CASE WHEN ... THEN ... END AS standing to convert the numeric GPA into a category: 
it checks conditions top to bottom, so a GPA of 3.7 or above gets 'Honors', anything from 3.0 up to (but not including) 3.7 falls through to 'Good', 
and anything below 3.0 gets 'Probation' via ELSE. The result will be every student's name paired with exactly one of those three labels — 
no GPA column shown, just the classification.

A4.I used SELECT first_name, last_name, enrollment_date to return just those three columns. 
I used LOWER(email) LIKE '%email.com' to match emails ending in "email.com" 
regardless of case (so "Email.com" or "EMAIL.COM" still match) — 
the leading % means anything can come before that ending. 
I used AND enrollment_date >= DATE '2024-01-01' to also require the student enrolled on or 
after that date, so both conditions had to be true together. 
I used ORDER BY enrollment_date to list the results from earliest to latest enrollment date.
LIKE = matches text patterns instead of exact matches.

% =  means "any number of characters (or none)."

So '%email.com' means: anything can come before, but it must end exactly in "email.com"

Section B: Aggregation and Grouping

B1. I used SELECT department, ROUND(AVG(salary), 2) to get one average salary per department. 
I used AVG(salary) to calculate the mean salary within each group, and wrapped it in ROUND(..., 2) to keep the result to 2 decimal places.
 I used GROUP BY department because the average needed to be calculated separately for each department, not across the whole table. 
I used ORDER BY avg_salary DESC to list the highest-paying departments first.

B2. I used LEFT JOIN (with COURSES as the left table) so every course appears in the result, even ones with zero enrollments — 
a regular JOIN would have dropped them. 
I used COUNT(e.course_id) instead of COUNT(*) because it only counts non-NULL matches, 
so courses with no enrollments correctly show 0 instead of 1. I used GROUP BY c.course_id, c.course_name to get one row per course, grouping by the primary key (plus the name) rather than just the name alone. 
I used ORDER BY student_count DESC to show the most-enrolled courses first.

B3. I used JOIN (inner join) here instead of LEFT JOIN, which means courses with zero enrollments are 
automatically excluded from the start — that's fine in this case since the 
HAVING filter would remove them anyway. I used COUNT(e.student_id) to count how many enrollment 
rows matched each course. I used GROUP BY c.course_id, c.course_name to get one row per course. 
I used HAVING COUNT(e.student_id) > 5 instead of WHERE because the filter depends on the aggregated 
count, which only exists after grouping — WHERE runs too early to see it.

B4. I used JOIN (inner join) so only students with at least one enrollment row show up at all. I used AVG(e.score) because it automatically ignores NULL scores, so the average only reflects real, non-NULL values. I used GROUP BY s.student_id, s.first_name, s.last_name to get one row per student. I used HAVING COUNT(e.score) > 0 to make sure a student has at least one non-NULL score — COUNT(e.score) only counts non-NULL values, so a student whose scores are all NULL gets filtered out even though they have enrollment rows. I used ORDER BY average_score DESC to show the highest averages first.

I used s.first_name || ' ' || s.last_name AS full_name to combine the two name columns into one readable field. 
I used JOIN (inner join) so only students with at least one enrollment row appear. 
I used AVG(e.score) because it automatically skips NULL scores, so the average reflects only real values, 
and wrapped it in ROUND(..., 1) to keep one decimal place. I used GROUP BY s.student_id, s.first_name, s.last_name 
to get one row per student. I used HAVING COUNT(e.score) > 0 to require at least one non-NULL score — since 
COUNT(e.score) ignores NULLs, a student with only NULL scores would still get filtered out 
even though they have enrollment rows. 
I used ORDER BY average_score DESC to list the highest averages first.

B5.I used MAX(gpa) and MIN(gpa) to get the single highest and lowest GPA across the whole table. 
I used AVG(gpa) to calculate the mean GPA, wrapped in ROUND(..., 2) to keep two decimal places. I didn't need a GROUP BY here because all three aggregates are meant to summarize the entire table into one row, not separate groups. 
MAX, MIN, and AVG all automatically ignore NULL values, so students with a missing 
GPA don't distort the results.

Section C: Joins

C1. I used JOIN (inner join) twice — once linking ENROLLMENTS to STUDENTS, once linking ENROLLMENTS to COURSES — 
because I needed data spread across all three tables in a single row: 
the student's name, the course's name, and the grade. I started from ENROLLMENTS since 
it's the table that connects the other two together. I used 
s.first_name || ' ' || s.last_name AS full_name to combine the two name columns into one readable field. 
Since these are inner joins, only enrollments with a valid matching student and 
course appear — any orphaned enrollment referencing a missing student or course would be 
silently excluded

C2.I used LEFT JOIN (with courses as the left table) so every course appears in the result, even 
if its department value doesn't match any department_name in departments — those courses just show NULL for budget. 
I used ON c.department = d.department_name to match by department name 
rather than an ID, since that's the only link available between the two tables here

C3. I used a self-join on EMPLOYEES, aliasing it twice — e for the employee and m for their manager — since both roles live in the same table. 
I used LEFT JOIN so employees with no manager (manager_id is NULL, like a top-level employee) still appear in the result instead of being dropped. 
I used ON e.manager_id = m.employee_id to match each employee to the row representing their manager. I used COALESCE(..., 'No Manager') 
to replace the NULL that comes from an unmatched LEFT JOIN with the readable text 
"No Manager" instead of showing a blank value.

C4. I used LEFT JOIN so every student appears in the result, matched with their enrollments 
if any exist. I used WHERE e.student_id IS NULL to keep only the students where no matching enrollment was found — 
this is the standard anti-join pattern for finding "missing" records without a subquery. 
I filtered on e.student_id (the join key) rather than a data column, since that's the only reliable way to know the join found no match at all

C5. I used two separate LEFT JOINs to EMPLOYEES because the department connects to it in two 
different ways: manager_id → employee_id for one specific person (aliased m), and 
matching by department name for all staff in it (aliased e). I used LEFT JOIN on 
both so a department still shows up even with no manager assigned or zero employees. 
I used COUNT(e.employee_id) to count how many employee rows matched each department, correctly giving 0 for empty departments. 
I used GROUP BY d.department_id, d.department_name, m.first_name, m.last_name to collapse the multiple joined employee rows back into one row per department. 
I used ORDER BY d.department_name to list departments alphabetically.

Section D: Subqueries 

D1. I used a subquery instead of a join because that's what the question asked for. 
There are two subqueries nested inside each other: the inner one finds the course_id 
for COURSE_CODE = 'CS202', and the next one uses that course_id to find all student_ids in ENROLLMENTS who took that course. 
The outer query then just picks out those students from STUDENTS using WHERE student_id IN (...). 
I did it this way because the course code isn't stored directly in ENROLLMENTS — it's only in COURSES — so 
I had to look that up first before I could match it to enrollments, one step at a time.

D2. I used a correlated subquery (SELECT AVG(e.score) FROM enrollments e WHERE e.course_id = c.course_id) because it links 
back to c.course_id from the outer query, so it recalculates a fresh average for each individual course as the query runs. 
I used a second, separate subquery (SELECT AVG(e2.score) FROM enrollments e2) to get one fixed number — the overall average score across all enrollments, not tied to any single course. 
I compared the two with > so only courses whose own average beats the overall average get returned. 
I aliased the two ENROLLMENTS references differently (e and e2) since both subqueries touch the same table 
but for different purposes, and SQL needs distinct names to tell them apart. 

D3. I used a correlated subquery `(SELECT MAX(e2.salary) FROM employees e2 WHERE e2.department_id = e.department_id)` because it links back to `e.department_id` 
from the outer query, so it finds the highest salary within each employee's own department. 
I compared that to `salary =` so only the employee(s) matching that department's max salary get returned — this finds the top earner per department. 
I aliased the two references to `employees` differently (`e` and `e2`) 
since the same table is used twice for different roles, and SQL needs separate names to distinguish them.

D4. I used NOT IN with a subquery pulling all course_ids from enrollments, 
then excluded any course whose ID appears in that list — leaving only courses that 
were never enrolled in. One thing to note: if enrollments.course_id has any NULL values, 
this exact query would return zero rows due to how NOT IN handles NULLs (covered earlier). 
Adding WHERE course_id IS NOT NULL inside the subquery avoids that issue


Section E: Data Definition & Manipulation

E1. I used ALTER TABLE ... ADD to add a new column to an existing table without needing 
to recreate it. I named the foreign key constraint fk_students_advisor so it's easier to reference or drop later instead of relying on an auto-generated name. 
I used REFERENCES EMPLOYEES(employee_id) to link advisor_id to a valid employee, enforcing that any value entered must match an existing employee.

E2. I used SET salary = salary * 1.05 because a 5% raise means the new salary is 105% of the old one, so multiplying by 1.05 applies that increase. 
I used WHERE department = 'Engineering' so only employees in that department get the raise, not the whole table.

E3. I used a SELECT with the same conditions first to check exactly which rows would 
be affected before deleting anything. I used DELETE FROM ... WHERE with the identical conditions to remove those same rows, 
matching the SELECT exactly so there's no mismatch between what was checked and what gets deleted. 
I used AND to combine all three conditions since a row had to meet all of them together to qualify.

E4. I used CREATE VIEW honor_roll AS to save this query under a name, so it can be reused 
later with a simple SELECT * FROM honor_roll instead of retyping the full logic. I used WHERE gpa >= 3.7 to filter for students meeting the honor roll threshold. 
I used ORDER BY gpa DESC to list the highest GPAs first, though some databases don't guarantee this order 
persists when the view is later queried, so re-adding ORDER BY on the final SELECT is a safe habit

Section F: Bonus

F1. I used RANK() OVER (PARTITION BY enrollment_date ORDER BY gpa DESC) to rank students by GPA separately within each enrollment date, 
treating each date as its own group. I used ORDER BY gpa DESC inside the window function so the highest GPA in each group gets rank 1. 
I used RANK() specifically, which leaves gaps after ties (e.g., two students tied at rank 1 means the next rank is 3) — DENSE_RANK() would give the next student rank 2 instead. 
I added the outer ORDER BY enrollment_date, gpa_rank just to make the output read cleanly group by group.
