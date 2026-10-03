Assignment 2

Student Name: UWAMARIYA Henriette 

Student ID: 29585  

Branch: 29585_henriette_uwamariya_assignment2  


Each file  and what it holds:


29585_Henriette_Uwamariya_Assignment2.sql: Holds all your runnable SQL queries and PL/SQL code for Sections A through G.

29585_Henriette_Uwamariya_Assignment2.pdf: Holds my formal submission report formatted as a PDF document, containing those written sections plus my visual code & output screenshots.

README.md: Holds my code over view and explanations, SQL vs. PL/SQL analysis, lessons learned, and challenges i faced and their solutions.


 Overview and Explanation

This repository contains my personal submission for Assignment 2: PL/SQL Fundamentals (Variables, Conditions, and Loops).I wrote, tested, and verified all SQL queries and PL/SQL anonymous blocks using the lecturer schema dataset (50 students, 15 courses, 75 enrollments, 40 employees, and 6 departments).

Section A: SQL Recap

Task A1(a): I wrote a SQL query using a `LEFT JOIN` on `EMPLOYEES` to calculate the number of employees, total salary bills, and rounded average salaries per department. I placed a correlated subquery in the `SELECT` list to retrieve the course count independently for each department.

Task A1 (b): I grouped my data by department name and budget, applying ‘HAVING SUM (e. salary) >   d. budget’ to filter out and display only the departments that are over budget.

Section B: Variables, %TYPE, %ROWTYPE, and DBMS_OUTPUT

Task B1: I declared scalar variables (‘VARCHAR2’, ‘NUMBER’, ‘DATE’, ‘BOOLEAN’). Because ‘DBMS_OUTPUT.PUT_LINE’ cannot display native `BOOLEAN` values directly, I wrote an `IF/ELSE` check to convert my boolean variable (‘v_ heavy_ course’) into string text ('TRUE' or 'FALSE') before printing.

Task B2: I used column-anchored declarations (‘courses.course_name%TYPE’, etc.) to fetch course 110 details via ‘SELECT INTO. I added an ‘IF’ check to evaluate whether ‘max_students <= 25’ and print a limited seats notification.

Task B3: I anchored my record variable to ‘employees%ROWTYPE’ to fetch the full row for employee 22.I extracted her hire year using ‘EXTRACT(YEAR FROM hire_date)’ and calculated her complete completed years of service using ‘TRUNC(MONTHS_BETWEEN(SYSDATE, hire_date) / 12)’.

Section C: IF/ELSIF/ELSE Conditions

Task C1: I fetched employee 1 and evaluated his commission and salary tiers using an ’IF/ELSIF/ELSE’ structure. I calculated his total potential earnings using ‘salary + (salary * NVL(commission_pct, 0))’.

Task C2: I retrieved course 103 details and queried the ‘ENROLLMENTS’ table to get the current enrollment count. I used an ‘IF/ELSIF’ structure checking percentage capacity thresholds (50%, 80%, 100%) to determine and print availability status.

Task C3: I calculated student 1020's age using ‘MONTHS_BETWEEN’. I evaluated his age bracket using an ‘IF/ELSIF/ELSE’ block and checked if his enrollment year was 2023 in a separate ‘IF’ statement.

Section D: CASE Statements and Expressions

Task D1: I fetched the score and stored grade for enrollment 5. I used a searched `CASE` statement placing ‘v_score IS NULL’ first, to convert numeric scores into letter grades, and then compared my computed grade with the stored grade.

Task D2: I used a simple `CASE` statement on ‘department_name’ to assign building codes, and a searched ‘CASE’ expression on ‘budget’ to evaluate funding status ('Well Funded', 'Adequately Funded', 'Underfunded').

Task D3: I fetched employee 14 and used a searched `CASE` with `LIKE` pattern matching to assign job title ranks (1 to 6) and rank titles. I used an `IF` statement to check promotion eligibility based on rank and salary thresholds.

SECTION E

Task E1: I implemented a basic `LOOP` with an `EXIT WHEN` condition to iterate through courses starting from ID 101. I accumulated tuition costs at RWF 150,000 per credit until total credits reached 15 or more, and then printed the final average cost per credit.

Task E2: I wrote a `WHILE` loop using an explicit cursor (`c_emp%FOUND`) over Computer Science employees. I tracked the total salary bill, counted high and low earners, identified the top earner, and printed the formatted summary report.

Task E3: I wrote a numeric `FOR` loop over student IDs 1001 to 1010. I used `CASE` statements to determine academic performance labels from GPA and course loads from enrollment counts, printing individual student cards and final category summary counts.

Section F: Combined Challenge

Task F1: I wrote a single, comprehensive anonymous block for employee 5 (Tom Engineer) combining all concepts.

  Step 1: I fetched his row using `%ROWTYPE`, calculated his service years as a decimal, and classified his service status.

  Step 2: I designed a custom pay grade structure (grades 1 to 5) using a `CASE` statement and checked if he qualified for a 10% salary raise.

Step 3: I used a cursor `FOR` loop over all employees in his department to calculate the department's highest salary, count his colleagues, and count how many colleagues earn more than him.

Step 4: I formatted and printed the final report using `TO_CHAR` with comma formatting.

Section G: SQL vs. PL/SQL Comparison

Task G1: I wrote a single plain SQL query using aggregate functions (`COUNT`, `SUM`, `AVG`, `CASE` inside `COUNT`, and `KEEP (DENSE_RANK FIRST)`) to calculate the exact same figures as my E2 PL/SQL report.

 SQL vs. PL/SQL Analysis 

1. Performance & Efficiency

  -Explain why plain SQL is significantly faster for data aggregation and reporting (like calculating department salary totals or average GPAs).
 - Detail how PL/SQL loops incur context switching overhead, switching execution back and forth between the PL/SQL engine and the SQL engine for every row, which consumes more memory and CPU time on large datasets.

2. When to Use Which (Your Practical Verdict)

-Use Plain SQL when: Performing summaries, aggregate reporting, filtering, or mass updates across table sets.

-Use PL/SQL when: Building complex multi-step business logic, executing transactional workflows (e.g. dynamic raises based on conditional rules), or when you need sequential row handling that plain SQL cannot easily express.

What I Learned

1. Schema Anchoring (%TYPE / %ROWTYPE): I learned how to anchor my variable declarations directly to database columns and tables, making my code dynamic and preventing unexpected breakage if table definitions change.

2. Control Structures: I gained hands-on experience deciding when to use `IF/ELSIF/ELSE`, simple `CASE`, or searched `CASE` based on whether I was evaluating discrete values, numerical ranges, or string pattern matches.

3. Iterative Flow Control: I mastered the mechanics of explicit exit conditions in basic `LOOP` statements, condition-driven execution in `WHILE` loops, and sequential range traversals in numeric and cursor `FOR` loops.

 Challenges I Faced & My Solutions

1. Printing Native BOOLEAN Types (Task B1):
   Challenge: When I tried to pass my `BOOLEAN` variable directly into `DBMS_OUTPUT.PUT_LINE`, Oracle threw a compilation error because `PUT_LINE` does not accept native Booleans

   Solution: I built an `IF/ELSE` block to convert my Boolean variable into explicit text ('TRUE' or 'FALSE') before passing it to `PUT_LINE.

2. Verifying Loop Output Accuracy (Task E2 & G1):
   Challenge: I needed to ensure my `WHILE` loop calculations in Task E2 matched the exact numbers from my SQL queries without missing rows or accumulating incorrectly.
   
   Solution: I ran my Task A1(a) query and Task G1 query to establish baseline totals, and verified that my Task E2 loop counters produced identical total salary bills and employee counts.

