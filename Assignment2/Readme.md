# PLSQL Assignment 2 Readme Report.
Sharangabo Marvin Joseph  
ID: 29729  
Branch: 29729_marvin_sharangabo_assignment2.
## Introduction.
This readme file is going to explain the process of how the assignment was done. The assignment was to create a clone of the class repository 'eliekayitare/PLSQL_2026_2027_1_F' to a local workspace.

From the default branch, I created a branch 29729_marvin_sharangabo_assignment2. Inside this branch, I created Assignment2 directory to store all required files: The main sql file 29729_marvin_sharangabo_assignment2.sql'. The PDF report (29729_marvin_sharangabo_assignment2.pdf). The documentation README.md.

### Section A.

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

