Assignment 1
Names:Musabwa Kagisha Jemuel
ID:20251SEN172
INSY 8311-Database Development with PL/SQL

#This folder contains 3 documents:
-.sql file:Which contains all queries.
-.pdf file:Which contains report of the work.
-README.md:Which provides clear guidance on how to use this.

#Requirements to run these Queries:
-Oracle database
-Oracle sql developer connected to your database

#How to run These queries:
In your sql developer:
-Select the querry you want to execute then
-ctrl + enter to run the querry
-Before running the next querry make sure that you delete the output of the previous querry to avoid confusion

#SECTION A:SQL RECAP
A1(a)- Department Salary
Approach:
-Used a left join to employees and correlated subquery for the course count,so departments with no employees or course still appear.

A1(b):
Used GROUP BY with HAVING SUM(salary)>budget to list only over-budget departments.

#SECTION B:VARIABLES
B1:Declared a varchar2(100),a number(1),a date and a boolean,then then converted the boolean to text before printing.

B2:Used select into with %TYPE variables and an if to print the limited-seats message.

B3:Used %ROWTYPE to fetch the whole employee row,then calculated years of service with TRUNC(MONTHS_BETWEEN(..)).

#SECTION C:IF/ELSEIF/ELSE
C1:Classified employee 1 with compound IF conditions on commission and salary,the computed total earnings with NVL.

C2:counted enrollments and used percentage thresholds in IF/ELSEIF to assign a course status.

C3:Calculate the student's age,classified it with IF/ELSEIF/ELSE, and added a second IF for the cohort note.

#SECTION D: CASE
D1:Used  a searched CASE to convert a score to a letter grade and compared it with a stored grade.

D2:Used a searched CASE for the building code and a searched CASE expression for the budget status.

D3:Used a searched CASE with LIKE patterns for rank assignment,then an IF for promotion eligibility.

#SECTION E:Loops
E1:Basic LOOP with EXIT WHEN to accumulate credits until 15,and printed the average cost per credit.

E2:WHILE LOOP with an explicit cursor to process Computer science employees,count high/low earners,and find the highest-paid.

E3:FOR LOOP over student IDs 1001-1010,with two CASE expressions for performance and course load labels,then printed summary counts.

#SECTION F:Combined challenge 
F1:Fetched employee 5 with %ROWTYPE,classified service with IF/ELSEIF/ELSE,assigned a pay grade with CASE,decided raise eligibility with IF,looped over department colleagues with a cursor FOR loop,and printed a formatted report.

SECTION G:SQL vs PL/SQL
G1:Wrote one plain SQL query using SUM(CASE...) and KEEP (DENSE _RANK FIRST ...) to return the same figures as E2, then compared both outputs.

if i could get enough time I can be able to practice more and i can improve my skills level through practice.

