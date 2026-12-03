          Assignment 5: Registrar Module 2.0 - PL/SQL Packages

Name:Uwase Quesie
ID:29208
Git Branch: 29208_Uwase_Quesie_assignment5
Course:INSY 8311 Database Development with PL/SQL



 1. Package Dependencies
The four packages in this module are designed with a layered architecture to ensure code reusability and maintainability:
*reg_constants_pkg: This is the foundational package.
 It has no dependencies because it only holds constant values (tuition rates, grade boundaries, etc.).
*reg_util_pkg: This package depends on reg_constants_pkg.
 It provides shared helper functions (like rounding scores and calculating letter grades) and uses the constants to perform its logic.
*registrar_pkg: This package depends on both reg_constants_pkg and reg_util_pkg.
 It contains the core business logic for enrollments and scores.
*report_pkg: This package depends only on reg_constants_pkg (for the tuition rate) and reg_util_pkg (for formatting currency and calculating grades for the reports).

2. Public and Private Elements
*Public Elements: These are the routines listed in the package specifications.
They are the interface exposed to the application and users (e.g.enroll_student,record_score, print_session_summary).
*Private Elements: In registrar_pkg , I created the function can_enroll and the procedure log_action strictly in the body, making them private. 
the reason why This enforces encapsulation and security.
 can_enroll contains the actual eligibility rules (R1-R4).
 If it were public, a user could bypass the main enrollment procedure and call it directly. 
log_action is an internal helper; keeping it private prevents external programs from writing fake log entries to the `REGISTRAR_LOG` table.

3. Answers to README Questions

Question 1 (Phase 1):
 Why does reg_constants_pkg have no body, and what happens if the tuition rate changes?

_This package has no body because it contains only constant declarations
 there are no executable procedures or functions inside it. If the tuition rate changes next year, I would change the value in the specification. Because the specification changed, Oracle will mark any dependent objects (like reg_util_pkg, registrar_pkg, and report_pkg) as INVALID.
 Therefore, those three packages would need to be recompiled to recognize the new rate.

Question 2 (Phase 3):
When does the initialization section run, and what did you observe?
The initialization section at the end of the registrar_pkg body runs exactly once per session, the very first time any element of the package is called. 
Observation: When I called the package the first time, it printed registrar_pkg loaded for [semester].
When I called it a second time in the same SQL Developer worksheet, it did not print again. However, when I opened a new worksheet (a new session) and called the package, it printed the message again.

Question 3 (Phase 5): 
After the ROLLBACK, why did the session counters not reset?
When I ran ROLLBACK, the database changes (enrollments and logs) were undone, returning the table to its original state (75 rows).
However, the counters in print_session_summary did not reset.
This is because ROLLBACK only affects Data Manipulation Language (DML) changes to the database tables.
The package variables (counters) are stored in the session's memory (PGA), which is not affected by a database rollback.
To clear them, the reset_session procedure must be called explicitly.

Question 4 (Phase 5):
Why does a body change not force recompilation, but a spec change does?
Changing a package body only changes the implementation (how the code works).
The public interface (the specification) remains the same, so objects that call the package do not need to be recompiled. 
However, changing the specification changes the public interface (e.g., changing parameter names, data types, or adding new routines). 
Oracle forces dependent objects to be recompiled so they can match the new interface rules.

4. Lessons Learned and Challenges
*Challenges Faced:_ While building :report_pkg, I encountered an `ORA-00904: invalid identifier` error because the `courses` table was missing the `department_id` column required to join with the `departments` table. I resolved this by using `ALTER TABLE` to add the column and updating the records to link them to the Computer Science department.
*Overloading:_I learned how to use overloading in reg_util_pkg to create two versions of student_name and seats_left.
 Oracle determines which version to run based on the parameter types passed (e.g., passing a `NUMBER` for the ID vs. a `VARCHAR2` for the course code).
*Encapsulation:I learned the importance of hiding internal logic (like `can_enroll` and `log_action`) inside the package body so that the public API remains clean and secure.