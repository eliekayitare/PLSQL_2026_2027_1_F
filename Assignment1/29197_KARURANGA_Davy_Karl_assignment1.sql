/* ============================================================
   Combined SQL Assignment Answers
   Each query is preceded by a short
   explanation of what the query does.
   ============================================================ */


/* ============================================================
   SECTION A: Basic Filtering & Selection
   ============================================================ */
-- A1:
SELECT
    first_name,
    last_name,
    email
FROM students
WHERE gpa >= 3.5
ORDER BY gpa DESC;
-- Explanation: filters STUDENTS on gpa, returns three columns, sorts descending.

-- A2:
SELECT
    course_name,
    course_code,
    instructor
FROM courses
WHERE department = 'Computer Science'
  AND credits = 4;
-- Explanation: simple two-condition filter on COURSES.

-- A2:
SELECT
    first_name,
    last_name,
    CASE
        WHEN gpa >= 3.7 THEN 'Honors'
        WHEN gpa >= 3.0 THEN 'Good'
        ELSE 'Probation'
    END AS standing
FROM students;
-- Explanation: CASE expression buckets GPA into a text label; because the
-- branches are checked top to bottom, the lower bound of 3.0 only needs to
-- be tested once the >= 3.7 branch has failed, so the middle WHEN can drop
-- the redundant lower-bound check.

-- A3:
SELECT
    first_name,
    last_name,
    enrollment_date
FROM students
WHERE email LIKE '%email.com'
  AND enrollment_date >= TO_DATE('2024-01-01', 'YYYY-MM-DD')
ORDER BY enrollment_date ASC;
-- Explanation: filters on email suffix and a date threshold, then orders
-- the result chronologically.


/* ============================================================
   SECTION B: Aggregation and Grouping
   ============================================================ */

-- B1:
SELECT
    department,
    ROUND(AVG(salary), 2) AS avg_department_salary
FROM employees
GROUP BY department
ORDER BY avg_department_salary DESC;
-- Explanation: GROUP BY department, AVG() aggregate, ROUND() for display.


-- B2: 

SELECT
    crs.course_name,
    COUNT(enr.enrollment_id) AS total_enrolled
FROM courses crs
LEFT JOIN enrollments enr
    ON enr.course_id = crs.course_id
GROUP BY crs.course_name
ORDER BY total_enrolled DESC;
--Explanation: LEFT JOIN from COURSES keeps courses with no matches;
-- COUNT() on the enrollment table's key ignores NULLs from the join,
-- so unmatched courses correctly show 0.

-- B3: 
SELECT
    crs.course_name,
    COUNT(enr.enrollment_id) AS total_enrolled
FROM courses crs
LEFT JOIN enrollments enr
    ON enr.course_id = crs.course_id
GROUP BY crs.course_name
HAVING COUNT(enr.enrollment_id) > 5;
-- Explanation: same grouping as B2, but HAVING filters on the aggregated
-- count (WHERE cannot be used here since the count doesn't exist until
-- after grouping).


-- B4:
SELECT
    stu.first_name || ' ' || stu.last_name AS student_name,
    ROUND(AVG(enr.score), 1) AS avg_score
FROM students stu
INNER JOIN enrollments enr
    ON enr.student_id = stu.student_id
WHERE enr.score IS NOT NULL
GROUP BY stu.first_name, stu.last_name
ORDER BY student_name ASC;
-- Explanation: INNER JOIN naturally drops students with zero
-- enrollments; the WHERE clause additionally excludes enrollment rows
-- where score is NULL before the average is computed per student.


-- B5:
SELECT
    MAX(gpa) AS top_gpa,
    MIN(gpa) AS bottom_gpa,
    ROUND(AVG(gpa), 2) AS avg_gpa
FROM students;
-- Explanation: three aggregate functions computed in one pass over
-- STUDENTS, no GROUP BY needed since it's a single summary row.


/* ============================================================
   SECTION C: Joins
   ============================================================ */

-- C1:
SELECT
    stu.first_name || ' ' || stu.last_name AS student_name,
    crs.course_name,
    enr.grade
FROM enrollments enr
INNER JOIN students stu ON stu.student_id = enr.student_id
INNER JOIN courses crs ON crs.course_id = enr.course_id;
-- Explanation: ENROLLMENTS is the link table; joining to STUDENTS and
-- COURSES pulls in the readable name fields.


-- C2:
SELECT
    crs.course_name,
    dept.budget
FROM courses crs
LEFT JOIN departments dept
    ON dept.department_name = crs.department;
-- Explanation: LEFT JOIN from COURSES preserves courses whose
-- department string has no matching row in DEPARTMENTS.


-- C3: 
SELECT
    emp.first_name || ' ' || emp.last_name AS employee_name,
    COALESCE(mgr.first_name || ' ' || mgr.last_name, 'No Manager') AS manager_name
FROM employees emp
LEFT JOIN employees mgr
    ON mgr.employee_id = emp.manager_id;
-- Explanation: the EMPLOYEES table is joined to itself, once as the
-- employee row and once as the manager row; COALESCE substitutes text
-- when the manager-side columns are NULL.


-- C4:
SELECT
    stu.first_name || ' ' || stu.last_name AS student_name
FROM students stu
LEFT JOIN enrollments enr
    ON enr.student_id = stu.student_id
WHERE enr.enrollment_id IS NULL;
-- Explanation: classic "anti-join" pattern -- LEFT JOIN then keep only
-- rows where the right side never matched (student_id IS NULL).


-- C5:
SELECT
    dept.department_name,
    COALESCE(mgr.first_name || ' ' || mgr.last_name, 'No Manager') AS manager_name,
    COUNT(staff.employee_id) AS staff_count
FROM departments dept
LEFT JOIN employees mgr
    ON mgr.employee_id = dept.manager_id
LEFT JOIN employees staff
    ON staff.department = dept.department_name
GROUP BY dept.department_name, mgr.first_name, mgr.last_name
ORDER BY dept.department_name ASC;
-- Explanation: two separate LEFT JOINs off DEPARTMENTS -- one to find
-- the manager's name, one to count staff by matching department name --
-- combined with GROUP BY so COUNT() aggregates correctly per department.


/* ============================================================
   SECTION D: Subqueries
   ============================================================ */

-- D1:
SELECT
    stu.first_name || ' ' || stu.last_name AS student_name
FROM students stu
WHERE stu.student_id IN (
    SELECT enr.student_id
    FROM enrollments enr
    WHERE enr.course_id = (
        SELECT crs.course_id
        FROM courses crs
        WHERE crs.course_code = 'CS202'
    )
);
-- Explanation: the inner query resolves CS202 to the set of student_ids
-- enrolled in it; the outer query filters STUDENTS against that set
-- with IN.


-- D2:
SELECT
    crs.course_name
FROM courses crs
WHERE (
    SELECT AVG(enr.score)
    FROM enrollments enr
    WHERE enr.course_id = crs.course_id
) > (
    SELECT AVG(score) FROM enrollments
);
-- Explanation: for each course row, the inner correlated subquery
-- recalculates that course's average score and compares it against the
-- global average from the second, non-correlated subquery.


-- D3:
SELECT
    emp.first_name || ' ' || emp.last_name AS employee_name,
    emp.salary,
    emp.department
FROM employees emp
WHERE emp.salary = (
    SELECT MAX(peer.salary)
    FROM employees peer
    WHERE peer.department = emp.department
);
-- Explanation: for each employee row, the correlated subquery finds
-- the max salary among employees sharing that same department; only
-- rows matching that max survive.


-- D4:
SELECT
    crs.course_name
FROM courses crs
WHERE crs.course_id NOT IN (
    SELECT enr.course_id
    FROM enrollments enr
    WHERE enr.course_id IS NOT NULL
);
-- Explanation: the inner query lists every course_id that appears in
-- ENROLLMENTS at least once; NOT IN excludes those, leaving only
-- courses with zero enrollment rows.


/* ============================================================
   SECTION E: Data Definition & Manipulation
   ============================================================ */

-- E1:
ALTER TABLE students
    ADD (advisor_id NUMBER CONSTRAINT fk_students_advisor
         REFERENCES employees(employee_id));
-- Explanation: ALTER TABLE adds the column and, in the same clause,
-- attaches a foreign key constraint pointing at EMPLOYEES.


-- E2: 
UPDATE employees
SET salary = salary + (salary * 0.05)
WHERE department = 'Engineering';
-- Explanation: UPDATE multiplies salary by 1.05 for all matching rows;
-- expressed here as salary + salary*0.05 to show the same 5% increase
-- a different way.


-- E3: 
SELECT *
FROM enrollments
WHERE status = 'Active'
  AND grade = 'C'
  AND score < 73;

DELETE FROM enrollments
WHERE status = 'Active'
  AND grade = 'C'
  AND score < 73;

-- Explanation: always preview the target rows with a SELECT using the
-- exact same predicate before running the DELETE, so the affected set
-- can be verified beforehand.


-- E4:
CREATE VIEW honor_roll AS
SELECT
    first_name || ' ' || last_name AS full_name,
    gpa,
    enrollment_date
FROM students
WHERE gpa >= 3.7
ORDER BY gpa DESC;

SELECT * FROM honor_roll;
-- Explanation: CREATE VIEW stores the query definition; querying the
-- view afterward runs that stored definition as if it were a table.


/* ============================================================
   SECTION F: Bonus
   ============================================================ */

-- F1:
SELECT
    first_name || ' ' || last_name AS student_name,
    enrollment_date,
    gpa,
    DENSE_RANK() OVER (
        PARTITION BY enrollment_date
        ORDER BY gpa DESC
    ) AS cohort_rank
FROM students;
-- Explanation: PARTITION BY resets the ranking for each distinct
-- enrollment_date "cohort", and DENSE_RANK() orders students within
-- that cohort by GPA, giving no gaps in rank numbers when GPAs tie
-- (unlike RANK(), which would skip numbers after a tie).
