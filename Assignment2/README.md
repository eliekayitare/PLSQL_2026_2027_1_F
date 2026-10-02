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
  
