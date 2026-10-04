# Assignment 2 - PL/SQL Fundamentals(Variables, Conditions and Loops) Released

Student: Nyange Arnold | ID: 23094 | Branch: 23094\_nyange\_arnold\_assignment2

##### How I tested my work

I ran every block in Oracle SQL Developer while connected to XEPDB1 as the
lecturer user. For every PL/SQL block I typed SET SERVEROUTPUT ON first so the
messages would show, then ran the whole block with the / at the end. I checked
the printed output against the data I already knew (for example employee 22 is
Amy with 102000 salary, and the Computer Science department has 16 employees
and a 750000 budget). Whenever my output was different, I fixed the LOGIC of
the block and ran it again instead of just changing the printed text.

##### Results I observed

##### Section A - Summary Queries



* A1(a): I grouped employees by department and used a correlated subquery to
count each department's courses separately. I got 6 rows and English showed 0
employees because no employee works there. Computer Science had 16 employees
and a total salary of 1147000.
* A1(b): I joined employees to departments with HAVING, keeping only
departments whose salary total is above the budget. I got 1 row: only
Computer Science is over budget, by 397000 (1147000 salary against 750000
budget).

##### Section B - Variables, %TYPE and %ROWTYPE



* B1: I stored values in variables and printed them. This showed me the basic
structure of a PL/SQL block (DECLARE, BEGIN, END).
* B2: I used SELECT INTO with %TYPE variables to load course 110 Machine
Learning (4 credits, 20 max seats). %TYPE takes the data type from the
column automatically.
* B3: I loaded the whole row of employee 22 into ONE %ROWTYPE variable, which
is easier than declaring many %TYPE variables. Amy is a Full Professor with
102000 salary.

##### Section C - Conditional Logic (IF)



* C1: I checked the commission of a salesperson with IF/ELSIF. Employee John
has a 5% commission, so his bonus was 4250.
* C2: I compared the seats enrolled to the seat capacity of course PL/SQL (10
into 25) and reported where seats were left.
* C3: I calculated the student's age from the birth date with MONTHS\_BETWEEN,
split it by whole years, and compared it to the 18 limit using IF/ELSE.
Student 1020 Tom Clark (age 22) was counted as a traditional student.



##### Section D - CASE Expressions



* D1: I used a searched CASE to convert the score 80 of enrollment 5 into
grade B, then compared it with the stored grade. They matched (YES), which
proved the CASE formula agreed with the database.
* D2: I used a simple CASE on the department name to return a building code.
Computer Science returned BLD-CS and the ICT Wing, and the budget check
classified the department as Well Funded.
* D3: I used CASE with RANK() to turn job rank into a label. Nina (rank 3)
became a Junior Academic and was not eligible for a top scholarship.



##### Section E - Loops



* E1: A basic LOOP ran until the credits reached 17. Because THIS loop cannot
count by itself, I had to add an EXIT WHEN condition. It printed the fees
from 13 to 17 credits and the total 2550000 RWF.
* E2: A WHILE loop ran while the cursor still had rows (%FOUND). It produced
the Computer Science report: 16 employees, 1147000 total, average 71687.5,
5 high earners, 4 low earners, and Amy as the highest paid (102000). This
matched the A1(a) numbers, which confirmed the loop logic.
* E3: A FOR loop counted from 1001 to 1010 by itself, so no counter or EXIT
was needed. I printed one line per student with a GPA label (from CASE) and
a load label (from the enrollment count). It printed 10 students, and among
them 1 Summa Cum Laude and 2 Probation.



##### Section F - Bonus Challenge



* F1: I combined %ROWTYPE, MONTHS\_BETWEEN, IF/ELSIF, CASE and a FOR loop into
one report for employee 5 (Tom Engineer). He has about 7.1 years of service
(Senior Staff), pay grade 3, an 88000 proposed salary (10% raise because his
service is above 3 years and his salary below 85000), 15 colleagues in
Computer Science, and 2 of them earn more than him.



##### Section G - Comparing SQL and PL/SQL



* G1: I rewrote the salary report as a single plain SQL query using CASE
inside SUM and the KEEP clause for the highest paid name. It returned
exactly the same figures as the WHILE loop, showing that one SQL statement
can summarise data quickly, while PL/SQL can print a formatted report and
add extra logic.



##### Problems I faced and lessons



* ORA-00937 error: when I put MAX(salary) and a subquery for the name in the
same SELECT list, Oracle refused it because they cannot be mixed without a
GROUP BY. I solved it with KEEP (DENSE\_RANK FIRST ORDER BY salary DESC),
which picks the name next to the maximum salary in one aggregate.
* A FOR loop is the easiest loop to control because it handles the counter
and the stopping condition itself.
* A basic LOOP is the most dangerous because without EXIT WHEN it would run
forever.
* %ROWTYPE saves time when I need many columns of one row.
* Comparing calculated values with stored values (D1) is a good way to verify
that my CASE logic agrees with the database.

