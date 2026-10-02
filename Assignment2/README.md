## DATABASE DEVELOPMENT WITH PL/SQL ASSIGNMENT 2    
### Names: Iribagiza Benitha Laura     id:29594      
#### Purpose: This assignment is the first step into pl/sql: anonymous blocks, variables, TYPE AND ROWTYPE, select into, if/elsif/else, case and loops.    
It will use the schema in XEPDB1 database as the lecturer user.      
Tables: students, courses, enrollments, employees and departments




#### Section A: SQL Recap     
##### A1:a.      
I selected department details by grouping data and used left join on employees to include departments without staff. I also used count distinct to make sure the employees are counted accurately. I calculated salary with NVL to ensure values with 0 are included. I used a subquery on courses to retrive the course count independently for each department.     
#### A1:b.    
used Group by and Having to display only departments where the total employee salary exceeds the set department budget. (SUM(e.salary)>d.budget).     
#### Challenges and lessons learned    
I realized that joins across multible one to many relationships produce duplicates, hence a correlated subquery for course counts keeps the aggregation accurate.     
I made sure that NVL handles null salary sums so that departments with no employees display 0 instead of blank values.     
