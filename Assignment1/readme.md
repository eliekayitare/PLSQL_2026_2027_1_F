# Assignment1 review
Names: Uwase Cynthia

ID: 29582

Branch name: 29582_Cynthia_Uwase_Assignment1

# INTRODUCTION


This file  documents the implementation of Assignment 1, which involved cloning the repository eliekayitare/PLSQL_2026_2027_1_F and developing  a dedicated local branch named 29582_Cynthia_Uwase_Assignment1.  

# SECTION A

In Section A, A1 focused on sorting high-GPA students in descending order, A2 on filtering Computer Science courses by exact credit count, A3 on categorizing student academic standing into honors, good, or probation using a CASE expression and on A4 i isolated students based on email domains and enrollment dates.

# SECTION B

In Section B, i used  aggregation and grouping by calculating rounded department average salaries in B1, tracking course enrollment counts including zero enrollment courses in B2, filtering high-enrollment groups using the HAVING clause in B3 and I used AVG to get average and rounding to one decimal place before average in B4 and I used MAX to get the highest GPA, MIN to get the lowest GPA in B5

# SECTION C

In this section , i used an INNER JOIN in C1 for enrollment details, a LEFT JOIN in C2 to keep unassigned courses and C4 to set apart unenrolled students, i applied  self-join with NVL  in C3 for manager and left join was used in C5 for department leadership .

# SECTION D

In Section D,First, I used nested subqueries to find the names of students enrolled in the PL/SQL course by filtering through course and enrollment IDs. Second, I used a correlated subquery to calculate the average score of every course then compare it with the average score of all enrollments in general and if it's greater then it is. Third, I applied another correlated subquery to show the highest-paid employees in each specific department.I used NOT IN operator to list all the courses that have never had any student enrollments.


# SECTION E

For E1, I used ALTER and ADD with REFERENCES to add an advisor_id foreign key to the students table. For E2, I used UPDATE with SET and a WHERE clause to raise the salary of the engineering department by 5%. For E3, I first verified 5 rows using SELECT, then used DELETE with a WHERE clause to remove active enrollments with a C grade and a score below 73. For E4, I used CREATE VIEW with WHERE and ORDER BY to b sort an honor roll , then used SELECT to verify the final result.

# SECTION F

For the bonus section, we window functions like DENSE_RANK(), RANK() to evaluate and rank students by GPA within their respective enrollment cohorts. By grouping using enrollment dates to define each cohort, i used  RANK() which  evaluated an ordered set of rows and gives them a rank based on the sorting criteria.

# All SQL developer queries ran smoothly with zero errors. Following the instructions, I committed the work section by section and pushed the final updates to my Git branch. 
