# Assignment 2: PL/SQL Fundamentals (Variables, Conditions and Loops)

## What is in this folder

- `28541_isingizwe_hugue_christopher_assignment2.sql` has every query and block, each one starting with the task comment header and explained with comments
- `28541_isingizwe_hugue_christopher_assignment2.pdf` is the report with every query and block, a screenshot of each output and what I checked when testing
- `README.md` is this file

## The approach I used

Everything runs against the same schema from Assignment 1 in my XEPDB1 database (STUDENTS, COURSES, ENROLLMENTS, EMPLOYEES and DEPARTMENTS)

Section A is plain SQL and every other task is an anonymous block that prints its results with DBMS_OUTPUT.PUT_LINE

I took the tasks one at a time and used exactly the construct each one asked for

- **A1(a):** a LEFT JOIN on employees so departments with no employees still show up, and a subquery for the course count so the employee rows are not repeated
- **A1(b):** GROUP BY with HAVING, so only the departments where the salary bill is above the budget appear, along with the amount over budget
- **B1 to B3:** plain variables first, then %TYPE with SELECT INTO, then %ROWTYPE for a whole employee row. Since DBMS_OUTPUT cannot print a BOOLEAN, I turn it into the text TRUE or FALSE before printing
- **C1 to C3:** IF/ELSIF/ELSE chains, checked from the emptiest or smallest case to the biggest so only one message prints. NVL turns a missing commission into 0 so the maths still works
- **D1 to D3:** a searched CASE for the grade (with the NULL check first), a simple CASE on department_name for the building code, and a CASE expression for the budget status
- **E1:** a basic LOOP that adds courses from course_id 101 and uses EXIT WHEN once the total reaches 15 credits
- **E2:** an explicit cursor and a WHILE loop that runs while rows are found
- **E3:** a numeric FOR loop over student IDs 1001 to 1010 with two CASE statements and a counter for each performance label
- **F1:** one block that combines everything, with %ROWTYPE, IF/ELSIF/ELSE, CASE and a FOR loop over Tom's department. The pay grade ranges are stated in a comment inside the block (1 >= 120,000 | 2 >= 100,000 | 3 >= 85,000 | 4 >= 65,000 | 5 below 65,000)
- **G1:** one plain SQL query that gives the same figures as E2, using SUM(CASE ...) to count the high and low earners and KEEP (DENSE_RANK LAST ...) to pick the highest paid name, so no subquery is needed

Variables that hold a column value use %TYPE or %ROWTYPE, and I did not hardcode anything I could get from the tables (the only fixed numbers are the IDs given in the task statements)

## Why joining EMPLOYEES and COURSES to DEPARTMENTS in the same query gives wrong counts

If I join both EMPLOYEES and COURSES to DEPARTMENTS in the same query, every employee row is repeated once for each course in that department (and every course row once for each employee). COUNT and SUM then count the same rows many times, so the numbers come out too big. That is why I used a LEFT JOIN for employees and a separate subquery for the course count in A1(a)

## How I tested

- I ran SET SERVEROUTPUT ON, then ran each block on its own against the XEPDB1 database
- I compared each output with the sample layout in the assignment
- I checked the logic by hand, for example the CASE ranges and the IF boundary values (like exactly 80,000 or exactly 25 seats)
- I checked that E2 and G1 give the same numbers as the Computer Science row of A1(a)
- I reran the blocks again after fixing number formats and screenshotted the new output

The screenshots and the full list of what I checked for each task are in the pdf report

## Lessons I learned

- %TYPE and %ROWTYPE save time, I do not have to guess data types and the code still works if a column changes
- NVL is useful whenever a value can be NULL, for example commission in C1 and the grade comparison in D1
- Plain SQL can often do what a whole PL/SQL loop does (see E2 and G1), and in practice I would pick the SQL query for a simple summary like that because it is shorter and easier to read. PL/SQL makes more sense when you need step-by-step logic or many decisions in one process

## Challenges I faced

- **Number format:** the format '999,999' shows ####### for amounts above 999,999. In E1 the final tuition is more than 2 million, so I changed it to 'FM9,999,999'
- **Extra space:** the plain '999,999' format adds a leading space, so I used the FM format to match the sample layout
- **Highest paid in F1:** because I skip Tom inside the loop, I had to check his own salary separately when finding the department highest