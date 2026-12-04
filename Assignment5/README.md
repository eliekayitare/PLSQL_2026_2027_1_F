 Name: Melissa Fred
Student ID: 20251SEN184

1. Project Overview

The Registrar Module 2.0 project focuses on improving the previous Registrar Module by organizing its functions and procedures into PL/SQL packages.

In the previous assignment, the module was developed using separate functions and procedures. In this assignment, these separate program units were reorganized into four packages to make the system easier to maintain, understand and manage.

The project uses Oracle PL/SQL to manage student enrollment, record scores, calculate GPA, generate reports and calculate tuition fees.

The main objective was to apply package specifications, package bodies, public and private elements, constants, function overloading, cursors, package variables and package initialization.

2. Description of the Four Packages

The Registrar Module 2.0 consists of four packages:

2.1 reg_constants_pkg

This package stores the fixed values used throughout the Registrar Module.

Examples include:

Letter grade boundaries.

Minimum and maximum score values.

Score rounding step.

GPA divisor and maximum GPA.

Minimum GPA required for 500-level courses.

Tuition rate per credit.

Student and enrollment status values.

Log action names.

The package contains a specification only because its purpose is to declare and provide access to constant values. It does not require a package body because it does not contain procedures or functions that need implementation.

2.2 reg_util_pkg

This package contains shared utility functions used by other packages.

Its functions include:

letter_grade: Determines a student's letter grade based on the score.

round_score: Rounds a score to the nearest 0.5.

student_name: Returns a student's full name, with two overloaded versions.

seats_left: Calculates the number of available seats in a course, with two overloaded versions.

format_rwf: Formats an amount in Rwandan francs.

These functions help avoid repeating the same calculations and operations in different parts of the system.

The functions are public because other packages and SQL statements need to use them.

2.3 registrar_pkg

This is the main package responsible for student registration and academic records.

Its public procedures include:

enroll_student: Registers students using either a course ID or a course code.

record_score: Records students' scores.

recalculate_gpa: Recalculates a student's GPA.

print_session_summary: Displays a summary of activities performed during the current session.

reset_session: Resets the session counters.

The package also contains private elements, including can_enroll and log_action. These are kept private because they are internal operations that should only be accessed by the package itself.

Private package variables are also used to keep track of enrollment requests, rejected enrollments, saved scores, rejected scores and GPA updates.

2.4 report_pkg

This package is responsible for generating student and course reports and calculating tuition fees.

Its public functions and procedures include:

tuition_for_student: Calculates the tuition fee for a student based on their Active enrollments.

tuition_for_credits: Calculates tuition based on the number of credits.

student_transcript: Displays a student's courses, scores, grades, GPA, credits and tuition.

course_report: Displays course information, available seats and grade distributions.

The package uses cursors and loops to retrieve and display information from the database.

3. Package Dependencies

The four packages work together, and each one has a specific responsibility.

The dependency structure is:

reg_constants_pkg provides the fixed values used by the other packages.

reg_util_pkg uses the constants to perform shared calculations and formatting.

registrar_pkg uses the constants and utility functions to manage enrollment, scores and GPA.

report_pkg uses the constants and utility functions to calculate tuition and generate reports.

This organization reduces repeated code and makes the system easier to maintain.

4. Public and Private Elements

Public elements are declared in a package specification. They can be accessed by other packages or programs.

Private elements are declared only inside a package body. They are used internally and cannot be called directly from outside the package.

In this project, public elements include the utility functions, enrollment procedures, score procedures, GPA procedures and reporting routines.

Private elements include:

can_enroll: Checks whether a student satisfies the enrollment requirements.

log_action: Records activities in the REGISTRAR_LOG table.

Session counters and session-related variables used internally by registrar_pkg.

Keeping these elements private protects the internal logic of the package and prevents unnecessary direct access.

5. Answers to the README Questions

Question 1: Why does reg_constants_pkg have no body, and what would have to be recompiled if the tuition rate changed next year?

The reg_constants_pkg package does not need a body because it only contains constant declarations. Its purpose is to define fixed values that can be accessed by other packages. Since it does not contain procedures or functions that require implementation, a specification is sufficient.

If the tuition rate changes next year, the constant in reg_constants_pkg would need to be updated. Since other packages depend on this constant, the dependent packages may need to be recompiled so that they use the updated value. This makes it easier to maintain the system because the tuition rate is defined in one place instead of being repeated in different packages.

Question 2: Explain when the initialization section runs, and what you observed when you called the package a second time in the same session and then again in a new session.

The initialization section of a package runs automatically the first time the package is referenced in a database session. It is used to initialize package variables and perform setup operations.

In this project, the initialization section records the session start time, retrieves the current semester from the COURSES table and displays a message indicating that registrar_pkg has been loaded.

Calling the package again in the same session does not execute the initialization section again because the package has already been initialized for that session.

When a new database session is started, the package is initialized again. Its session variables are also initialized for that new session.

My observation: [Add what you actually saw in SQL Developer when testing the package in the same session and in a new session.]

Question 3: After ROLLBACK, run print_session_summary again before reset_session. Explain why the counters did or did not go back to their earlier values.

The session counters do not automatically return to their earlier values after a ROLLBACK because package variables are stored in the session memory and are not part of the database transaction.

A ROLLBACK reverses database changes made during the transaction, such as enrollment records and log entries. However, it does not automatically reset the values stored in package variables.

Therefore, the session summary can still display the activities that were performed before the ROLLBACK.

To return the counters to zero, the reset_session procedure must be called.

Question 4: Explain why changing a package body does not force the objects that call the package to be recompiled, while changing its specification can.

A package specification contains the public elements that other programs use when accessing the package. It acts as an interface between the package and other database objects.

A package body contains the actual implementation of the procedures and functions declared in the specification.

When only the package body is changed, the public interface remains the same. Therefore, other programs that depend on the package can continue using it without necessarily being recompiled.

However, when the package specification changes, the public interface may also change. Other packages or programs that depend on it may need to be recompiled because their dependencies could be affected.

This separation makes PL/SQL packages easier to maintain because internal implementation changes can be made without unnecessarily affecting other programs.

6. Challenges Faced

During this assignment, some of the challenging areas included:

Understanding how to organize separate procedures and functions into packages.

Understanding the difference between package specifications and package bodies.

Deciding which elements should be public and which should remain private.

Implementing overloaded functions and understanding how Oracle identifies the correct version to execute.

Working with package variables and understanding how they maintain information throughout a database session.

Understanding how cursors and loops are used to generate student and course reports.

Testing the packages together and checking that the business rules were followed.

Note: Keep only the challenges that you actually experienced and adjust the wording to reflect your work.

7. Lessons Learned

This assignment helped me understand how PL/SQL packages improve the organization and management of database programs.

Some of the important lessons I learned include:

Packages help organize related functions and procedures into one logical unit.

Package specifications define the public interface, while package bodies contain the implementation and private elements.

Constants help avoid repeating fixed values throughout the system.

Function overloading allows different versions of a function to perform similar operations using different parameter types.

Package variables can maintain session information while a database session remains active.

Cursors and loops are useful for retrieving and displaying multiple database records.

ROLLBACK reverses database changes, but it does not automatically reset package variables.

Testing each package and then testing all packages together helps identify errors and verify that the system follows the required business rules.

8. Conclusion

The Registrar Module 2.0 project provided practical experience in developing and managing PL/SQL packages.

By dividing the system into four packages, the project improved the organization of the code and made it easier to reuse common functions and maintain the system.

It also helped me understand important PL/SQL concepts such as package specifications, package bodies, public and private elements, constants, function overloading, session state, initialization sections and cursors.

Overall, this assignment strengthened my understanding of how PL/SQL packages can be used to develop organized and maintainable database applications.