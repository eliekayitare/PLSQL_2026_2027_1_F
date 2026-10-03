Approach Used in Assignment 2 

Student: MELISSA FRED
ID: 20251SEN184

A brief description of how each task was solved using Oracle SQL and PL/SQL.

A. SQL Queries
A1(a): Joined departments to employees with a LEFT JOIN, grouped by department, and used a subquery to count courses.
A1(b): Grouped employees by department and used HAVING to keep departments whose total salary exceeds their budget.

B. Variables and Data Types
B1: Declared variables for the course details, converted the BOOLEAN flag to text, and printed the values.
B2: Used SELECT INTO with %TYPE variables to fetch course 110, then checked the seat count.
B3: Fetched employee 22 into a %ROWTYPE record and calculated years of service from the hire date.

C. IF Statements
C1: Used IF/ELSIF/ELSE on commission and salary to classify the employee, then added up total earnings.
C2: Compared the enrollment count of course 103 with its capacity to report full, limited or available.
C3: Calculated the student's age from the birth date, classified it with IF, and checked the enrollment year.

D. CASE Expressions
D1: Turned the score into a grade with a searched CASE and compared it with the stored grade.
D2: Used a simple CASE for the building code and a searched CASE for the budget status.
D3: Assigned a rank with a searched CASE, then used IF to check promotion eligibility.

E. Loops
E1: Used a basic LOOP over courses and exited once total credits reached 15.
E2: Used a WHILE loop over Computer Science employees to total salaries and find the top earner.
E3: Used a numeric FOR loop over student IDs and classified each by GPA and course load.

F. Combined Task
F1: Combined %ROWTYPE, CASE, IF and a FOR loop to analyse one employee and list their colleagues.

G. Comparison
G1: Rewrote E2 as one plain SQL query and compared its result with the PL/SQL output.

Lessons Learned
- A single SQL query (G1) can replace a PL/SQL loop (E2) and is shorter; loops suit row-by-row logic.
- CASE is an expression usable inside SQL, while IF is a PL/SQL control statement.
- %TYPE and %ROWTYPE keep
Challenges Faced

1. Wide output spacing: Results and printed numbers appeared with large gaps, because Oracle pads columns to their full width and TO_CHAR reserves room for a sign. I fixed it by adding FM to the format masks and adjusting the COLUMN and LINESIZE settings.

2. Printing a BOOLEAN (B1): DBMS_OUTPUT.PUT_LINE cannot print a BOOLEAN directly, so I converted it to text with CASE before printing.

3. Inflated totals (A1(a)): Joining courses as well as employees would have multiplied the rows and inflated the totals. A subquery for the course count avoided this.

4. Loop exit conditions (E1 to E3): I had to choose between LOOP, WHILE and FOR, and make sure each loop had an exit condition so it could not run forever.

5. Date calculations (B3, C3): Subtracting dates gives days, not years, so I used MONTHS_BETWEEN and TRUNC to get whole years.