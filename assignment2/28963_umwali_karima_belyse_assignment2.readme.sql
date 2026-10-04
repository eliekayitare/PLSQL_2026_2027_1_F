PL/SQL Assignment 2: Fundamentals & Database Interaction

Student Name: Umwali Karima Belyse  
Student ID: 28963  
Course: INSY 8311  Database Development with PL/SQL  
Institution: Adventist University of Central Africa (AUCA)

TASK A: SQL Recap and Relational Granularity

What I Did and What I Got

Task A1(a): I used a LEFT JOIN between DEPARTMENTS and EMPLOYEES so departments without any staff (like English) wouldn't get left
 out. To get the course counts without messing up my employee calculations, I used a correlated subquery. The query gave me all 6
  departments ordered by salary bill, with Computer Science at the top 
  (15 employees, 10 courses, and a total salary bill of RWF 1,082,000).


 Task A1(b): I grouped the data by department and used HAVING SUM(salary) > budget to catch any departments going over budget.
  Computer Science was the only one that popped up, with a RWF 750,000 budget and a RWF 1,082,000 salary bill,
   putting it RWF 332,000 over budget.



Why Direct Joins Give Wrong Numbers

If you join EMPLOYEES and COURSES directly to DEPARTMENTS in the same FROM clause, SQL creates a Cartesian product.
 For Computer Science (15 staff and 10 courses), a direct join multiplies those rows into 15 x 10 = 150 total rows. 
 Summing salaries across those duplicated rows multiplies everyone's salary by 10, blowing the total bill up
  to RWF 10,820,000 instead of the real RWF 1,082,000. Using a correlated subquery for course counts keeps the calculations
   separate and the numbers accurate.
   Section B: Variables, Data Types and DBMS_OUTPUT

Task B1: Variable Declaration and Boolean Handling

What I Did: I created variables for the course name (VARCHAR2) credit value (NUMBER) semester start date 
(DATE set using the DATE keyword) and a BOOLEAN variable. Because Oracles DBMS_OUTPUT does not show BOOLEAN values 
directly I checked if the credit value is greater than or equal, to 3 and used an IF/ELSE statement to turn the result into 
a text string ('TRUE' or 'FALSE') before showing it.

Verification: The anonymous block ran without errors. Displayed the course name, credits, formatted semester
 start date (01-SEP-24) and heavy course status (TRUE) matching the layout the assignment asked for.

 Task B2: Fetching Data with SELECT INTO and %TYPE

What I Did: I used %TYPE to create variables that were connected exactly to the column definitions of the COURSES table so 
I did not have to make assumptions about the data types. Then I used SELECT INTO to get the course name, the instructor, the credits
 and the capacity for course_id 110 which's Machine Learning. Lastly I included an IF condition that checked if max_students was 25
  or less to show a seating alert.

What I Got: The block ran without any issues. Got Machine Learning, taught by Dr. Thomas with 4 credits and a capacity of 20.
 Since 20 is less, than the 25-seat limit it correctly showed the message " seats available!"

 
Task B3: Complete Row Fetching with %ROWTYPE and Date Arithmetic

 What I Did: I declared a record variable using EMPLOYEES%ROWTYPE to capture the row structure of the EMPLOYEES table at once.
  I fetched the record for employee_id 22 into this record variable using SELECT INTO. To handle the date requirements I extracted
   the hire year using EXTRACT(YEAR FROM hire_date). Calculated her complete years of service using 
   TRUNC(MONTHS_BETWEEN(SYSDATE, hire_date) / 12).

 What I Got: The block executed cleanly. Output Amy Professor, from the Computer Science department. It correctly formatted her
  salary as RWF 102,000.00 extracted her hire year as 2014 and computed 12 years worked at the university.

  Section C: IF / ELSIF / ELSE Conditional Logic
  
  Task C1: Employee Commission and Earnings Checker

What I Did: I used SELECT INTO to fetch the salary and commission percentage for employee_id 1 (John Manager). I wrote
 an IF/ELSIF/ELSE block to evaluate whether commission was null and whether salary crossed pay thresholds. I also calculated 
 potential earnings using NVL(commission_pct 0) so the math would not fail when commission is null.

What I Got: The block retrieved John Manager with a salary of RWF 85,000.00 and a commission rate of 0.05. Because commission is not
 null and salary exceeds 80,000 the block classified John Manager as "High-value manager, with commission". Calculated total 
 potential earnings of RWF 89,250.00.

 Task C2: Course Availability and Capacity Analysis
 What I Did: I got the number of seats for course_id 103 (PL/SQL Programming) from the COURSES table and counted how many students
  are in PL/SQL Programming by using SELECT COUNT(*) INTO. I then fed those numbers into an IF/ logic that checks if the enrollment
   reaches 50%, 80% or 100% of the maximum seats to decide if PL/SQL Programming is open or full. 
   What I Got: The query showed PL/SQL Programming has a maximum of 25 seats and a current enrollment of 10 students. 
   Because 10 is lower, than 12.5 which's half of 25 the logic marked PL/SQL Programming as 'Open plenty of seats available'.

 Task C3: Student Age Bracket and Cohort Analysis

What I Did: I queried student_id 1020 (Tom Clark) to get his date_of_birth and enrollment_date. I calculated his age using
 TRUNC(MONTHS_BETWEEN(SYSDATE date_of_birth) / 12). Got his enrollment year. I used an IF/ELSIF/ELSE block to put him into an age
  bracket and a second IF statement to check if he joined in 2023 or later.

What I Got: The run returned Tom Clark with an age of 22 years. The main logic put him into " student age" (ages 18 to 25) and 
because his enrollment date was, in 2024 the second check correctly said "Joined in 2024".

Section D: CASE Statements and Expressions
 Task D1: Score to Grade Conversion using CASE
  What I Did: I queried enrollment_id 5 from the ENROLLMENTS table to retrieve the stored score and the stored letter grade.
   I wrote a CASE statement. The CASE statement checks the score against standard grade boundaries. A is for 90 or more. B is for 80
    to 89.99. C is for 70 to 79.99. D is for 60 to 69.99. F is for below 60. If the score is null the CASE returns "Not graded".
     After the CASE runs I compared the grade that the CASE produced with the grade that was already, in the database. I wanted to
      see if they were the same. 
      What I Got: The query returned enrollment_id 5. The score was 80. The stored grade was B. The CASE statement produced the 
      letter grade B. The produced grade matched the stored grade. The program printed "Grade match: YES".

      Task D2: Simple CASE Statement and Budget Classification

What I Did: I retrieved the department budget for Computer Science from the DEPARTMENTS table. I used a CASE statement on the
 department name to assign the correct building code. I also used an inline CASE expression to check the department budget against
  funding levels—above 600,000 was labeled Well Funded, between 400,000 and 600,000 was Adequately Funded and below 400,000 was
   Underfunded.

What I Got: The block ran without errors. Returned the Computer Science department with a budget of RWF 750,000.00. The simple
 CASE correctly assigned the building code as "BLD-CS ICT Wing". Because 750,000 is greater, than 600,000 the budget classification
  was properly marked as "Well Funded".

  Task D3: Job Title Ranking and Promotion Eligibility Analysis

What I Did: I looked up employee_id 14 (Nina Professor) to get her name and job title and salary from the EMPLOYEES table. I wrote
 a CASE statement that used pattern matching with LIKE operators to give a numerical rank and a rank title based on job categories.
 
  Then I checked if she was eligible for promotion using a statement that needed a rank number of 2 or higher and a salary under
   100,000.

What I Got: The block found Nina Professor with a job title of Assistant Professor and a salary of RWF 88,000.00. The searched CASE
 statement correctly placed her in Rank 3 ("Junior Academic"). Since Rank 3 is not Rank 2 or better the logic correctly said 
 "Not eligible, for promotion yet".

 Section E: Loops

Task E1: Basic LOOP Tuition Fee Calculator

What I Did: I implemented a LOOP construct with an EXIT WHEN condition to iterate through courses starting from course_id 101.
 In each iteration I fetched the course name and credits accumulated running totals for credits and tuition based on a rate of 
 RWF 150,000 per credit. Incremented the course ID. The LOOP evaluated credits at the end of each pass and exited as soon as total
  credits reached or exceeded 15. Finally I calculated the cost per credit across the accumulated courses.

What I Got: The LOOP executed across 5 iterations (course_id 101 through 105). At course_id 104 running credits stood at 14. 
Adding course_id 105 brought credits to 17 successfully satisfying the exit condition. The total final tuition was computed at 
RWF 2,550,000.00 yielding an average cost, per credit of RWF 150,000.00.



Task E2: WHILE Loop Department Salary Report

What I Did: The WHILE loop began by opening a cursor that pulls all employees from the Computer Science department. The WHILE loop
 fetched the row and then kept looping while c_cs_emps%FOUND stayed true. During each cycle of the WHILE loop the WHILE loop added 
 salaries to a running total counted how many employees were seen and used IF checks to note earners (salary more than 75,000) and 
 low earners (salary less than 65,000). The WHILE loop also kept track of the earner by updating variables whenever a higher salary
  appeared.

What I Got: The WHILE loop handled all 15 Computer Science employees giving a salary bill of RWF 1,082,000.00 and an average salary
 of RWF 72,133.33. The WHILE loop found 5 earners and 4 low earners and it correctly named Amy Professor as the highest-paid employee 
 in the department, with a salary of RWF 102,000.00.

 Task E3: FOR Loop Academic Performance Table

What I Did: I used a FOR loop to iterate through student IDs from 1001 to 1010. For each student I fetched the student name and 
student GPA counted the course enrollments and categorized the student using two separate CASE statements. The first CASE statement 
mapped student GPA to honors (Summa Cum Laude, Magna Cum Laude, Cum Laude, Satisfactory, Probation) while the second CASE statement
 mapped enrollment count to course load categories (Under‑enrolled, Normal Load, Full Load). I also updated summary counters, 
 for each performance tier.

What I Got: The block executed across all 10 students and produced a formatted table. Summa Cum Laude recorded one student Magna 
Cum Laude recorded two students Cum Laude recorded two students Satisfactory recorded three students and Probation recorded two 
students. Alice Johnson was flagged as Full Load while all other processed students fell into the Normal Load bracket.

Section F: Combined Challenge

Task F1: Employee Profile Report

What I Did: I built an anonymous PL/SQL block that brought together all the concepts from Sections B through E. I focused on
 employee_id 5 who is Tom Engineer. I used EMPLOYEES%ROWTYPE to retrieve Tom’s record. Then I calculated his years of service using
  the MONTHS_BETWEEN function. Based on the result I categorized his tenure using IF/ELSIF/ELSE statements. I mapped his salary of
   RWF 80,000 to custom Pay Grade thresholds with a CASE statement. I checked whether he qualifies for a raise based on his tenure 
   and earnings. Next I ran a cursor FOR loop over all employees in the Computer Science department. This allowed me to count how 
   many colleagues work in that department find the salary in the department and count how many employees earn more than Tom.
    Finally I formatted all this information into a consolidated employee profile report and printed it.

What I Got: Tom Engineer was found to have 7.0 years of service which places him in the Senior Staff category. His salary of 
RWF 80,000 matched Pay Grade 3 which triggered a recommendation for a raise. The proposed new salary was set at RWF 88,000. 
The department loop revealed that there are 14 employees in the Computer Science department. The highest salary in the department
 is RWF 102,000. Two colleagues earn more, than Tom.

Section G: SQL

Task G1: Plain SQL Department Salary Aggregation vs PL/SQL Comparison

What I Did: I wrote a standard SQL query using aggregate functions like COUNT, SUM, AVG and MAX. I also used aggregation with COUNT and
 CASE and Oracle’s KEEP (DENSE_RANK LAST) clause to get salary metrics for the Computer Science department. I compared the results of
  this query directly with the output from Task E2, which used a WHILE loop in PL/SQL.

What I Got: The SQL query returned one row with the following data: 15 total employees, a salary of RWF 1,082,000 an average 
salary of RWF 72,133.33 5 employees earning more than 75,000 4 employees earning less than 65,000 and Amy Professor listed as the 
highest-paid employee at RWF 102,000. These values matched with the results from Task E2 with 100% accuracy.

Comparative. Practical Choice: In real-world enterprise database development I would strongly prefer the SQL approach used in 
Task G1
 over the procedural row-by-row PL/SQL iteration in Task E2. Pure SQL operates on sets of data inside the database engine. T
 his allows Oracle’s query optimizer to use indexes enable execution and take advantage of efficient low-level memory structures. 
 
 On the hand using a PL/SQL loop forces the system to switch between the SQL engine and the PL/SQL engine, for each row which adds
  unnecessary overhead and slows performance. PL/SQL is best suited for business logic multi-step transactions or operations that
   require procedural control.. For reporting and data aggregation set-based SQL is always the better choice because it is faster more
    efficient and easier to maintain.
    
    In real-world enterprise database development I would choose SQL (Task G1) over procedural row-by-row
     PL/SQL iteration (Task E2). Plain SQL uses set-based operations, inside the database engine. 
     This allows the Oracle query optimizer to use indexes run in parallel and work with optimized
      C-level memory structures. Procedural loops make the SQL engine and PL/SQL engine switch back
       and forth. This adds overhead. PL/SQL is best used for procedural business workflows or
        multi-step transactional logic. Reporting and data aggregation should always use set-based
         SQL. Set-based SQL gives the performance and efficiency. Plain SQL is the choice. Set-based
          SQL is the choice. The best choice is set-based SQL.


    Working through this assignment gave me hands-on experience in building complete PL/SQL solutions on Oracle XEPDB1. 
    I spent time designing and running everything from SQL queries to procedural blocks that used simple and searched CASE statements,
     basic loops and WHILE loops and FOR loops %ROWTYPE records and explicit cursors. I also got to compare row-by-row procedural loop
      processing against set-based SQL queries, which gave me a much clearer picture of database performance and efficiency. One of the
       hurdles I hit was getting an error in Task E3 when trying to handle exceptions inside a loop. The PL/SQL compiler threw a 
       syntax error because I had improperly placed the block scope for the inner exception handling. To fix this I restructured the
        loop body by wrapping the SELECT INTO statements in an inner BEGIN...EXCEPTION...END block. This allowed the loop to catch
         NO_DATA_FOUND gracefully for missing IDs and keep iterating without crashing the script—a fix that really clicked for me on 
         how exception scoping works, in database development.
         