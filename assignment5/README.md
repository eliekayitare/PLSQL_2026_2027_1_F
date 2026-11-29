# Assignment 5: Registrar Module 2.0 — Packages

**Author:** Kamikazi Carmen Mignonne  
**Student ID:** 28848  


## 1. Overview and Project Structure

In this assignment, I worked on improving the registrar module by organizing the standalone functions and procedures from Assignment 4 into four PL/SQL packages.

The main purpose was to make the code easier to manage, reuse, and maintain. Instead of keeping different functions and procedures separately, I grouped related operations into packages based on their responsibilities.

I created the packages in the `XEPDB1` schema (`LECTURER`). They handle common constants, utility functions, student enrollment operations, and reports.

I also worked on overloaded functions, private package elements, and session counters. Another important requirement was Rule R9, which states that packages should not contain `COMMIT` or `ROLLBACK` statements.

### Project Structure

```text
Assignment5/
├── 01_setup_and_baseline.sql
├── 02_reg_constants_pkg.sql
├── 03_reg_util_pkg.sql
├── 04_registrar_pkg.sql
├── 05_report_pkg.sql
├── 06_integration_test.sql
├── 07_package_management.sql
├── README.md
└── 28848_carmen_kamikazi_assignment5.pdf
```

Each SQL file handles a different part of the assignment, starting with the database setup and ending with integration testing and package management.

## 2. Package Dependencies and Architecture

I organized the four packages in a way that allows them to work together without creating circular dependencies.

Each package has its own responsibility:

### 1. reg_constants_pkg

This package contains the fixed values used throughout the registrar module.

Examples include grade boundaries, minimum passing marks, GPA limits, tuition rates, student statuses, and action names used in logging.

I placed these values in one package so that the other packages can use the same values instead of declaring them separately.

This also makes future changes easier because I only need to update the constant in one place.

### 2. reg_util_pkg

This package depends on `reg_constants_pkg`.

It contains helper functions used for common operations, such as:
- Converting scores into letter grades using `letter_grade`.
- Rounding scores using `round_score`.
- Getting student names using overloaded `student_name` functions.
- Checking available course seats using overloaded `seats_left` functions.
- Formatting amounts in Rwandan francs using `format_rwf`.

These functions are read-only, which means they can also be used in SQL SELECT statements.

### 3. registrar_pkg

This package depends on `reg_constants_pkg` and `reg_util_pkg`.

It handles the main registrar operations, including:
- Enrolling students in courses.
- Recording student scores.
- Recalculating student GPAs.
- Tracking activities during a database session.
- Displaying session summaries.
- Resetting session counters.

It also interacts with the STUDENTS, COURSES, ENROLLMENTS, and REGISTRAR_LOG tables.

### 4. report_pkg

This package also uses `reg_constants_pkg` and `reg_util_pkg`.

Its main responsibility is generating reports and calculating tuition.

It contains:
- `tuition_for_credits`
- `tuition_for_student`
- `student_transcript`
- `course_report`

I separated reporting operations from enrollment operations to make the overall structure easier to understand and maintain.

## 3. Public and Private Elements

One important part of this assignment was understanding the difference between public and private elements in PL/SQL packages.

Public elements are declared in the package specification, meaning other programs can access them.

Private elements are declared only inside the package body, so they are hidden from external users.

### Public Elements

I made the following elements public because they are needed by other packages or by users of the registrar module.

**reg_constants_pkg**

All constants beginning with `c_` are public. This allows the other packages to use the same values for grades, scores, GPA requirements, tuition, and statuses.

**reg_util_pkg**

I exposed the utility functions because they are used by other packages and SQL queries.

These include `letter_grade`, `round_score`, the overloaded `student_name` and `seats_left` functions, and `format_rwf`.

**registrar_pkg**

I made the main registrar operations public so they can be called when performing enrollment and other student-related activities.

These include:
- `enroll_student`
- `record_score`
- `recalculate_gpa`
- `print_session_summary`
- `reset_session`

The `enroll_student` procedure has two overloaded versions.

**report_pkg**

The tuition calculation functions and reporting procedures are public because they need to be accessible when generating reports.

### Private Elements

I kept some elements private because they are only needed internally by the package.

In `registrar_pkg`, these include:

**1. log_action**

I made this procedure private so that external users cannot directly create arbitrary or incorrect audit records in REGISTRAR_LOG.

Logging is instead handled internally when valid registrar operations take place.

**2. can_enroll**

This is an internal function that checks whether a student can enroll in a course.

It checks the conditions in a specific order:

1. Student exists.
2. Student is active.
3. Course exists.
4. Student is not already enrolled.
5. Course has available space.
6. Student meets the GPA requirement.
7. If all checks pass, the result is `OK`.

I kept this function private because it is part of the internal enrollment process.

**3. reject_enroll**

This helper handles rejected enrollment attempts.

It records the rejection, increases the `g_enroll_rejected` counter, and prepares the rejection message.

Keeping this logic in one place avoids repeating the same code in different procedures.

**4. Session Variables**

I also kept the session variables private.

These include:

- `g_enrolled`
- `g_enroll_rejected`
- `g_scores_saved`
- `g_scores_rejected`
- `g_gpa_updates`
- `g_start_time`
- `g_semester`

These variables keep track of activities during the current database session.

I made them private so external users cannot directly change the counters or modify the session information.

Instead, users interact with them through procedures such as `print_session_summary` and `reset_session`.

## 4. Answers to README Questions

### Question 1: Why Does reg_constants_pkg Have No Package Body?

**Why I Did Not Create a Body**

The `reg_constants_pkg` package only contains constant declarations.

Since the constants are assigned their values directly in the package specification, there is no need for additional executable code in a package body.

For this reason, I only created the package specification.

**What Happens When the Tuition Rate Changes Next Year?**

I would change `c_tuition_per_credit` in the package specification and recompile it.

Recompiling the specification invalidates every object that depends on it. My `USER_DEPENDENCIES` query in `07_package_management.sql` shows three packages that depend on `reg_constants_pkg`: `reg_util_pkg`, `registrar_pkg` and `report_pkg`. Their bodies would have to be recompiled (Oracle can also do this automatically the next time they are called).

Only `report_pkg` reads the tuition constant directly, but all three are marked invalid, because they depend on the specification as a whole.

### Question 2: When Does the Package Initialization Section Run?

**When It Runs**

The initialization section runs once per database session, the first time the package is referenced.

For example, when `registrar_pkg` is used for the first time, its initialization section executes and displays a message showing the current semester.

It also initializes the session information and counters.

**What I Observed**

In `06_integration_test.sql` the line `registrar_pkg loaded for Fall 2024` was printed once, at the first call of the session (the warm-up `reset_session` block). Later calls in the same session did not print it again. `P12` and `P13` both showed the same `Session started` time (2026-11-20 14:33:25), and the counters kept their values until `reset_session` was called.

When I ran the test again in a new connection, the loading message appeared again and the start time was new. The counters started at zero.

So the initialization section runs once per session, on the first reference to the package. Calling the package again in the same session does not run it, and a new session runs it again.

### Question 3: What Happens to Session Counters After ROLLBACK?

**What I Observed**

During testing, I noticed that executing `ROLLBACK` did not return the session counters to their previous values.

**Why This Happens**

The reason is that package variables are stored in session memory (PGA), while `ROLLBACK` affects changes made to the database.

For example, if I insert a new enrollment or update a record, ROLLBACK can undo that database change.

However, if a package counter increases during the operation, that change is stored in session memory and is not automatically reversed by ROLLBACK.

Therefore, the counters keep their updated values until I call `registrar_pkg.reset_session` or the database session ends.

This helped me understand the difference between database transactions and session-level package variables.

### Question 4: What Is the Difference Between Changing a Package Body and a Package Specification?

**Changing a Package Body**

If I change only the package body without modifying the specification, other programs that use the package generally do not need to be recompiled.

This is because the public interface remains the same.

The internal implementation changes, but the way other programs access the package stays unchanged.

**Changing a Package Specification**

Changing the package specification can affect other program units that depend on it.

For example, adding, removing, or modifying public declarations may cause dependent packages, procedures, functions, or views to become invalid.

These objects may need to be recompiled so they can work with the updated specification.

## 5. Lessons Learned and Challenges Faced

While working on this assignment, I learned more about how PL/SQL packages are organized and how different package features work together.

I also faced a few challenges during implementation.

### Overloading Resolution Rules

One challenge was understanding how Oracle decides which overloaded function to execute.

I learned that Oracle uses the number, order, and data types of parameters to identify the correct version.

It does not use parameter names or return types to distinguish overloaded functions.

For example, `seats_left(NUMBER)` and `seats_left(VARCHAR2)` work because they have different parameter types.

Similarly, the two `student_name` functions can be distinguished because one accepts a NUMBER and the other accepts two VARCHAR2 parameters.

I also learned that one overloaded function can reuse another function's logic instead of repeating the same code.

### Single-Transaction Testing and ORA-04068

Another challenge was running all the integration tests in `06_integration_test.sql` while keeping the database changes inside one transaction.

Some tests depended on records created by earlier tests.

For example, I had to retrieve the enrollment ID created in P1 dynamically so that I could use it later in P8.

I also included a warm-up `reset_session` block to handle situations where an earlier package compilation caused an `ORA-04068` error due to an invalidated package state.

This helped me understand the importance of package state when working with multiple procedures in the same database session.

### Safe Removal of Standalone Objects

I also had to be careful when removing the standalone functions and procedures created in Assignment 4.

Before dropping them, I checked `USER_DEPENDENCIES` to make sure that no active package still depended on those older objects.

This was important because removing an object that is still being used could cause other database objects to become invalid.

Overall, this assignment helped me understand how packages make PL/SQL programs more organized and reusable. I also gained practical experience with package specifications and bodies, function overloading, private variables, session management, and package dependencies.