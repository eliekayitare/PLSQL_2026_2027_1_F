INSY 8311 – Database Development with PL/SQL
--Names: Manirarora Remy 

\-- ID:28949

Assignment 5: Registrar Module 2.0 – Packages

1. Project overview
The purpose of this assignment is to improve the Registrar Module developed in Assignment 4 by organizing standalone functions and procedures into four PL/SQL packages. The project introduces shared constants, overloading, public and private elements, package initialization and session management.

The module manages student enrollment, score recording, GPA calculations, tuition fees and academic reports while respecting the ten business rules. Using packages reduces code duplication, improves code organization, protects internal operations and makes the system easier to maintain.

2. Package dependencies
The four packages work together by sharing constants and utility functions. This reduces code duplication and makes the system easier to maintain.

Package	Depends on
reg\_constants\_pkg	None
reg\_util\_pkg	reg\_constants\_pkg
registrar\_pkg	reg\_constants\_pkg, reg\_util\_pkg
report\_pkg	reg\_constants\_pkg, reg\_util\_pkg
The constants package provides shared business rule values, while the utility package provides reusable functions. The registrar and report packages use these resources to perform their operations.

3. Public and private elements
Public interface reference:

Constants: all shared business-rule constants.
Utilities: letter\_grade, round\_score, student\_name (2 versions), seats\_left (2 versions), format\_rwf.
Registrar: enroll\_student (2 versions), record\_score, recalculate\_gpa, print\_session\_summary, reset\_session.
Reports: tuition\_for\_student, tuition\_for\_credits, student\_transcript, course\_report.
Private element	Reason
can\_enroll	Internal validation
log\_action	Controlled logging
v\_enrolled	Protect enrollment count
v\_enroll\_rejected	Protect rejection count
v\_scores\_saved	Protect saved score count
v\_scores\_rejected	Protect rejected score count
v\_gpa\_updated	Protect GPA update count
v\_session\_start	Preserve start time
v\_semester	Preserve semester information
4. Required README questions
Phase 1: Constants Package
The constants package has no body because all constants are declared and initialized directly in the specification. If the tuition rate changes, only the constant in the specification needs to be updated. Affected dependent packages must be checked and recompiled if necessary.

Phase 3: Package Initialization
The initialization section runs when the package is first accessed in a session. During testing, repeated calls in the same session maintained the same timestamp. In a new session, the package initializes its variables again with a new timestamp and zero counters.

Rollback and Session State
After rollback, the database returned to 75 enrollments and zero logs, but the session counters remained unchanged. This happened because package variables are stored in session memory and are not controlled by database transactions. Calling reset\_session returned all counters to zero.

Phase 5: Package Recompilation
The package specification defines the public interface, while the body contains the implementation. Changing the body normally does not affect the public interface. However, changing the specification can invalidate dependent objects. During testing, all seven package objects remained VALID after recompiling the registrar package body.

5. Observed test results
Each package was tested individually, followed by integration testing to verify business rules, package behavior and transaction control.

Phase	Verification	Actual result
0	SQL baseline	75 enrollments, 0 logs
1–3	Package compilation	Successful
4	Tuition calculation	Matched baseline
4	Computer Science report	10 courses, 58 enrollments
5	Enrollment validation	1 successful, 5 rejected
5	Score rounding	87.3 to 87.5 (B)
5	GPA recalculation	2.80 to 3.05
5	Session reset	All counters zero
5	Private function access	PLS-00302
5	Rollback	75 enrollments, 0 logs
5	Package management	7 VALID objects, 12 routines removed
Test P14 confirmed that private routines cannot be accessed externally and was commented out after testing. P9 rejected the invalid score, although the original score was not separately checked.

The final verification confirmed that all four packages remained valid after removing the old standalone routines.

6. Challenges faced
Converting standalone routines into packages.
Understanding public and private elements.
Fixing invalid GPA triggers.
Implementing overloaded functions and procedures.
Understanding package initialization and session variables.
Managing rollback and session counters.
Removing old routines without affecting package dependencies.
7. Lessons learned
Creating and organizing package specifications and bodies.
Understanding public and private elements.
Using constants to avoid hardcoded values.
Implementing function and procedure overloading.
Managing package initialization and session state.
Using explicit and parameterized cursors.
Understanding transaction control and rollback.
Managing package dependencies and recompilation.
Improving code reusability and maintainability.
8. Execution
To run the project, connect to the Oracle lab database using Oracle SQL Developer and execute the following scripts in order:

01\_setup\_and\_baseline.sql
02\_reg\_constants\_pkg.sql
03\_reg\_util\_pkg.sql
04\_registrar\_pkg.sql
05\_report\_pkg.sql
06\_integration\_test.sql
07\_package\_management.sql Enable SERVEROUTPUT to display test results and session summaries. Run each script using F5 (Run Script) and verify the output before proceeding to the next script.

