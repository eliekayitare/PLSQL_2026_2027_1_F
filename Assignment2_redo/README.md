###### **INSY 8311 – Database Development with PL/SQL: Assignment 2**

###### **Student Name:** MARARA Ishimwe

###### **Student ID:** 20251SEN045

###### **Group:** F







##### **Approach**



* **Plain SQL first (Section A).** A1 (a) uses a LEFT JOIN from DEPARTMENTS to EMPLOYEES so departments with no employees still appear, and a correlated subquery for the course count. NVL turns missing values into 0.
 A1 (b) uses GROUP BY with HAVING to keep only departments whose total salary bill is greater than their budget.
* **Why employees and courses are not joined together in A1.** Joining both EMPLOYEES and COURSES to DEPARTMENTS in one query pairs every employee of a department with every course of that department. Each row is repeated, so COUNT, SUM and AVG are inflated and the counts are wrong. The course count is therefore taken with a separate correlated subquery.
* **Variables and types (Section B).** I used %TYPE and %ROWTYPE so the variables always follow the table structure, and SELECT ... INTO to fetch single rows. Because DBMS\_OUTPUT cannot print a BOOLEAN, I converted it to text with a CASE expression.
* **Conditions (Section C).** I used IF / ELSIF / ELSE so that exactly one message prints. NVL handles a NULL commission, and the most restrictive condition is tested first in the availability check in C2.
* **CASE (Section D).** I used a searched CASE for the score ranges and job titles (testing for NULL first), a simple CASE for the building codes, and a CASE expression directly inside PUT\_LINE for the budget status.
* **Loops (Section E).**

  * E1 uses a basic LOOP with EXIT WHEN to stop at 15 credits.
  * E2 uses an explicit cursor and a WHILE loop that runs while %FOUND is true, with one fetch before the loop and one at the end of each pass.
  * E3 uses a numeric FOR loop with an inner block and a NO\_DATA\_FOUND handler so a missing student does not stop the loop.
* **Combined block (Section F).** F1 is one anonymous block for employee 5 that combines %ROWTYPE, IF / ELSIF / ELSE, CASE and a FOR loop. The pay grade ranges are stated in a comment inside the block.
* **Comparing approaches (Section G).** G1 returns the same figures as E2 in one set-based query, using CASE inside SUM for the earner counts and a subquery for the highest-paid employee. The E2 and G1 outputs, and the Computer Science row of A1 (a), must show the same numbers. In practice I would use the plain SQL query because it is shorter, easier to read and maintain, and usually faster than looping row by row in PL/SQL. PL/SQL loops are better when the task needs procedural logic, such as complex per-row decisions, calling other procedures or exception handling.

##### 

##### **Lessons Learned**



* How to declare variables and use %TYPE and %ROWTYPE so code follows the table structure.
* How to control program flow with IF / ELSIF / ELSE and with simple and searched CASE statements and expressions.
* How basic LOOP, WHILE and FOR loops differ, and how an explicit cursor works with %FOUND.
* How to format output with TO\_CHAR, RPAD and DBMS\_OUTPUT, and how to print a BOOLEAN.
* How a single set-based SQL query can replace a PL/SQL loop.





##### **Challenges Faced**



* Handling NULL values in conditions and calculations, for example with NVL.
* Ordering IF / ELSIF conditions so the correct branch runs, especially for the availability ranges in C2.
* Remembering to fetch before the WHILE loop and again at the end of each pass.
* Making the PL/SQL totals agree with the SQL results from A1 and G1.
* Printing a BOOLEAN with DBMS\_OUTPUT, which cannot display it directly, so I had to convert it to text with a CASE expression (B1).
* Formatting output to match the required layout, such as thousands separators and alignment, using TO\_CHAR format masks and RPAD (E3 and F1).

## 

