SECTION A 
A1
 For this project. For every department i had to show the name,location,number of employees, total salary bill and average salary i used left join approach to join to employees so departments with no employees would still show up,I used case to change null to 0. Because I didn't want to employees row to keep repeating i used a subquery for number of courses 

 A1 (b) 
 on this project i used having sum(e.salary) > d.budget to find departments where the total employees salaries are higher than the department budget.I used having because the condition is based on result of sum()

 SECTION B
 B1
  i created variables to store the course name,number of credits,semester start date,and a boolean value. since dbms_output.put_line cannot directly display a boolean variable, I used an IF statement to convert the boolean result into text. It then prints either true or false

  B2
   for this part, I used select into to put the course information into variables, i used %type so that the variables use the same data tyoes as the corresponding table columns i also changed the id for my querys because the rearrangement of ids machine learning was on id=22 not 110. The program displays the course information and also checks the number of maximum students. If the maximum number is 25 or below, it displays "Limited seats available"

   B3

   I used %rowtype on this program to store all the informaton for employee 22 Amy Professor, in a single variable. This allowed me to access the different columns from that employee's record without creating a separate variable for every column.I calculated the number of years worked using MONTHS_BETWEEN and divided the result by 12. TRUNC was then used to get the completed number of years. The result was 12 years.

   SECTION C
   C1
   For employee 1, I checked both the commission and salary using an IF  ELSEIF, ELSE structure.I used NVL for the commission so that if the commission value was NULL, it would be treated as 0 when calculating the employee's total potential earnings.The result classified the employee as "High-value manager with commission", with total potential earnings of 89,250.

   C2
   In this project, I retrieved the course information and then counted the students currently enrolled in the course.I compared the number of enrolled students with the maximum number of students allowed. The comparison was based on three levels: 50% occupied, 80% occupied, and completely full.For course 122 ( i changed the id from 103 to 122 because thta is where pl/sql programming was), there are 9 students out of a possible 30. Because only a small part of the available seats is being used, the result is "Open, plenty of seats available."

   C3

   For student 1021( i changeed the id from 1020 to 1021 because that is where tom clark was), Mia Martin, I calculated her age in complete years. Her age was 23.I used one IF ELSIF structure to determine her age category. I then used another separate IF statement to display information about the year in which she enrolled.

   SECTION D
   D1

   For this project I used a searched CASE statement to convert the student's score into a letter grade.I checked for NULL first so that a missing score would not automatically be treated as an F. For enrollment 5, the score is 80, which gives a grade of B. This is the same as the grade already stored in the database.I also used a different id from 5 to 164 because the ids where reorganized

   D2
   For the building codes, I used a simple CASE statement based on the department name.I also used another CASE statement inside PUT_LINE to determine the budget status.For Computer Science, the result is BLD-CS | ICT Wing, and its budget status is "Well Funded."

   D3
   For this project I used a searched CASE statement to assign a rank based on the employee's job title.I placed the exact job titles first, followed by the conditions using LIKE, and then used a final option for the remaining job titles.Employee 14, Nina Professor, has the title Assistant Professor. Her assigned rank is 3, which means she does not currently meet the requirements for promotion.

   SECTION E
   E1
   I used a basic LOOP to go through the courses and calculate tuition at RWF 150,000 per credit. The loop stopped once the total credit hours reached at least 15. In the end, the total was 17 credits, which gave a tuition cost of RWF 2,550,000.

   E2
   For this project, I first collected the Computer Science employees using BULK COLLECT. I then used a WHILE loop to process the employees one by one. There were 16 employees, with a combined salary of RWF 1,147,000. Five employees were classified as high earners and four as low earners. Amy Professor had the highest salary at RWF 102,000.

   E3
   I used a FOR loop to check student IDs from 1002(instead of 1001 because that is where my ids start) through 1010. For each student found, I displayed their GPA category and course load. Only students 1008, 1009, and 1010 were available in the table, so the loop produced results for three students.

   SECTION F
   F1

   I created one PL/SQL block for employee 5, Tom Engineer. The block checks his years of service, determines his pay grade, checks whether he qualifies for a raise, and uses a FOR loop to compare his salary with employees in the same department. The results show that he is Senior Staff with pay grade 4. He was recommended for a raise to RWF 88,000, and two employees in his department earn more than him.

   SECTION G
   G1

   On this project I used one SQL statement to produce the same salary statistics from E2. The first subquery calculates the total number of employees, total salary, average salary, and the number of high and low earners. A second subquery finds the employee with the highest salary by sorting the salaries from highest to lowest and selecting the first record. I then combined the two results using CROSS JOIN. The results were the same as in E2: 16 employees, RWF 1,147,000 in total salaries, 5 high earners, 4 low earners, and Amy Professor as the highest-paid employee at RWF 102,000

   I faced a cahllenge of having misplaced  ids in my database which happened to be a challenge for me to fetch some data