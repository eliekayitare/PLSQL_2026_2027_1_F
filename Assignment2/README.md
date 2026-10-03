ISARO Kelly  20251SEN153

Section A - SQL queries
A1 (a) Department summary: I started from departments and used a LEFT JOIN to employees so departments with no employees (like English) still show up. I used CASE to change NULL totals into 0. For the number of courses I used a subquery, because joining courses in the same query would repeat the employee rows.
i also faced an issue of having duplicates in departments so i tried to delete the duplicates but my run statements had an issue and are not working and connecting back to XE is not working until i create another file so i run the code in terminal instead.

A1 (b) Departments over budget: I used HAVING SUM(e.salary) > d.budget because WHERE cannot filter on a SUM. The last column shows how much each department is over budget, biggest first.
i experienced the issue of duplicates here too so i had to run everything in the terminal.

I did not join courses in the same query because, One department has many employees and also many courses. If I join both tables to departments in one query, every employee gets matched with every course of that department. For example, Computer Science has 16 employees and 10 courses, so the join would give 16 x 10 = 160 rows. Then COUNT(e.employee_id) would say 160 employees, and SUM(e.salary) would be 10 times too big, because each salary is added once for every course.


Section B - Variables and data types
B1: I made variables for course name, credits, semester start date and a boolean. DBMS_OUTPUT cannot print a BOOLEAN, so I used an IF to copy it into a text variable ('TRUE' or 'FALSE') and printed that.

B2: I used SELECT INTO with %TYPE so the variables copy the column datatypes. It prints the course details and a "Limited seats available!" message when max students is 25 or less.

B3: I used %ROWTYPE to get the whole row of employee 22 (Amy Professor) in one variable. I worked out years worked with TRUNC(MONTHS_BETWEEN(...) / 12). Result: 12 years.


Section C - IF / ELSIF / ELSE
C1 Commission checker: For employee 1, I checked the commission and salary with an IF/ELSIF/ELSE chain. I used NVL to change a NULL commission into 0 so the total earnings calculation still works. Output: "High-value manager with commission", total potential earnings 89250.

C2 Course availability: I got the course info, then counted the students in enrollments. I compared the count with max_students (50%, 80% and full) to pick the message. Course 103 has 9 of 30 seats taken, so it says "Open, plenty of seats available".

C3 Student age check: I calculated the age of student 1020 (Mia Martin, 23) in whole years. One IF/ELSIF chain does the age group and a second separate IF does the enrollment year note.


Section D - CASE
D1 Score to grade: I used a searched CASE to change the score into a letter. I check for NULL first, because a NULL score would wrongly fall to F. Enrollment 5 has score 80, so the grade is B and it matches the stored grade.

D2 Department building codes: I used a simple CASE on the department name to get a building code, and a CASE directly inside PUT_LINE for the budget status. Computer Science gets BLD-CS | ICT Wing and "Well Funded".

D3 Job title rank: I used a searched CASE on the job title. The exact titles come first, then the ones using LIKE, then the rest. Employee 14 (Nina Professor) is an Assistant Professor, rank 3, so she is not eligible for promotion yet.


Section E - Loops
E1 Basic LOOP (tuition): I looped through the courses at RWF 150,000 per credit and stopped when the total reached 15 credits or more. Final result was 17 credits and RWF 2,550,000.

E2 WHILE loop (salary report): I loaded all Computer Science employees with BULK COLLECT and went through them with a WHILE loop. Result: 16 employees, total salary RWF 1,147,000, 5 high earners, 4 low earners, and the highest paid is Amy Professor (RWF 102,000).

E3 FOR loop (students): I looped through student IDs 1001 to 1010 and printed the GPA label and course load. Only 1008, 1009 and 1010 exist, so 3 students were printed.


Section F - Combined task
F1 Employee profile report: For employee 5 (Tom Engineer) I put four steps in one block: years of service, pay grade and raise check, a FOR loop over the department, and then the printed report. He is Senior Staff, pay grade 4, a raise is recommended (RWF 88,000), and 2 colleagues earn more than him.


Section G - One SQL query
G1: I did the same figures as E2 with only one SQL query. One subquery does the totals using COUNT, SUM, AVG and COUNT(CASE ...). Another subquery gets the top paid employee using ORDER BY salary DESC and FETCH FIRST 1 ROW ONLY. I joined them with CROSS JOIN. The numbers match E2 (16, 1147000, 5, 4, Amy Professor, 102000).


Challenges I faced
Machine Learning has ID 111, not 110 (B2). The question used a different course ID from what is in my table. When I checked the courses table, Machine Learning was 111, so I used course_id = 111 and then it worked.
Duplicate departments (A1). The numbers in A1 looked too big. For example Computer Science showed 48 employees but in E2 I counted only 16. 48 is exactly 3 times 16, so I think the departments table has the same department more than once and the join repeated the employees. The totals in A1 (b) are also bigger because of this.

Duplicates again in D2. When I selected the Computer Science row with SELECT * INTO, Oracle gave the error ORA-01422: exact fetch returns more than requested number of rows, because there was more than one Computer Science row. I fixed it by adding AND department_id = 10 in the WHERE. I also got a PLS-00103 error about the word AND while I was adding it. It was a syntax mistake and it worked after I fixed it.

Course ID skips 102 (E1). The course IDs go 101 then 103, so I could not just add 1 each time in the loop. I used a cursor with WHERE course_id >= 101 ORDER BY course_id, so it only reads the courses that really exist.

Students that do not exist (E3). IDs 1001 to 1007 are not in the students table, so the SELECT INTO raised NO_DATA_FOUND and stopped the whole loop. I put a small BEGIN ... EXCEPTION ... END block inside the loop so it prints "not found, skipped" and goes to the next ID.
Printing a BOOLEAN (B1). I learned that DBMS_OUTPUT cannot print a BOOLEAN, so I had to change it to text first.


Lessons I learned
Always check the real data first (IDs, duplicates, missing numbers) before trusting the question or my query. Many of my problems came from the data, not from the code.
Duplicate rows can make a JOIN give wrong totals. If a number looks too big, I should compare it with a simple count.
SELECT INTO needs exactly one row. If it finds none, it gives NO_DATA_FOUND, and if it finds many, it gives TOO_MANY_ROWS. Using a primary key or an extra condition like department_id helps.
%TYPE and %ROWTYPE are useful because the variables copy the column datatypes automatically.
NULL is not the same as 0. I need IS NULL and NVL, and in a CASE I should check NULL first.
The order of conditions in IF/ELSIF and CASE matters, because the first one that is true wins.
WHERE filters rows before grouping and HAVING filters after grouping.
A cursor is a better choice than adding 1 to an ID when the IDs have gaps.
In a loop, the exit check position matters. In E1 the check is after adding the course, so the total went to 17 and not exactly 15.
Handling an exception inside a loop lets the loop continue.
Doing the same task two ways (PL/SQL in E2 and one SQL query in G1) showed me that SQL is shorter, while PL/SQL gives more control.