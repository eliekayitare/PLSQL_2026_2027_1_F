Section A: Filtering & Expressions

A1. Ran the GPA filter on `students` using `WHERE gpa >= 3.5`. Sorted descending so I could see the top scores first and check the cutoff was working.

A2. Filtered `courses` for Computer Science with 4 credits. Only the CS modules came back, which is what I expected.

A3. Tested the `CASE` logic for academic standing. I checked the 3.7 and 3.0 boundaries specifically since those are the ones most likely to be off by one.

A4. My first attempt used `'2024-01-01'` as a plain string and Oracle gave me a format error. Casting it as `DATE '2024-01-01'` fixed it.

Section B: Aggregation & Grouping

B1. Grouped `employees` by department for average salary. The raw output had long decimals, so I wrapped it in `ROUND(..., 2)`.

B2. Used a `LEFT JOIN` from `courses` to `enrollments` so courses with zero enrollments still show up instead of disappearing.

B3. Added `HAVING COUNT(e.student_id) > 5` after the `GROUP BY` to drop the smaller courses.

B4. Joined `students` and `enrollments` and put `WHERE e.score IS NOT NULL` in before the average, otherwise the missing grades skewed the result.

B5. Ran `MAX`, `MIN`, and `AVG` on GPA in one statement with no `GROUP BY` to get the overall figures.

Section C: Joins

C1. Three-table `INNER JOIN` across `students`, `courses`, and `enrollments` to list full names next to course grades.

C2. Joined `courses` to `departments` on `courses.department = departments.department_name` using a `LEFT JOIN`, so a course with no matching department row still appears with a NULL budget.

C3. Self-joined `employees` on `manager_id = employee_id`. I started with an inner join and noticed staff without a manager vanished from the output, so I switched to a `LEFT JOIN` and used `NVL()` to print `'No Manager'`.

C4. Found students with no enrollments using a `LEFT JOIN` plus `WHERE e.enrollment_id IS NULL`.

C5. Listed each department with its head and staff count by joining `employees` twice from `departments` — once for the manager via `manager_id`, once for staff by department name — then grouping by department so `COUNT(e.employee_id)` gives one clean row per department. Counting only the `e` rows means the manager join cannot inflate the total.

Section D: Subqueries

D1. Found students taking CS202 with nested `SELECT` statements only — no `JOIN` keyword anywhere.

D2. Compared each course's average score against the overall average across all enrollments. The per-course part is correlated; the overall average is a plain uncorrelated subquery.

D3. Correlated each employee's salary against the maximum for their own department to pull out the top earners.

D4. Excluded enrolled courses with `WHERE course_id NOT IN (...)`. This returned nothing at first — `NOT IN` breaks when the subquery contains `NULL`, so I added `WHERE course_id IS NOT NULL` inside it.

Section E: DDL & DML Operations

E1. `ALTER TABLE students ADD advisor_id NUMBER REFERENCES employees(employee_id);` to add the foreign key to employees.

E2. Gave Engineering a 5% raise with `SET salary = salary * 1.05`. `employees.department` stores the department name directly, so `WHERE department = 'Engineering'` targets it without needing a join.

E3. Ran the `SELECT` first to see which C-grade records under 73 would be hit, checked the row count, then ran the `DELETE`.

E4. Created the `honor_roll` view for GPA >= 3.7 and ran `SELECT * FROM honor_roll;` to confirm it returned the right students.

Section F: Extra Credit

F1. Used `DENSE_RANK() OVER (PARTITION BY TRUNC(enrollment_date) ORDER BY gpa DESC)` to rank GPAs within each enrollment cohort. I had to wrap the date in `TRUNC` because the time component was splitting students into separate partitions.