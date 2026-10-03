## DATABASE DEVELOPMENT WITH PL/SQL ASSIGNMENT 2    
### Names: Iribagiza Benitha Laura     id:29594      
#### Purpose: This assignment is the first step into pl/sql: anonymous blocks, variables, TYPE AND ROWTYPE, select into, if/elsif/else, case and loops.    
It will use the schema in XEPDB1 database as the lecturer user.      
Tables: students, courses, enrollments, employees and departments




#### Section A: SQL Recap     
##### A1:a.      
I selected department details by grouping data and used left join on employees to include departments without staff. I also used count distinct to make sure the employees are counted accurately. I calculated salary with NVL to ensure values with 0 are included. I used a subquery on courses to retrive the course count independently for each department.     
##### A1:b.    
used Group by and Having to display only departments where the total employee salary exceeds the set department budget. (SUM(e.salary)>d.budget).     
##### Challenges and lessons learned    
I realized that joins across multible one to many relationships produce duplicates, hence a correlated subquery for course counts keeps the aggregation accurate.     
I made sure that NVL handles null salary sums so that departments with no employees display 0 instead of blank values.      

#### Section B: Variables, TYPE, ROWTYPE and DBMS_OUTPUT     
##### B1:       
I initialized variables using(varchar2,number,date and boolean). I converted the Boolean into a string using a conditional logic if becaus DBMS_OUTPUP.PUT_LINE can't directly pring Boolean values.    
###### B2:    
I used %TYPE to get PL/SQL variable types to columns in the courses table. I selected values using SELECT INTO as a way to assign the retrieved data from database in the created variables.I also applied condition to print low capacity seats.    
##### B3:
I used %ROWTYPE to get an entire row from employees into a single record structure. I used EXTRACT to extract the hire date and completed years of service using TRUNC.    
##### Challenges and lessons learned:     
I observed that booleans cannot be directly read by DBMS_OUTPUT.PUT_LINE, it requires to change it to string first.    
I avoided hardcoding data types by using table attributes anchoring, ensuring using %TYPE AND %ROWTYPE.     
#### Section C:  IF / ELSIF / ELSE Conditions    
##### C1:    
I retrieved compensation data from employee_id=1. I used NVL to handle null values when calculatin total earnings. I evaluated multiple condition branches using IF/ELSIF/ELSE based on salary and commission presence to output specific managements statuses.    
##### C2:
I retrieved capacity data from courses and executed COUNT * on enrollments for 103 id. I applied checks using IF/ELSIF blocks to display seat availability messages.    
##### C3:
I derived age in years for student with 1020 id and used TRUNC(MONTHS_BETWEEN(SYSDATE, date_of_birt)/12). I evaluated the maturity level using IF/ELSIF/ELSE and checked the enrollment year with EXTRACT(YEAR FROM enrollment_date) in anothe IF statement.    
##### Challenges and lessons learned   
I ensured the commission_pct checks account for NULL before performing operations    
I used separate IF blocks where logic checks are distinct for example student age and enrollment year to make sure the outputs are independent and relevant.    
#### Section D:CASE Statements and Expressions    
##### D1:     
I retrieved the numerical score and stored letter grade for the enrollment id =5. I used CASE statement to implement score ranges to letter grades and included "not yet graded in case the score is null". I also evaluated letter grade against the stored database value.    
##### D2:
I fetched the department details for Computer science. I applied Case on department_name to set building and wing to respective department, and another Case statement to put budget in categories.     
##### D3:
I fetched employee etails of employee with id=14. I used LIKE within CASE on job_title to give numerical ranks and titles. I verified promotion eligibility with IF condition.     
##### Challenges and lessons     
I understood the difference between a simple case structure and a searched case statement where simple performs direct comparisons against one expression where as searched case allow logical evaluation across multiple conditions.     
I realised that I had to handle null values or not recorded scores before the CASE to avoid errors.     
#### Section E: Loops 
##### E1:
I used a simple loop to fetch course details by their id starting from 101. I maintained a running total of credits and tuition fees (150000 per credit) and once the total credits reached 15 the loop ended.     
##### E2:
I used an explicit cursor together with a while loop to iterate through every employee in cmputer scirence department. I calculated the total salary bill, high earners and low earners and identified high paid employees. And I made sure what I got aligned with that of A2.    
##### E3:     
I used a for loop to iterate through sudent ids from 1001 to 1010. I calculated each of those student's GPA and enrollment count using case to determine their performance and course workload status.     
##### Challenges and lessons learned:
An explicit cursor requires OPEN and CLOSE and it also requires FETCH before entering while loop.     
FOR loops is the simplest iteration in case of fixed range where there is no need for counter or dynamic loop exit conditions checks.     
#### Section F: Combined challenge     
##### F1:    
I built an anonymous block combining variables, %ROWTYPE, IF/ELSIF/ELSE, CASE expressions and cursor driven loop to generate a profile report for employee Tom Engineer with an employee id of 5.     
I calculated total service time using MONTHS_BETWEEN(SYSDATE, hire_date)/12 and used the total service time to assign service statuses. I also applied CASE to assign pay grades.     
I used an explicit cursor together with a for loop to verify all members in Tom's department, removed Tom while counting his colleagues and the one with a higher salary.     
#### Section G:     
##### G1:
I used pure SQL query not PL/SQL, I combines functions like COUNT, SUM and AVG, condition like CASE and subquery FETCH FIRST 1 ROW ONLY to get total employees, total salary, average salary, high earners, low earners and highest paid employees(just like in E2 but without PL/SQL).     
  


