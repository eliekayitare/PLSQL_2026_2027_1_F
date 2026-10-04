# PL/SQL Assignment: Queries, Conditions, CASE and Loops

**Student:** Kirenga Aime Jules
**ID:** 27345

## About this project

This assignment is about writing SQL queries and PL/SQL blocks in Oracle SQL Developer. It uses the university database with students, courses, enrollments, employees and departments. The work is split into sections:

- **A:** two SQL queries about departments
- **B:** variables, %TYPE, %ROWTYPE and DBMS_OUTPUT
- **C:** IF / ELSIF / ELSE
- **D:** CASE statements and expressions
- **E:** loops (basic LOOP, WHILE and FOR)
- **F:** one big employee profile report that uses everything together
- **G:** one SQL query that gives the same answer as my E2 report

The submission has three files: the `.sql` file with all the code, the PDF report with every block and a screenshot of its output, and this README.

## The approach I used

**Before writing any code**, I first needed to know the exact table and column names. I ran a query on `user_tab_columns` in SQL Developer and copied the result. This helped me avoid guessing column names. I also noticed that `department` in EMPLOYEES and COURSES is a text column (the department name), not an ID, so I joined and filtered using the name.

**For every task**, I followed the same steps:

1. Read the task carefully and find the exact construct it asks for (for example a WHILE loop, a searched CASE or %ROWTYPE).
2. Write the code with that construct.
3. Run it in SQL Developer and read the output.
4. Check if the numbers make sense, then take a screenshot for the report.

**Some choices I made on purpose:**

- I used `%TYPE` and `%ROWTYPE` whenever a variable holds a column value, so I never had to guess a data type.
- I did not type in numbers I could get from the database. For example, in E2 the number of Computer Science employees is counted by the code, not typed by me.
- In A1(a) I started from DEPARTMENTS and used a LEFT JOIN, so a department with no employees (English) still shows up with 0. I counted `employee_id` instead of using `COUNT(*)` so an empty department gives 0 and not 1.
- In A1(b) I used GROUP BY with HAVING, because WHERE cannot filter on a total like the salary bill.
- In E1 I used a cursor so the loop reads courses in `course_id` order starting from 101, and it stops once the credits reach 15 or more.
- In E2 I used a cursor with a WHILE loop, and then checked that my totals match the Computer Science row of A1(a).
- In F1 I wrote my pay grade ranges in the comment, as the task asked.
- In every block of the `.sql` file I put the header with the task name, my name and my ID, and then one short comment block that explains the code in simple words.

### Why joining EMPLOYEES and COURSES to DEPARTMENTS in one query gives wrong counts

If both tables are joined to DEPARTMENTS in the same query, every employee gets matched with every course of that department. A department with 5 employees and 3 courses would give 15 rows, so the counts become wrong and each salary is added 3 times in the total. That is why I counted the courses with a correlated subquery, so the courses are counted separately and do not multiply the employee rows.

### SQL or PL/SQL for the G1 comparison

The G1 query and the E2 report gave the same results: 16 employees, a total salary bill of RWF 1,147,000, an average salary of RWF 71,687.50, 5 high earners, 4 low earners, and Amy Professor as the highest paid at RWF 102,000. These also match the Computer Science row in A1(a). In real life I would use the plain SQL query. It is one statement, it is easier to write and read, and the database does the counting and adding for me. The PL/SQL block needed a cursor, a loop and six variables to keep the totals. I would only use PL/SQL when I need to do several different things for each row.

## Lessons I learned

- **DBMS_OUTPUT cannot print a BOOLEAN.** In B1 I had to change the TRUE/FALSE value into text with a CASE before printing it.
- **%TYPE and %ROWTYPE save a lot of trouble.** The variables follow the column automatically, so there is no guessing.
- **COUNT(\*) and COUNT(column) are not the same.** COUNT(\*) counts rows, so an empty department gives 1 after a LEFT JOIN. COUNT(column) gives 0.
- **WHERE and HAVING do different jobs.** WHERE filters rows before grouping, and HAVING filters after the totals are calculated.
- **The order of conditions matters.** In C2 I checked the FULL case first so it could not be skipped. In the CASE blocks I tested from the highest value down, so there are no gaps between ranges.
- **Joining two tables to one table can multiply rows.** This is why the course count is done in a subquery.
- **Some results depend on today's date.** Years worked, age and years of service use `SYSDATE`, so they can change on another day.
- **Running a read-only block again is safe.** None of my blocks change the database, so I can run them as many times as I need for a clean screenshot.
- **Yellow lines in SQL Developer are not always errors.** If the block says "PL/SQL procedure successfully completed" and the output is right, they are only warnings or a highlight. Red ones are the ones to worry about.
- **Run Script (F5) and Run Statement (Ctrl+Enter) show results differently.** F5 shows plain text in Script Output, and Ctrl+Enter shows a grid.

## Challenges I faced

**1. Taking good screenshots.** This took me more time than I expected. Some outputs were too wide, so the last column was cut off or very far from the others (for example in G1, where the name column was very wide). Long code did not fit on one screen either. I had to make the editor bigger, change the font size, and sometimes use the grid output so everything could be seen. I also had to make my report page bigger, and crop the pictures so the text could be read.

**2. Losing some of my work.** This was my biggest mistake. While I was taking screenshots, I ran one code, then deleted it together with its output to write the next one. Later I remembered that I also had to submit the `.sql` file with every code in it, and that one was gone. I had been doing the screenshots the hard way, one block at a time, and it cost me a lot of time. To fix it, I got all the codes back and put them together in one `.sql` file in the right order. Now I know the better way: keep every code in one file from the start, and run each block from that file when I need a screenshot.


**3. Understanding SQL Developer.** At first I did not know the difference between Run Script and Run Statement, why `SET SERVEROUTPUT ON` only needs to be run once for a session, why the yellow lines appear, or how to bring the Connections panel back after maximizing the editor. I learned these step by step while doing the work.

**4. Keeping the format.** I wanted all blocks to look the same, with the header first, then simple comments, then the clean code. Keeping this format for every task needed some care, but it makes the file easy to read.

## How to run my code

1. Open `27345_Kirenga_Aime_Jules_Assignment2.sql` in Oracle SQL Developer.
2. Connect to the schema with the university tables.
3. Press **F5** (Run Script) to run everything, or select one block and press F5 to run only that task.
4. Look at the **Script Output** tab for the results.

`SET SERVEROUTPUT ON` is at the top of the file. It must be run once so that the DBMS_OUTPUT lines can be seen.