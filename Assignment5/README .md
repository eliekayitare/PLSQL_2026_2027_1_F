Assignment 5: Registrar Module 2.0: Packages
Rwigamba Irakoze Corban  20251SEN254

Course: INSY 8311: Database Development with PL/SQL
What the project does
In Assignment 4, the registrar functions and procedures were separate. In this assignment, they are organized into four packages to make the code easier to manage, keep fixed values in one place, and hide internal helper routines.

How to run
Connect to XEPDB1 using the lecturer's database account and run the scripts in order from 01 to 07 with F5 in SQL Developer. Make sure DBMS Output is enabled.

File	Purpose
01_setup_and_baseline.sql	Creates missing logging objects and runs baseline queries.
02_reg_constants_pkg.sql	Defines the module's constants.
03_reg_util_pkg.sql	Provides shared utility functions, including overloaded routines.
04_registrar_pkg.sql	Handles enrollment, scores, GPA, and session counters.
05_report_pkg.sql	Generates tuition information and reports.
06_integration_test.sql	Runs tests P1–P15 and finishes with ROLLBACK.
07_package_management.sql	Checks dependencies and package status, recompiles packages, and retires old routines.

How the packages depend on each other
reg_constants_pkg provides constants to reg_util_pkg. Both registrar_pkg and report_pkg use the constants and utility packages. The registrar and report packages do not depend on each other.

The USER_DEPENDENCIES query in script 07 is used to check these relationships.
Public and private elements
The constants, utility, and report packages expose the elements intended for other programs to use.

The registrar_pkg body keeps internal helpers and session variables private:
- can_enroll checks enrollment rules.
- log_action records actions in REGISTRAR_LOG.
- course_level supports the course-level check for rule R4.
- The session counters track accepted and rejected actions.
- g_started and g_semester store session information.

Keeping these elements private prevents outside programs from changing internal state or bypassing the normal enrollment process.
README question 1: Why reg_constants_pkg has no body
The package contains only constants, so its specification is enough. If the tuition rate changes, update c_tuition_per_credit in the specification and recompile it. Dependent objects may become invalid and need recompilation.

README question 2: When the initialization section runs
The initialization section runs the first time registrar_pkg is used in a session. It does not run again during that same session. A new database session gets a new package state.

Include your actual SQL Developer observations and start times here, based on your screenshots.
README question 3: Counters after ROLLBACK
ROLLBACK removes uncommitted table changes, such as test enrollments and log records. It does not reset package variables because those variables are stored in session memory.

The counters therefore retain their values until reset_session is called or a new session begins.
README question 4: Body changes versus specification changes
The specification defines the public interface, while the body contains the implementation. Changing only the body generally does not require callers to be recompiled. Changing the specification can invalidate dependent objects because the public interface may have changed.

Lessons learned

- Packages organize related database code.
- Constants reduce repeated fixed values.
- Overloading allows routines to share a name while accepting different arguments.
- Package variables can retain their values after a transaction is rolled back.
- Cursors can help organize report processing.

Challenges faced

- Invalid column error: The lab schema stores the course department as text, so the query needed to use the actual column.
- Changed test data: Earlier runs affected the data, so the original lab data needed to be restored before final testing.
- Inconsistent constant names: The package constant names had to be made consistent to avoid compilation errors.
- DBMS Output: Output appeared after running scripts with F5 and enabling server output.