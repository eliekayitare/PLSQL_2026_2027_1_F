# INSY 8311 – Database Development with PL/SQL
## Assignment 2 – PL/SQL Fundamentals
## **Names:**  NiyoKwizigirwa Carmel  
## **ID:** 29559  
## **Branch:** 29559_Carmel_Niyokwizigirwa_Assignment2

## 1. 
This assignment focuses on the basics of PL/SQL. it mostly looks at  variables, `%TYPE`, `%ROWTYPE`, `SELECT INTO`, conditional statements, CASE statements, LOOPS .

### 2. Approach Used
-  In Section A,I used SQL queries to get department information, employee salary totals, average salaries and course counts. For the department course count the student used a correlated subquery so that employee records would not affect the course count.
- In Section B, I declared variables and printed their values with DBMS_OUTPUT.PUT_LINE.I used %TYPE for variables that store values from database columns. And I also used %ROWTYPE in the employee task because the whole employee record was required.
- In Section C, I used IF, ELSIF and ELSE statements to make decisions. The decisions were based on employee commission, course enrollment and student age from their tables as well.
- In Section D, I was using CASE statements to classify grades, department building codes, budget status and employee job ranks. And I used both CASE and searched CASE to match the requirements of each task.
- In Section E I worked with the three types of loops needed by the assignment. I used a LOOP for tuition calculation a WHILE loop for the Computer Science salary report and a numeric FOR loop for the academic performance table.
- In Section F I did a combination of  PL/SQL concepts into a single employee profile report. And i used %ROWTYPE to retrieve the employee record statements to determine service status, a CASE statement for the pay grade and a FOR loop to analyze employees in the same department.
- I used Section G to create a SQL query that produces the same salary statistics as the E2 PL/SQL report and used this query to compare and verify the results from the loop-based solution.

### 3. Lesson Learnt
- the first lesson from the assignment is how PL/SQL blends SQL statements with programming logic. Of only retrieving data with SQL I stored values in variables made decisions with conditions, repeated operations with loops and displayed results using DBMS_OUTPUT.PUT_LINE.
- I also learnt the difference between %TYPE. %ROWTYPE. %TYPE is useful when a variable needs to store the value of one database column. %ROWTYPE allows a variable to hold a row from a table.
## 4. Challenges Faced
- One challenge I faced was learning how to choose between %TYPE and %ROWTYPE. At first I could not always decide whether I needed a column value or the entire row. After completing the tasks I realized that %TYPE belongs to column values while %ROWTYPE belongs to several values taken from the same row.
- Another Challenge is working without setting the server on
- The F1 task was another part because F1 combined several concepts from the previous sections into a single block. I had to keep track of the employees years of service pay grade raise status and department statistics within the same program.

### 5. Testing and Verification
Before testing the PL/SQL blocks I enabled server output using:
- sql:SET SERVEROUTPUT ON;