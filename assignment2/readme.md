## challange faced
The challange i faced is getting errors of the sql query written and the pl sql.

## How i overcome this challange
reading the error displayed in terminal after running is good it help you to track and kow the problem in the codes instead of giving it to AI to solve it for me i read and check my codes one by one to see what is causing error and correct it. this help me to be fammiliar and get to be good at handling and solving the errors.

## approach i used in the assignment tasks
A1: (a) used the left join so that departments and employees be joined and NVL help to turn null values into 0 instead of being null their willbe 0.
(b)use GROUP BY and HAVING so that dapartment name and budget, total salary and the amount over budget will be displayed according to the condition of where total salary > budget

B1: variables are declared and some are initialized, to get boolean i used v_heavy:=v_credits>=3; and beacuse  the boolean cannot be concantenated we use CASE to make it possible.
B2:declare variable with %type this is for the declared variable to take the datatype that the certain column name have, in simple words we gonna use implicit cursor

B3: EXTRACT(YEAR FROM v_emp.hire_date) used to get hire year TRUNC(MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12) to get complete years,%ROWTYPE used this help to get the datatype of a column without i describing or identifying it.
C1:to be able to print one message, i declared variables including v_commission_category that will be equal to the message that will be printed according to the condition met and the calculation of employee's total potential earnings is inside the brackets of dbms_output.put_line that's where the formula is written
C2:to be able to knoe the enrolled number of students  include the fetch from enrollments where both course_id is the same(=103),it will be put or recorded into v_enrolled that will be displaying the number of students enrolled.v_status  for displaying the message if it meets a condition listed or the ones we have
C3:trunc help us to remove decimals if not needed or include the number of decimal points you want in this question we need his age in whole year no months involved, without decimal points also check his enrollment to see the year he enrolled
D1:fetched data and then made comparison so that to see what we computed and the one stored are the same or not how do we compare them NVL(v_enr.grade, 'Not yet graded') = v_computed
D2:simple case compares one expression to exact values while case expression returns a value used(for casee expression the case keyword comes after := )
D3:use search case to assign rank number and the title as seen below, also print if eligible for promotion or not.forexample :
## CASE
## WHEN v_emp.job_title LIKE '%Developer%' OR v_emp.job_title LIKE '%Engineer%' THEN v_rank := 4; v_rank_title := 'Technical Staff';
## WHEN v_emp.job_title LIKE '%Admin%' OR v_emp.job_title LIKE '%Coordinator%' THEN
## v_rank := 5; v_rank_title := 'Administrative Staff';
E1:the course id is equal to 101 each pass fetches ones course,adds its credits and prints a line.the loop ends or  stop when the total reaches 15 credits
E2:the type of cursor used is explicit cursor called cs_cur, we fetch twice once before loop, while cur%found and fetch again at the end of the body
E3:display the sudents name their gpa and other by where the id must be between 101 AND 1010 and also included fetches the students,counts,enrollments and applies two CASE expression(label and load)and then prints
F:for step 1 used if condition to classify services, calculated years of services v_years := MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12; v_emp employees%ROWTYPE; to fetch row, step 2: a case asignsa pay grade from 1 to 5, nd after case we i also used if, step3:for loop is used IF r.employee_id <> v_emp.employee_id THEN v_colleagues := v_colleagues + 1; to exclude tom and for step 4 is printing the output
G:SELECT with aggregates over Computer Science employees like MAX, AVG, SUM but there is also the keyword KEEP followed (DENSE_RANK LAST ORDER BY salary)which is used to limit an aggregate to only the rows ranked last by salary.

################# THANK YOU #################