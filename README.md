                           Assignment5

Course: INSY 8311 – Database Development with PL/SQL

Names: Uwizeye Olga   | ID: 29586

Project Overview:

This project refactors the standalone functions and procedures from Assignment 4 into a structured, secure, and maintainable set of PL/SQL packages. It centralizes business rules, hides internal logic, and introduces session state to track registrar activities.

Package Dependencies

The four packages in this module are highly cohesive and depend on each other in a specific hierarchy:

reg\_constants\_pkg: The foundation. It has no dependencies because it only holds fixed values.

reg\_util\_pkg: Depends on reg\_constants\_pkg to use the grade boundaries and rounding steps.

registrar\_pkg: Depends on both reg\_constants\_pkg and reg\_util\_pkg to validate enrollments, format names, and calculate seats.

report\_pkg: Depends on reg\_constants\_pkg and reg\_util\_pkg to calculate tuition, format currency, and print grade distributions.

Public vs. Private Elements

In registrar\_pkg, the public interface contains exactly the routines required by the assignment (enroll\_student, record\_score, recalculate\_gpa, print\_session\_summary, reset\_session). 



Private Elements :

can\_enroll: This function is private because it is an internal helper. External programs should only call enroll\_student, which automatically triggers can\_enroll. Exposing it would allow users to check rules without actually attempting an enrollment.

log\_action: This procedure is private because logging is an internal housekeeping task. Users should not be able to write arbitrary messages directly to the `REGISTRAR\_LOG` table through the package; the log must only be written when a real action (like an enrollment or score update) occurs.\*\*Session variables (g\_enrolled, etc.): These are private because they represent the internal state of the package. If they were public, external users could change the counters without actually performing any database actions.



Answers to README Questions



Phase 1 – Question 1



Why does reg\_constants\_pkg have no package body?



The reg\_constants\_pkg package does not need a package body because it only contains constant declarations. All its constants are declared in the package specification, which makes them accessible to other packages. There are no procedures or functions that require implementation. Therefore, a package specification is sufficient.



What would have to be recompiled if the tuition rate changed next year?



If the tuition rate changed next year, I would update the `c\_tuition\_per\_credit` constant in the `reg\_constants\_pkg` specification. Since the package specification has changed, dependent packages such as `report\_pkg` would need to be recompiled to ensure they use the updated tuition rate. I would also verify that all dependent packages are VALID after recompilation.

Question 2 (Phase 2)

How does Oracle know which version of an overloaded function to run, and why would two single-NUMBER versions fail?

Oracle resolves overloaded functions at compile time by looking at the number of parameters and their datatypes. For example, passing a single `NUMBER` to `student\_name` runs Version 1, while passing two `VARCHAR2`s runs Version 2. If I created two versions that both took a single `NUMBER`, Oracle would throw a compilation error (`PLS-00307`) because their signatures would be identical, and it would not know which one to execute.

Phase (3\&5) -Question 3



explain when the initialization section runs, and what you observed when you called the package a second time in the same session and then again in a new session.



The initialization section runs exactly once per session, the very first time any element of the package is called. When I called it a second time in the same session, the "loaded" message did not print again, and the session start time remained the same, but any counters I had changed stayed at their current values. When I opened a completely new SQL Worksheet (a new session) and called it, the initialization section ran again and reset the counters to zero.





After the ROLLBACK, run print\_session\_summary again (before reset\_session). Explain why the counters did or did not go back to their earlier values.



The counters do NOT go back to their earlier values after a ROLLBACK. This is because package variables reside in the session's PGA memory, not in the database. A ROLLBACK only undoes changes to the database tables (like the INSERTs into ENROLLMENTS and REGISTRAR\_LOG), but it does not reset the PL/SQL variables (like g\_enrolled or g\_scores\_saved) that we modified during the session. To reset them, we must explicitly call reset\_session.

Question 4 (Phase 5)

Why does changing a package body not force a recompile of dependent objects, while changing the specification does?

Changing the package body does not affect the public interface. Because the signatures of the procedures and functions remain unchanged, external objects calling them do not need to be recompiled. However, changing the specification alters the public interface (e.g., changing a parameter type or adding a new function). When this happens, Oracle marks any dependent objects as `INVALID`, forcing them to be recompiled so they can adapt to the new interface.



Challenges  I Faced

Schema Differences: I encountered an ORA-00904 error during Phase 0 because my COURSES table used a department column (VARCHAR2) instead of a department\_id. I had to adapt my baseline queries and the course\_report procedure to match my specific database schema.



PL/SQL Syntax: I initially received a PLS-00103 error in Phase 1 because I placed the NUMBER datatype before the CONSTANT keyword. I learned that the correct syntax in Oracle is CONSTANT NUMBER or CONSTANT VARCHAR2.

Transaction Control: I had to ensure that the log\_action procedure did not use PRAGMA AUTONOMOUS\_TRANSACTION. If it had, the log entries would have survived the ROLLBACK in Phase 5, causing Test P15 to fail.



Lessons Learned

Through this project, I learned the immense value of package encapsulation. By hiding can\_enroll and log\_action in the package body, I ensured that the enrollment rules can only be applied in one specific way, preventing future developers or users from bypassing the business logic. I also gained a deep understanding of how session state works in Oracle; understanding that package variables persist across multiple procedure calls in a session but are wiped when the session ends or when explicitly reset was a key takeaway. Finally, I learned how to use USER\_DEPENDENCIES and USER\_SOURCE to manage and audit database objects.





