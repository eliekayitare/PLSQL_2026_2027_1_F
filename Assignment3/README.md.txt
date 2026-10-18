   PL/SQL Assignment 3: Cursors and Advanced Data Processing
   Course:INSY 8311 – Database Development with PL/SQL

## Group members
- Name: Icyiza Uwase Jessica— Student ID: 29759
- Name: NIYOYITA Larissa Daniella— Student ID:29556

## Requirements
- Oracle Database XE configured with the assignment schema
- SQL Developer or SQL*Plus
- Connection to XEPDB1 using the lecturer/lab user

## How to run
1. Open SQL Developer and connect to XEPDB1.
2. Open the submitted .sql file in a SQL Worksheet.
3. Run `SET SERVEROUTPUT ON` before PL/SQL blocks.
4. Use Run Script (F5) to execute blocks and display DBMS_OUTPUT.
5. Run A1 as a plain SQL query and record the row count below.
6. Run E1 four times, changing `v_report` to HONOURS, PROBATION,
NEW_INTAKE, and OTHER.
7. Check the output after each task and capture screenshots for the PDF report.
## Results recorded during my own testing
- A1  Basic SQL Query
Returned 2 Rows with full name, graded course,average courses

- A2:Loops and Conditional Statements
the output is the course_code,fill_rate,enrolled number and the label
CS101 | Credits: 3 | Enrolled: 8 | Fill rate: 22.9% | Moderate Demand
Course ID 102 not found - skipped
CS201 | Credits: 4 | Enrolled: 7 | Fill rate: 23.3% | Moderate Demand
CS202 | Credits: 3 | Enrolled: 7 | Fill rate: 28% | Moderate Demand
CS301 | Credits: 4 | Enrolled: 6 | Fill rate: 20% | Moderate Demand
CS302 | Credits: 3 | Enrolled: 6 | Fill rate: 17.1% | Low Demand
CS401 | Credits: 4 | Enrolled: 3 | Fill rate: 12% | Low Demand
CS402 | Credits: 3 | Enrolled: 3 | Fill rate: 10% | Low Demand
CS403 | Credits: 3 | Enrolled: 4 | Fill rate: 14.3% | Low Demand
CS404 | Credits: 4 | Enrolled: 3 | Fill rate: 10% | Low Demand
CS501 | Credits: 4 | Enrolled: 2 | Fill rate: 10% | Low Demand
MATH101 | Credits: 4 | Enrolled: 4 | Fill rate: 10% | Low Demand
MATH201 | Credits: 3 | Enrolled: 4 | Fill rate: 11.4% | Low Demand
BUS101 | Credits: 3 | Enrolled: 3 | Fill rate: 7.5% | Low Demand
PSY101 | Credits: 3 | Enrolled: 2 | Fill rate: 4.4% | Low Demand
Low Demand: 
Moderate Demand: 
High Demand: 
- B1:Implicit Cursor Attributes
8 enrollment(s) marked as Completed
Changes rolled back

- B2 course 999: Implicit Cursor Attributes
No enrollment found for student 1050 in course 999

- B2 course 105: Implicit Cursor Attributes
No enrollment found for student 1050 in course 105
- C1: Explicit Cursors
Emma Davis (1009) | emma.d@email.com | GPA 3.9
. Opal Turner (1082) | opal.t@email.com | GPA 3.9
. Chloe Lopez (1033) | chloe.l@email.com | GPA 3.9
. Mia Martin (1017) | mia.m@email.com | GPA 3.8
. Yara Allen (1029) | yara.a@email.com | GPA 3.7
. Kara Carter (1062) | kara.c@email.com | GPA 3.7
. Willow Sanchez (1092) | willow.s@email.com | GPA 3.7
. Gina Adams (1037) | gina.a@email.com | GPA 3.6
. Sophia Evans (1086) | sophia.e@email.com | GPA 3.6
. Ivy Taylor (1013) | ivy.t@email.com | GPA 3.6
. Uma Rodriguez (1025) | uma.r@email.com | GPA 3.6
. Quinn Garcia (1021) | quinn.g@email.com | GPA 3.5
Total students: 


PL/SQL procedure successfully completed.
- C2:  Explicit Cursors

State before OPEN: CLOSED
State after OPEN: OPEN
1. Amy Professor - 102000
2. Tina Professor - 98000
3. Tina Professor - 98000
4. David Professor - 95000
5. Kyle Researcher - 93712.5
ROWCOUNT after loop: 5
State after CLOSE: CLOSED


PL/SQL procedure successfully completed.

- D1/D2: Cursor FOR Loops and Parameterized Cursors
Course: Introduction to Programming (101)
Emma Davis | Score: 95 | Grade: A
Alice Johnson | Score: 92.5 | Grade: A
Leo Jackson | Score: 83.5 | Grade: B
Frank Miller | Score: 83 | Grade: B
Dan Hill | Score: 82 | Grade: B
Tom Clark | Score: 80.5 | Grade: B
Henry Moore | Score: 78.5 | Grade: B
Tyler Edwards | Score: 75 | Grade: C
Number of students: 8
Number graded: 8
Average graded score: 83.75
Course: Database Management Systems (103)
Emma Davis | Score: 93.5 | Grade: A
Mia Martin | Score: 92 | Grade: A
Ella Scott | Score: 90 | Grade: A
Uma Rodriguez | Score: 88.5 | Grade: A
Alice Johnson | Score: 88 | Grade: A
Leo Jackson | Score: 86.5 | Grade: B
Unity Collins | Score: 86 | Grade: B
Number of students: 7
Number graded: 7
Average graded score: 89.21
Course: Operating Systems (110)
Liam Mitchell | Score: 80 | Grade: B
Ryan Martinez | Score: 73.5 | Grade: C
Ivy Taylor | Score: Not graded | Grade: Not graded
Number of students: 3
Number graded: 2
Average graded score: 76.75


PL/SQL procedure successfully completed.


- E1: SYS_REFCURSOR

1082 | Opal Turner | GPA: 3.9 | Enrolled: 2024-09-01
1023 | Sara Robinson | GPA: 3.9 | Enrolled: 2023-09-01
1033 | Chloe Lopez | GPA: 3.9 | Enrolled: 2024-09-01
1015 | Kate Thomas | GPA: 3.9 | Enrolled: 2023-09-01
1009 | Emma Davis | GPA: 3.9 | Enrolled: 2024-09-01
1027 | Wendy Walker | GPA: 3.8 | Enrolled: 2023-09-01
1017 | Mia Martin | GPA: 3.8 | Enrolled: 2024-09-01
1005 | Alice Johnson | GPA: 3.8 | Enrolled: 2023-09-01
1088 | Unity Collins | GPA: 3.8 | Enrolled: 2023-09-01
1060 | Iris Gonzalez | GPA: 3.8 | Enrolled: 2023-09-01
1035 | Ella Scott | GPA: 3.7 | Enrolled: 2023-09-01
1092 | Willow Sanchez | GPA: 3.7 | Enrolled: 2024-09-01
1062 | Kara Carter | GPA: 3.7 | Enrolled: 2024-09-01
1011 | Grace Wilson | GPA: 3.7 | Enrolled: 2023-09-01
1084 | Queenie Campbell | GPA: 3.7 | Enrolled: 2023-09-01
1019 | Olivia Perez | GPA: 3.7 | Enrolled: 2023-09-01
1029 | Yara Allen | GPA: 3.7 | Enrolled: 2024-09-01
Rows returned: 17


PL/SQL procedure successfully completed.

- F1: FOR UPDATE and WHERE CURRENT OF
Student 1012: 78.5 (B) -> 81.5 (B)
Student 1087: 75 (C) -> 78 (C)
Enrollments curved: 2


PL/SQL procedure successfully completed.

- G1:Combining Cursor Techniques
CS101 - Introduction to Programming
Instructor: Dr. Johnson
Enrolled: 8 / 35
Graded: 8
Min: 75 | Max: 95 | Avg: 83.8
Label: Satisfactory
Below course average:
  Tom Clark (80.5)
  Tyler Edwards (75)
  Dan Hill (82)
  Leo Jackson (83.5)
  Frank Miller (83)
  Henry Moore (78.5)
--------------------------------------------
CS201 - Database Management Systems
Min: 86 | Max: 93.5 | Avg: 89.2
Label: Strong
Below course average:
  Unity Collins (86)
  Leo Jackson (86.5)
  Alice Johnson (88)
  Uma Rodriguez (88.5)
--------------------------------------------
CS202 - PL/SQL Programming
Instructor: Dr. Brown
Enrolled: 7 / 25
Graded: 6
Min: 81 | Max: 94 | Avg: 87.9
Label: Strong
Below course average:
  Quinn Garcia (86)
  Finn Green (84.5)
  Victor Lewis (81)
--------------------------------------------
CS301 - Data Structures
Instructor: Dr. Wilson
Enrolled: 6 / 30
Graded: 6
Min: 79.5 | Max: 91 | Avg: 84.3
Label: Satisfactory
Below course average:
  Alice Johnson (80)
  Noah Lee (79.5)
  Frank Miller (84)
  Xander Morris (84)
--------------------------------------------
CS302 - Web Development
Instructor: Dr. Davis
Enrolled: 6 / 35
Graded: 6
Min: 76 | Max: 91.5 | Avg: 86.1
Label: Strong
Below course average:
  Hugo Baker (76)
  David Green (85.5)
  Xavier Hall (83)
--------------------------------------------
CS401 - Algorithms
Instructor: Dr. Miller
Enrolled: 3 / 25
Graded: 3
Min: 81.5 | Max: 92 | Avg: 87.7
Label: Strong
Below course average:
  Frank Miller (81.5)
--------------------------------------------
CS402 - Software Engineering
Instructor: Dr. Garcia
Enrolled: 3 / 30
Graded: 3
Min: 74 | Max: 85.5 | Avg: 80.5
Label: Satisfactory
Below course average:
  Zack Young (74)
--------------------------------------------
CS403 - Computer Networks
Instructor: Dr. Martinez
Enrolled: 4 / 28
Graded: 4
Min: 75 | Max: 93 | Avg: 85.3
Label: Strong
Below course average:
  Amy King (85)
  Henry Moore (75)
--------------------------------------------
CS404 - Operating Systems
Instructor: Dr. Anderson
Enrolled: 3 / 30
Graded: 2
Min: 73.5 | Max: 80 | Avg: 76.8
Label: Satisfactory
Below course average:
  Ryan Martinez (73.5)
--------------------------------------------
CS501 - Machine Learning
Instructor: Dr. Thomas
Enrolled: 2 / 20
Graded: 2
Min: 93 | Max: 94.5 | Avg: 93.8
Label: Strong
Below course average:
  Maya Perez (93)
============================================
Courses processed: 10
Highest average: CS501 (93.8)
Total below-average students: 26


PL/SQL procedure successfully completed.

##How to Execute the Script

Save the completed SQL/PLSQL code in a .sql file.

Open SQL Developer or SQL*Plus and connect to the correct database.

Enable output when using DBMS_OUTPUT.PUT_LINE in SQL Developer.

Open the saved script.

Execute the script using the appropriate script execution command.

Review the output and check for errors.

Verify any database changes made by the script.
###Conclusion

This assignment provides practical experience in writing and executing SQL and PL/SQL statements. 
It demonstrates how different cursor techniques can be used to retrieve, process, and update database records.
### files involved
-29759_29556_assignment3.sql
-25759_29556_assignment3.pdf
-README.md
