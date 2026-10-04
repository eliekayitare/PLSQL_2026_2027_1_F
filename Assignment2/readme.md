Assignment 2: PL/SQL Fundamentals (Variables, Conditions and Loops) 

Name: Nurssah ufitinema 

ID:29584 

Course Name: Database Development with PL/SQL  

Course Code: INSY 8311 

INTRODUCTION: 

This readme shows my works for Database Development with PL/SQL, Assignment 2, where I wrote and tested my code in SQL Developer. 

Before starting, I checked my tables against the install guide. My employee counts did not add up at first, and some Engineering salaries were wrong. I fixed them. 

I also fixed my E1 code because the tuition total was not added correctly. In this assignment, I learned how to use cursors, variables, %type and %ROWTYPE. 

My Approach 

I did one task at a time. Wrote the SQL first, then the PL/SQL blocks, and I run each one before moving on. 

Testing and Verification  

I run every block in SQL developer and compare the output with what l expected 

ForA1(a), I added up the employees table and the courses table. My first output showed 39 employees, so I checked my data with the install guide, and then l got 40 employees and 15 courses. Also saw the Engineering salaries were wrong, so l fixed them and ran the query again 

In A1(b), my first answer for the amount over budget was wrong. I had taken the budget away inside the sum. After fixed it, only Computer Science was over budget by 397000 

In B1, l changed my output, so it looked the same in the assignment. 

In E1 my first tuition total was only 450000. That was too small for 17 credits. I changed the code to add the tuition each time, and the total became RWF 2550000. 

In F1 my first report showed the wrong value for the raise status and the highest salary. I fixed the variable until the report was correct. 

InE2, I compared my output with the Computer Science row in A1(a). Both showed 16 employees and RWF 1147000. 

Challenges 

My engineering salaries were wrong, so I fixed them. In E1 my tuition total was too small because I replace it each time instead of adding it. In F1 my report first printed the wrong values, at first my output did not show until I used to run a statement(F5). 

Why Joining two tables gives wrong counts(A1) 

If I join both employees and courses to departments in one query, each employee row is repeated for each course. A department with 5 employees and 3 courses gives 15 rows, so the counts and the salary total come out too big. That is what I used a subquery to count the courses. 

Technologies I used 

Oracle Database 21c Express Edition 

Oracle SQL Developer 

SQL AND PL/SQL 

Git 

Database Schema 

The project uses five tables: 

1. students (student_id, first_name, last_name, email, phone, date_of_birth, enrollment_date, gpa, status) 

2. courses (course_id, course_name, course_code, credits, instructor, department, max_students, semester) 

3. enrollments (enrollment_id, student_id, course_id, enrollment_date, grade, score, status) 

4. employees (employee_id, first_name, last_name, email, phone, hire_date, job_title, salary, commission_pct, department, manager_id) 

5. departments (department_id, department_name, manager_id, location, budget) 

 

The project uses five tables: 

Requirements 

Before running the file, you need 

Oracle Database installed and connected 

The lecturer user in XEPDB1 

The five tables created with their data 

How to tun 

Open the .sql file in Oracle SQL Developer and connect the database 

Run SET SERVEROUTPUT ON first 

Select one block, from its header down to the/ 

Press F5(Run Script). The output shows in the Script tab 

 