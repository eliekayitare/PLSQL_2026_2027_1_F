Karinijabo Lynda 
20251IMA041

SECTION A
A1  was all about sql recap where it was all about joining table department and courses to get sho the department name, location, number of employees, total salary bill, average salary   and the number of courses the department offers. i used case to change the null. For the number of courses i used a subquery.

 A2.  As i waanted departments whose total salary bill is greater than their budget so i aproached the question by first suming salary as total salary and after i got the sum salary and substracted department budet as amount over subject. After i used  having to get for a department name that has the total salary billl greater than the department budget. and i used group by to collect rows of departnment name according to their budget 

 I did not join courses in the same query because, one department has many employees and also many courses. If I join both tables to departments in one query, every employee gets matched with every course of that department. For example, Computer Science has 16 employees and 10 courses, so the join would give 16 x 10 = 160 rows. Then COUNT(e.employee_id) would say 160 employees, and SUM(e.salary) would be 10 times too big, because each salary is added once for every course.

SECTION B 

b1. I made four variables: one for the course name, one for the credits, one for the semester start date, and a boolean that is true when the credits are 3 or more. DBMS_OUTPUT cannot print a boolean, so I used an IF statement to copy it into a text variable as 'TRUE' or 'FALSE' and printed that instead.

b2.I used SELECT INTO to fetch the course name, instructor, credits and max students for course 110 into variables declared with %TYPE, so each variable takes its data type from the column it comes from. The block prints the course details, and if max students is 25 or less it also prints 'Limited seats available

b3 I declared a variable with %ROWTYPE so it holds the whole row of employee 22 (Amy Professor) at once, and fetched the row with SELECT INTO. I worked out the years worked with TRUNC(MONTHS_BETWEEN(SYSDATE, hire_date) / 12), which gave 12 years

            SECTION C

     C1 For employee 1 (John Manager), I used an IF/ELSIF/ELSE chain to check the commission and salary and print one message. I used NVL to turn a NULL commission into 0 so the total potential earnings calculation still works. The output was "High-value manager with commission", with total potential earnings of 89250.

     C2  fetched the course info for course 103 (PL/SQL Programming) and counted its students in the ENROLLMENTS table. I compared that count to the maximum capacity (50%, 80% and full) with an IF/ELSIF chain to pick the availability message. Course 103 has 9 of 38 seats taken, which is under 50%, so it prints "Open, plenty of seats available

     C3 I fetched student 1020 and calculated the age in whole years with TRUNC(MONTHS_BETWEEN(SYSDATE, date_of_birth) / 12), which gave 23. One IF/ELSIF/ELSE chain picks the age group message, and a second, separate IF prints a note about the enrollment year.

          SECTION D 
    
  D1   I fetched the score and stored grade for enrollment 5 and used a searched CASE to convert the score to a letter grade. I check for NULL first, because a NULL score would otherwise fall through to the last branch and come out as F. Enrollment 5 has a score of 80, so the computed grade is B, and it matches the stored grade.

  D2   I fetched the Computer Science row from DEPARTMENTS and used a simple  CASE on department_name . I then used a second CASE expression inside an assignment to get the budget status from the budget amount, and printed the department, building and status

  D3     i fetched the employee id 14 using and used a a searched case on job title and assign rank number , job tittle to assign the a rank number and rank title. after i printed the name ,job tittle ,rank,rank tittle and salary . i used if to decide whether she is eligible for promotion 

      section E 

    E1  I used a basic LOOP to add courses one at a time
from course_id 101, keeping a running total of credits and tuition at
RWF 150,000 per credit. The loop exited once the total reached 15 credits or
more. Final total credits 17. final total tuition  2,550,000 average cost/credit:150,000

E2 I loaded all Computer Science employees into
a cursor and went through them with a WHILE loop. Result: 16 employees, a
total salary bill of RWF [X], 5 high earners, 4 low earners, and the highest
paid is Amy Professor - 102,000 RWF 

E3  I looped through student IDs 1001 to 1010 and printed
each student's name, GPA, performance label and course load. All 10 students
were printed: 1 Summa Cum Laude, 2 Magna Cum Laude, 2 Cum Laude,
3 Satisfactory and 2 Probation

           SECTION F 
  For employee 5 (Tom Engineer), I put four steps in
one block: years of service, pay grade and raise check, a FOR loop over his
department, and then the printed report. He is Senior Staff and pay grade 4.
A raise is recommended (proposed salary RWF 88,000), and 2 colleagues earn
more than him

 SECTION G 

 i  got the same figures as E2 with a single SQL query. One subquery gives
the totals using COUNT, SUM, AVG and COUNT(CASE ...). Another subquery finds
the top paid employee using ORDER BY salary DESC and FETCH FIRST 1 ROW ONLY.
I joined them with CROSS JOIN. The results matched E2 16 employees as total of 1,147,000 rwf, 5 high earners 4 low learners and  Amy Professor at 102,000 rwf