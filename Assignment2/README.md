# Assignment 2 – PL/SQL Fundamentals

**Course: INSY 8311 – Database Development with PL/SQL
**Name: Munana Leslie
**ID: 29638

## Introduction

This assignment is about the basic concepts of PL/SQL. I worked with variables, `%TYPE`, `%ROWTYPE`, `SELECT INTO`, IF statements, CASE statements, loops, and cursors.

I used the AUCA database with the following tables:

* STUDENTS
* COURSES
* ENROLLMENTS
* EMPLOYEES
* DEPARTMENTS

I ran my queries and PL/SQL blocks in Oracle SQL Developer.

## Section A – SQL Recap

In A1(a), I used `DEPARTMENTS` as the main table and a `LEFT JOIN` with `EMPLOYEES`. I did this because I wanted departments with no employees to still appear.

I used `COUNT(e.employee_id)` instead of `COUNT(*)` so that a department with no employees would show 0 employees. I also used `NVL` for the salary calculations so that NULL values would not cause problems.

For the number of courses, I used a subquery to count the courses for each department.

Joining EMPLOYEES and COURSES to DEPARTMENTS in the same query would give wrong counts because of row multiplication. the database would pair every employee in a department with every course in that department

In A1(b), I used `GROUP BY` and `HAVING` to find departments where the total employee salary was greater than the department budget.

From my output, Computer Science had a total salary bill of RWF 1,147,000, while Mathematics had RWF 330,000. These were the departments shown as being over budget.

## Section B – Variables and DBMS_OUTPUT

### B1

In B1, I created variables for the course name, credits, semester start date, and whether the course was a heavy course.

I used `%TYPE` for the course name and credits. The values were fetched  from the `COURSES` table using `SELECT INTO`.

The output I got was:

* Course: Database Management Systems
* Credits: 4
* Semester Start: 01-SEP-24
* Heavy Course: TRUE

I used a CASE expression to print the Boolean value as TRUE or FALSE.

### B2

For B2, I again used `%TYPE` and `SELECT INTO`. This time I retrieved information about course ID 110.

The output was:

* Course: Machine Learning
* Instructor: Dr. Thomas
* Credits: 4
* Max Students: 20
* Limited seats available!

The IF statement checked whether the maximum number of students was 25 or less.

### B3

For B3, I used `%ROWTYPE` to store the complete employee record for employee ID 22.

The output showed:

* Name: Amy Professor
* Department: Computer Science
* Salary: RWF 102,000
* Hire Year: 2014
* Years at the university: 12

I used `MONTHS_BETWEEN` and divided by 12 to calculate the number of years, then used `TRUNC` to get complete years.

## Section C covered using IF, ELSEIF AND ELSE

### C1

In C1, I checked the commission and salary of employee ID 1.

The result was: "High-value manager with commission"

The total potential earnings were 89,250 rwf

I used `NVL` in the calculation so that a NULL commission would be treated as zero.

### C2
I checked course ID 103 and counted the students in `ENROLLMENTS`.

My output was:
 Maximum capacity: 25
 Current enrollment: 9
 Availability: Open, plenty of seats available

This output stems from assignment 1 part e which deleted some of the data 
### C3

For C3, I used `%ROWTYPE` to get the information for student ID 1020.

The output showed:

 Student: Tom Clark
 Age: 22
 Traditional student age
 Joined in 2024

I calculated the age using `MONTHS_BETWEEN` and then used IF/ELSIF/ELSE to classify the student.

## Section D: CASE Statements

### D1

In D1, I used CASE to convert a score into a letter grade.

For enrollment ID 5, my output was:

 Score: 80
 Stored grade: B
 Computed grade: B
 Grade match: YES

This also allowed me to check whether the calculated grade was the same as the grade already stored in the database.

### D2

For D2, I worked with the Computer Science department.

The output was:

 Department: Computer Science
 Building: BLD-CS | ICT Wing
 Budget: RWF 500,000
 Budget status: Adequately Funded

I used a simple CASE for the building and another CASE expression for the budget status.

### D3

For D3, I checked employee ID 14 and used CASE to assign a rank based on the job title.
The output was as shown in my pdf report:

 Name: Nina Professor
 Job title: Assistant Professor
 Rank number: 3
 Rank title: Junior Academic

The output also showed that the employee was not eligible for promotion yet

## Section E: Loops

### E1

For E1, I used a basic LOOP to calculate tuition.

I started from course ID 101 and continued adding courses until the total credits reached at least 15.

The loop processed the courses and gave the following results:

 Total credits: 17
 Total cost: RWF 2,550,000
 Average cost per credit: RWF 150,000

The rate I used was RWF 150,000 per credit.

### E2

For E2, I used an explicit cursor and a WHILE loop to go through the Computer Science employees.

For each employee, I added the salary and checked whether the salary was above RWF 75,000 or below RWF 65,000. Ny query also returns the highest paid employee

My output was:

 Total Employees: 16
 Total Salary Bill: RWF 1,147,000
 Average Salary: RWF 71,687.50
 High Earners(>75k): 5
 Low Earners (<65k): 4
 Highest Paid: Amy Professor – RWF 102,000

What I learned from this section is that I needed to fetch the first row before the WHILE loop and then fetch the next row at the end of the loop. Because when you open a cursor, nothing is fetched yet, then give NULL and the while loop with a NULL condition wouldn't run. 
The first FETCH reads the first employee and sets %FOUND to TRUE or FALSE
The second loop goes at the end of the loop 

### E3

For E3, I used a FOR loop for student IDs 1001 to 1010.

For each student, I got the GPA and counted their enrollments. I then used CASE to determine their academic performance and course load.

The output processed 10 students.

The final performance counts were:

 Summa Cum Laude: 1
 Magna Cum Laude: 2
 Cum Laude: 2
 Satisfactory: 3
 Probation: 2

## Section F

For F1, I combined several of the PL/SQL concepts from the previous sections.

I used employee ID 5 and retrieved the employee using `%ROWTYPE`.

The output showed:

 Employee: Tom Engineer
 ID: 5
 Department: Computer Science
 Job Title: Software Engineer
 Hire Date: 15-SEP-19
 Years of Service: 7.0
 Service Status: Senior Staff
 Salary: RWF 80,000
 Pay Grade: 4
 Raise Status: Raise recommended
 Proposed Salary: RWF 88,000
 Department Colleagues: 15
 Department Highest Salary: RWF 102,000
 Colleagues Earning More: 2

For the pay grade, I used these ranges:

| Salary               | Pay Grade |
| -------------------- | --------: |
| Below RWF 55,000     |         1 |
| RWF 55,000 – 64,999  |         2 |
| RWF 65,000 – 74,999  |         3 |
| RWF 75,000 – 84,999  |         4 |
| RWF 85,000 and above |         5 |

The employee received a recommended raise because the years of service were more than three and the salary was below RWF 85,000.

## Section G – SQL Comparison

In G1, I wrote a normal SQL query to produce the same salary information that I calculated using the E2 cursor and WHILE loop.

The result was:

 Total Employees: 16
 Total Salary Bill: RWF 1,147,000
 Average Salary: RWF 71,687.50
 High Earners: 5
 Low Earners: 4
 Highest Paid: Amy Professor
 Highest Salary: RWF 102,000

The results matched the E2 output.

I found this comparison useful because E2 does the work step by step using a cursor and a loop, while G1 gets the same information using one SQL query.

## Testing and Verification

I ran the queries and PL/SQL blocks in Oracle SQL Developer and checked the results in the output window. My pdf report has the screenshots for the output

The two methods gave the same results:

 16 employees
 RWF 1,147,000 total salary
 RWF 71,687.50 average salary
 5 high earners
 4 low earners
 Amy Professor as the highest-paid employee
 RWF 102,000 as the highest salary

## Challenges I Faced

The main challenge for me was understanding how the different PL/SQL structures work, especially the loops.

The WHILE loop in E2 was a little confusing because of the cursor and FETCH statements. I had to understand that the first row has to be fetched before the loop and that another FETCH is needed to move to the next row.

I also had to be careful with the conditions in the CASE and IF statements because the order of the conditions affects the result.

Another thing I noticed was that changes made in Assignment 1 affected some of the results in this assignment. 

## What I Learned

This assignment helped me understand the difference between normal SQL and PL/SQL better.

I learned how to:

* declare variables;
* use `%TYPE`;
* use `%ROWTYPE`;
* return values using `SELECT INTO`;
* use simple and searched CASE;
* use LOOP, WHILE, and FOR loops;
* work with cursors;
* display results using `DBMS_OUTPUT`;
* calculate values using database data;
* compare PL/SQL results with normal SQL results.
