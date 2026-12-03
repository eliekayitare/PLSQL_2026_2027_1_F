Assignment 5: Registrar Module with PL/SQL Packages
Name: Ingabire Alicia
Student ID: 20251SEN126

What This Assignment Is About

In Assignment 4, I created several independent functions and procedures. For this assignment, I reorganized them into four PL/SQL packages, tested their functionality, and eventually removed the old standalone functions and procedures that were no longer needed.
Approaches I Used
Phase 0: Setup and Baseline
-	I began by checking the column names in the ENROLLMENTS table to ensure that my scripts would work correctly.
-	I created the log table and sequence only when they did not already exist. To avoid creating duplicates, I first checked USER_TABLES and USER_SEQUENCES, then used EXECUTE IMMEDIATE where necessary.
-	I configured the enrollment sequence to begin at MAX(enrollment_id) + 1.
-	To calculate the initial tuition amounts, I used a LEFT JOIN so that students without enrollments would also appear, with their tuition shown as 0. The tuition was calculated using total credits multiplied by 150,000.
-	I used COUNT(CASE WHEN ...) to count the number of students in each grade category.
-	Finally, I checked USER_OBJECTS to identify the existing standalone functions and procedures that would later be replaced by packages.
Phase 1: reg_constants_pkg
-	I created a package to store all the fixed values used throughout the application.
-	These included grade boundaries, the passing mark, score limits, rounding intervals, the GPA divisor, tuition per credit, student status values, and log action names.
-	This approach makes the code easier to maintain because when a constant needs to change, I only have to update it in one location.
Phase 2: reg_util_pkg
-	I implemented the letter_grade function using a CASE statement and the constants defined in reg_constants_pkg.
-	I created round_score to round scores to the nearest 0.5.
-	I implemented two versions of student_name: one that accepts a student ID and another that accepts a student's first and last names. This demonstrates function overloading.
-	I also created two versions of seats_left: one that accepts a course ID and another that accepts a course code. The course code version first retrieves the course ID and then calls the existing version to calculate the remaining seats, avoiding duplicated code.
-	I added format_rwf to display amounts in Rwandan francs, for example, RWF 1,500,000.
-	To verify the functions, I tested them together in a single SELECT statement using existing database records.
Phase 3: registrar_pkg
-	I designed the package specification to contain only the procedures that should be accessible to users.
-	Helper procedures, such as log_action and can_enroll, were kept private inside the package body.
-	The can_enroll procedure evaluates the enrollment requirements in a specific order and returns the first reason for rejection or 'OK' if all conditions are satisfied.
-	I implemented two versions of enroll_student: one that accepts a course ID and another that accepts a course code.
-	The record_score procedure validates the entered score, rounds it, saves the score and corresponding grade, and records the action in the log table.
-	The recalculate_gpa procedure calculates GPA by dividing the average of graded scores by 25 and rounding the result to two decimal places.
-	I used package-level variables to maintain session counters, including the number of successful enrollments and rejected requests.
-	I also included an initialization block at the end of the package body, which executes once when the package is first loaded into a session.
Phase 4: report_pkg
-	I created tuition_for_student to calculate an individual student's tuition by calling tuition_for_credits.
-	I implemented student_transcript using a cursor FOR loop to retrieve and display a student's academic records.
-	For course_report, I used an outer cursor and an inner parameterized cursor to generate the report.
-	When the department parameter is NULL, the report displays information for all departments instead of filtering by a specific one.
-	I compared the results from course_report with the grade counts generated during Phase 0 to confirm that the figures were consistent.
Phase 5: Integration Test
-	I created a single testing script containing numbered tests from P1 to P15 to check the functionality of the packages.
-	Before running the tests, I modified some test records by suspending one student and reducing the maximum number of students allowed in a course. This allowed me to test whether the system correctly rejected invalid enrollment requests.
-	After completing the tests, I executed ROLLBACK to undo the database changes.
-	I then used normal SQL queries to confirm that the enrollment count and log count had returned to their original values.
-	I also attempted to call the private can_enroll procedure from outside the package to confirm that private procedures cannot be accessed externally.
Phase 6: Package Management
-	I checked the compilation status of all four packages and reviewed their source code line counts.
-	I used USER_DEPENDENCIES to identify relationships between the packages and determine which packages depended on others.
-	I recompiled registrar_pkg and confirmed that its status remained VALID.
-	After verifying that the packages were working correctly and checking the dependencies, I dropped the old standalone functions and procedures that had been replaced by the packages.
Challenges I Faced
1.	PLS-00323 Error: My reg_util_pkg body initially failed to compile because I had declared seats_left and format_rwf in the package specification but had not implemented them in the package body. I learned that every function or procedure declared in the specification must have a corresponding implementation in the body.
2.	PLS-00302 Error: When I tried to call the private can_enroll procedure from outside the package, Oracle returned an error. At first, I thought something was wrong, but I later understood that this was the expected behavior because private procedures are only accessible within their package.
3.	ROLLBACK and Package Counters: I noticed that after executing ROLLBACK, the database records returned to their previous state, but the package counters remained unchanged. This helped me understand that transaction rollback does not reverse changes to package variables.
4.	Matching Report Results: I had to ensure that the results generated by course_report matched the grade counts from Phase 0. This required paying close attention to the department names and filtering conditions to avoid inconsistencies.
5.	Compilation Order: Since the packages depended on one another, I had to compile them in the correct sequence to prevent compilation errors caused by missing dependencies.
Lessons I Learned
-	I learned that a PL/SQL package consists of two main parts: the specification, which defines the publicly accessible procedures and functions, and the body, which contains their actual implementations. Anything not declared in the specification remains private.
-	I understood that storing constants in a separate package makes a program easier to maintain because changes can be made in one place without modifying multiple sections of code.
-	I learned that overloading allows multiple procedures or functions to share the same name while accepting different parameter signatures. Oracle uses the parameter number, types, and order to determine which version to execute.
-	I discovered that package variables remain available throughout a database session and are not automatically reset by ROLLBACK.
-	I understood that a package initialization block executes once when the package is first referenced in a session.

