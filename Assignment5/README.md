Student Name: Nurssah Ufitinema
Student ID: 29584
Course: INSY 8311 – Database Development with PL/SQL
Assignment: Assignment5


1.PROJECT OVERVIEW

This assignment is about improving the registrar Module using PL/SQL packages.l divided the code into four packages to make it easier to organize,use and maintain.

The four packages are:

. REG_CONSTANTS_PKG
. REG_UTIL_PKG
. REGISTAR_PKG
. REPORT_PKG

 I created and tested all four packages. I also checked the business rules,generated reports and tested how packages work together.

 2. PACKAGE ORGANISATION
 REG_CONSTANTS_PKG

 This package stores the main values used in the project,such as tuition per credit,score limits,GPA limits,grade limits and student status.

 it only has a package specification because it stores constants.it does not need a package body.

  REG_UTIL_PKG

  This package contains common functions that are used in other packages.

  it includes functions getting letter grades,rounding scores,getting student names,checking available seats and formatting Rwandan francs.

  I also used function overloading for student_name and seats_left.This means i can use the same function name with different types of input.

  REGISTRAR_PKG

  This package handles the student enrollment,recording scores,updating GPA and managing sessions.This has public procedures that can be called from outside the packege.it also has private routines like can_enroll and log_action,which are only used the package.

  REPORT_PKG

This package is used to prepare and display reports.

it includes student transcript information,course reports and tuition information.

3. PACKAGE DEPENDENCIES

The four packages are connected because some of them use functions and constants from the others.

. REG_UTIL_PKG uses constants from REG_CONSTANTS_PKG.
. REGISTRAR_PKG uses constants from REG_CONSTANTS_PKG and functions     from REG_UTIL_PKG.
. REPORT_PKG uses fnctions and constants from the other packages to
prepare reports.

i checked these connections using USER_DEPENDENCIES.

4. PUBLIC AND PRIVATE ELEMENTS 

Public elements are declared in the package specification.This means other programs can access and use them.

private elements are written inside the package body.They can only be inside that package.

for example,can_enroll and log_action are private routines in REGISTRAR_PKG.They help to check enrollment rules and save actions in the log table.

i made these routines private because other program do not need to call them directly.They are only needed inside the package.

5. ANSWERS TO THE README QUESTIONS

Question 1-phase 1

Why does REG_CONSTANTS_PKG have no package body?

REG_CONSTANTS_PKG has no package body because it only stores constants.it does not have functions or procedures that need to be implemented.

if the tuition rate changes,i only need to update the constant in the package specification. However,objects that depend on the changed specification may need to be recompiled.

Question 2-phase 3

when does package initialization run?

package initialization runs when the package is first loaded in a database session.

In my package,the initialization section saves the session start time and gets the current semester from the courses table.

The package keeps its session variables while the same database session is active.When a new session starts,the package is loaded again and initialization runs again.

Question 3- phase 5

Why does ROLLBACK not reset the session counters?

The session counters are package variables stored in memory,not records stored in database tables.

When i use ROLLBACK,Oracle cancels database changes,but it does not reset package variables.

To set the counters back to zero, i need to call reset_session.

Question 4_phase 5

Why does changing a package body not normally require callers to be recompiled?

The package specification contains the public elements,while the package body contains the code that makes them work.

When i change only the package body and do not change the specification,the public part stays the same.Because of this,programs that use the package normally do not need to be recompiled.

But when i change the package specification,dependent programs may need to be recompiled because the public part has changed.

6. LESSONS LEARNED

During this assignment,i learned how to organize PL/SQL code using packages.I also understood better how package specifications and package bodies work.

i practised using function overloading,private routines,package variables and package initialization.

i also learned how to check package dependencies and test different packages together.

7. CHALLENGES FACED

One challenge i faced was an extra enrollment record that made the enrollment count 76 instead of the expected 75.

i checked the enrollment records and found the extra row. i deleted it,and the enrollment count returned 75.After that,i ran the integration test again.

Another challenge was checking the package dependencies and removing old standalone functions and procedures that were no longer needed.

8. FINAL RESULTS

I successfully created and compiled the four packages. i also tested their functions and procedures and ckecked that they worked together.

The integration test passed its main checks.i also checked the reports and package depedencies.

At the end,the enrollment count returned to the original total of 75 after the rollbck test.

Overall,this assignment helped me understand how to use PL/SQL packages to organize code and make it easier to reuse and maintain.
