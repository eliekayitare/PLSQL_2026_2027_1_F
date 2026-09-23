# Assignment 1 Review

Names: Sharangabo Marvin Joseph  
ID : 29729  
Branch name: '29729_marvin_sharangabo_assignment1'

## Introduction
This readme file is going to explain the process of how the assignment was done. The assignment was to create a clone of the class repository `eliekayitare/PLSQL_2026_2027_1_F` to a local workspace.

From the default branch, I created a branch `29729_marvin_sharangabo_assignment1`. Inside this branch, I created `Assignment1` directory to store all required files:
 The main sql file 29729_marvin_sharangabo_assignment1.sql'.
 The PDF report (`29729_marvin_sharangabo_assignment1.pdf`).
 The documentation `README.md`.

 For development and database interaction, I installed the Oracle SQL Developer extension inside Visual Studio Code while also using the Oracle SQL Developer to first run the queries. The queries were executed directly against the local `XEPDB1` Oracle database instance to verify data accuracy against the `STUDENTS`, `COURSES`, `ENROLLMENTS`, `EMPLOYEES`, and `DEPARTMENTS` tables.

 Below we'll go through the sections briefly.
 ## Section A
 This section was about filtering, sorting and expressions. Here we mostly used SELECT to choose specific columns, we used WHERE to filter the rows using conditions eg GPA > 3. We also used a CASE statement to create conditional statements that categorized GPA into specific groups. We also used ORDER BY to display thr results from higest to lowest.


 ## Section B
 This section we used aggregate functions, AVG, COUNT, MAX and MIN that to calculate the avergae, count rows and find largest and smallest number in particluar columns. We used GROUP BY to organize the output like departments.We then used ROUND to format values and HAVING to filter results to display only courses with more than 5 enrollments.


 ## Section C
 This section was about using JOINS.We used INNER JOIN to match records that were on sides(meaning both tables) then we used LEFT JOIN to keep records from the main table even if they had no match in the other basically NULL values. We used NVL to modifiy the output which had null values.


 ## Section D.
 This section was maily about subqueries. These are queries within other queries to filter very complicated criteria or condition needed. We used operators like IN to check for matches.


 ## Section E.
 This section was about data definition and manipulation. Here, we used commands like ALTER TABLE to modify the structure of our table and add foreign key. We used UPDATE statement to modify salaries. We used DELETE toremoce some specific records then we used CREATE VIEW to make a small virtual table.


 ## Section F.
 Here it was a bonus section, with the help of some sources, I was able to figure out how we use RANK() which is a windows function that evaluates an ordered set of rows then gives them a rank based on the sorting criteria.

### After running the queries succesfully in SQL developer, I would commit each section then push it to my git branch as instructed. ALL the queries were executed without any errors and strictly following all intructions.

---
 


