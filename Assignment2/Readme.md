# PLSQL Assignment 2 Readme Report.
Sharangabo Marvin Joseph  
ID: 29729  
Branch: 29729_marvin_sharangabo_assignment2.

## Introduction.
This readme file is going to explain the process of how the assignment was done. The assignment was to create a clone of the class repository 'eliekayitare/PLSQL_2026_2027_1_F' to a local workspace.

From the default branch, I created a branch 29729_marvin_sharangabo_assignment2. Inside this branch, I created Assignment2 directory to store all required files: The main sql file 29729_marvin_sharangabo_assignment2.sql'. The PDF report (29729_marvin_sharangabo_assignment2.pdf). The documentation README.md.

### Section A.
For this task we had two parts, Part A we summarised every department, counted the number of employees, find total salaries and average salary then courses per department using simple SQL.
For Part B, we check to see whihc departments has bigger total salary than budget.
what we observed is that, Joining the Employee and Courses tables diresctly to Departments table in just one query creates cartesian product betweeen the Employees and Courses for each department.This means every Employee row would duplicate on every Course row, making COUNT() and SUM() to be multiplied. Instead now we used subquery for Course count to isolate the dataset.

### Section B.
For task B1, we declared and initialized some variables which included a boolean variable that we converted to a text using IF/ELSE in order to give it as an output. Discovered that Boolean variables need to be converted into text before giving them as output.

For task B2, we declared variable using %TYPE to make sure that they can hold the variable that will be selected into them. Uisng %TYPE ensures that your variable meets all requirement to hold the data from that particular column.

For task B3, we declared a variable v_emp using %ROWTYPE in order for it to hold all the columns  data types for a single row. We then using EXTRACT() to get the year out of the whole date then we using TRUNC to know exactly hoe many full years she had worked (this removed the decimals or remaining months). we also used TO_CHAR to make the output for salary look nice with comma. 


### Section C.
For task C1, we used ELSIF to check the commission percentage for the employee with ID:1. The ELSIF would put the employee into different categories depending on the salary and if they have commission percentage. We also calcuate the potential earning by adding the commission percentage to the salary and for those who have NULL, we used NVL to set it to 0. We again used TO_CHAR to well design the salary outputs.

For task C2, we did a course availability check to see how many people have enrolled so far, then using ELSIF print a message that tell people if there is still space or not. We also used left join to find enrollment in different particular courses with course ID 103.

For task C3, we declared 4 variables suing #TYPE to make sure they fit the right data type, then we used ELSIF to check the age of the student and release a particualr message. We also check the enrollment date to see whether they enrolled in 2023 or not. To calculate the age, we used the TRUNC after getting the months between current date and their date of birth then divided by 12 to get years. This TRUNC helps us to know the exact years and remove the decimal parts since another year isn't complete.

### Section D.
For task D1, we fetched the score for enrollment_id=5. Then we used CASE statement to convert the grade to a letter. After this, we would compare the computed grade, with the scored grade to see if it matched and we would display YES if matched and NO id not matched. if not matched, we output the computed grade and the stored one together.

For this task D2, we declared a variable v_dept using %ROWTYPE, this allows it to stored a whole row with whatever data type in each column. We stored the row for 'Computer Science' then we used simple case to give each department a building code. After we used another case statement to determine the budget status then we gave a summarised output for the information.

For task D3, we used searched CASE to assign job title and rank number. In that case we used LIKE to look for particular characters like 'Developer' within the title. Then we used an IF statement to cehck whether they are eligible for a promotion.


### Section E.
For task E1, we used a basic loop, where after creating variables, we fetched them row by row beginning from course_id 101. After fetching them, we were adding the cummulative total credits and cheching whether they don't exceed 15. At first we had put the condiition for checking near the end of the loop. If total credits could be 14, the code would go back and add 3 or more credits which would exceed the limit, instead we added the condition at the begining of the loop si that no more credits are added if the total would exceed 15.

For task E2, we used explicit cursor, first we declare it as cs_emps, then we declared variables. In the varibales, there is v_emp-rec which is a variable that holds a complete row from the cursor. Then we Opened the cursor then we fetched. After that we did Loop with a condition 'cs_emps%FOUND' which means continue as long as there are more rows found in that cursor. We did a few calculation then ended the loop and Closed the cursor. We then produced our output together confirming the number with the output from task A1.

For task E3, we used For Loop, we initiated variables then we initialized i to start from 1001 to 1010 as the student Ids, we counted number of enrollments per student. We had 2 different Case statement to classify into perfomace label and the load label. We used variables to help count and finally printed the output.

### Section F.

For part 1, I initialized just 3 variables, one of them using %rowtype so i get the whole row. i calculate the number of years in service using round (1) so that i see how many extra months he has worked. Then classified his service status depending on the years served.
For part 2, we initialized some variables to use as we classified the salary into grade of our own choice. We then checked a condition to see the years served and the salary in which we then had to recommend a salary increase of 10%.
For part 3, we created a loop that cehcked through the same department Tom works and go through to see how many colleague he has, how many are paid more than him and who is paid the most.
For part 4, we realized all our calculation in a nice format using the technique TO_Char I hvae been using to get commas.

### Section G.
For the task in this Section, we used simple SQL commands to try and give the output for task E2. We used Select inorder to display. we created subqueries to select the particular data we want and used aggregates to Count and to Sum. we also used Case statement to help count number of high earners and low earners.

I personally prefer using simple SQL to do the task because it is faster, cleaner, and requires less code.

