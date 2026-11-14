AUCA Registar Module
Course: INSY 8311 – Database Development with PL/SQL
Assignment: Assignment 4 – Project
Student Name: Nurssah Ufitinema
Student ID: 29584
Academic Year: 2026–2027

1.project Description 
This project is about making the AUCA Module using PL/SQL. It's the university keep record student records, manage course registartion ,record marks, and calculate GPAs.

2.Project Files
The project has five SQL FILES

1. 01_setup_and_baseline.sql – Creates the tables and adds test data.
2. 02_functions.sql – Contains the helper functions.
3. 03_procedures.sql – Contains procedures for registration, marks, and GPA updates.
4. 04_batch_and_reports.sql – Contains cursors and course reports.
5. 05_registration_day_test.sql – Tests the project.

The project also has the report  and this README.md
3. How to Run the Project
1.Open Oracle SQL Developer.
2.Connect to the database.
3.Open the SQL files.
4.Run the files in order, starting with 01 and ending with 05.
5.Check the results after running each file.

Note:Run the setup file only when using a new test database.


5. Design decisions
During this project, I made some desgn choices to make the registrar module easier to understand, maintain and use.
5.1 USING FUNCTIONS FOR CALCULATIONS AND CHECKS 
I used functions when I needed to calculate a value or check something without changing data in the database. For example:
. fn_letter _grade returns the letter grade based on a student's score.
. fn_seats_left calculates the number of seats remaining in a course.
. fn_student_average calculates the average score of a student.
. fn_student_name returns the student's full name.
. fn_can_enroll checks whether a student is allowed to register for a course.
 I chose functions for these tasks because they return results that other parts of the system can use.
 5.2 WHY FN_CAN_ENROLL RETURNS VARCHAR2 INSTEAD OF BOOLEAN
 I made fn_can_enroll return VARCHAR2 instead of BOOLEAN because the function needs to return clear messages about the enrollment decision.

 For example, it return OK, STUDENT NOT ACTIVE , ALREADY ENROLLED,COURSE FULL,or GPA TOO LOW.

 Another reason is that a PL/SQL BOOLEAN function cannot be called directly in a normal SQL SELECT statement in the Oracle environment used for this assignment. SQL does not support the PL/SQL BOOLEAN return type in that context.Returning VARCHAR2 makes the result easier to use in SQL
 statements and other parts of the module.

 5.3 USING PROCEDURES FOR DATABASE CHANGES 
 I used procedures when an operation needed to change information in the database. For example: 
 . pr_enroll_student adds a student to a course.
 . pr_record_score saves a student's score and updates the letter grade.
 . pr_rcalculate_gpa updates a student's GPA when necessary.
 . pr_log_action records activities in the registrar log.
 .pr_ recalculate_all_gpas recalculates GPAs for several students.
 I chose procedures for these tasks because they perform actions such as INSERT,UPDATE and logging, instead of only returning calculated values.

 5.4 HOW THE FUNCTIONS AND PROCEDURES WORK TOGETHER

The functions and procedures are connected so that they can work together istead of repeating the same work.
 For example, when pr_enroll_student receives an enrollment request,it first calls fn_can_enroll to check whether the student meets the enrollment rules.If the student is allowed to enroll,it uses fn_student_name to get the student's name,inserts the enrollment and calls pr_log_acton to record  the activity. If the request is rejected, it also records the rejection reason using pr_log_action.

 similarly,pr_record_score uses pr_round_score to round the score and fn_letter_grade to determine the correct letter grade.The GPA procedures use fn_student_average to calculate the student's average.

 This design makes the code easier to reuse and avoids writing the same logic in different places.

 5.5 TRANSACTION MANAGEMENT
 I followed rule R9 by leaving transaction control to the calling program instead of placing COMMIT or ROLLBACK inside the main procedures.

 This means the calling program decides whether to save or cancel the changes. For example, in phase 4,I used ROLLBACK at the end of the registration day test. This returned the database to its original state,allowing me to run the test again without keeping the test changes. 

6. Testing
I tested the project using different student IDs, course IDs, and marks.
I checked if  students could register for courses and why some request were rejected. Ialso tested marks, GPA updatescourse reports, and registar logs.
I used ROLLBACK to cancel the test changes and check if the original data was still there.
7. Challenges
l faced some challenges when checking registration rules , testing marks, and calculating GPAs.
I solved them by testing my code and checking thr results.
8. What I Learned
I learned how to use PL/SQL FUNCTIONS PROCEDURE,AND CURSORS.I also learned how to test my code, find errors, and use rollback.

