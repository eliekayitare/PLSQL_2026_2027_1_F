# Assignment 5: Registrar Module 2.0
**Author:** Kirenga Aime Jules  
**Student ID:** 27345  

## 1. Project Overview
The purpose of this assignment is to rebuild the Registrar Module developed in Assignment 4 using PL/SQL packages.

The new module organizes related functions and procedures into four packages. It also introduces public and private elements, package constants, overloaded functions, session variables, package initialization, and package dependency management.

The system uses the existing database tables, including:
- `STUDENTS`
- `COURSES`
- `ENROLLMENTS`
- `REGISTRAR_LOG`
- `EMPLOYEES`
- `DEPARTMENTS`

## 2. Project Structure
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
└── 27345_Kirenga_Aime_Jules_assignment5.pdf
```

## 3. Phases & Key Questions

### Phase 0: Setup and SQL Baseline (`01_setup_and_baseline.sql`)
- Verify or create `REGISTRAR_LOG` and its sequence (`REGISTRAR_LOG_SEQ`).
- Run the tuition baseline query.
- Run the grade distribution query.
- List existing standalone functions and procedures.
- Record the outputs for later comparison.

Phase 0 is the preparation stage of Assignment 5. Before creating the four PL/SQL packages, you must make sure that the database has the required logging structure and collect baseline information about the existing Registrar Module.

### Phase 1: Constants Package (`02_reg_constants_pkg.sql`)
- Create `REG_CONSTANTS_PKG` specification.
- Declare all required constants.
- Compile and verify the package.
- Document why it has no body.

**Q1. Explain why this package has no body, and what would have to be recompiled if the tuition rate changed next year.**  
`REG_CONSTANTS_PKG` contains only constant declarations in its package specification. It does not contain functions or procedures that require implementation in a package body. Because other packages reference constants from `REG_CONSTANTS_PKG` rather than hardcoding fixed values such as the tuition rate of RWF 150,000, changing the tuition rate in `REG_CONSTANTS_PKG` modifies its specification, requiring dependent packages (`REPORT_PKG`, `REG_UTIL_PKG`, `REGISTRAR_PKG`) to be recompiled.

### Phase 2: Utility Package (`03_reg_util_pkg.sql`)
- Create utility package specification and body.
- Implement all required functions.
- Implement overloaded `student_name` and `seats_left`.
- Test every function using SQL.

**Q2. Explain how Oracle knows which version of `student_name` or `seats_left` to run, and why two versions that both take a single `NUMBER` parameter would not work.**  
Oracle uses the number, data types, and order of parameters to identify which overloaded function should be executed. Function overloading allows using the same function name for different operations provided their parameter lists are distinguishable; two functions with the same name and identical parameter types and counts would be ambiguous and cause a compilation/runtime resolution error.

### Phase 3: Registrar Package (`04_registrar_pkg.sql`)
- Create the public package specification.
- Implement private `can_enroll` and `log_action`.
- Implement both enrollment procedures.
- Implement score recording and GPA recalculation.
- Add session counters and initialization.
- Test the public procedures and session behavior.

**Q3. Explain when the initialization section runs, and what you observed when you called the package a second time in the same session and then again in a new session.**  
The package initialization runs only once when the package is first referenced in a database session. When called again in the same session, the session counter values remained intact and were not re-initialized. However, in a new session, the initialization section ran again and the variables started with fresh default values.

### Phase 4: Report Package (`05_report_pkg.sql`)
- Create tuition functions (`tuition_for_credits`, `tuition_for_student`).
- Implement `student_transcript`.
- Implement `course_report` using the required cursors.
- Compare the results with Phase 0.

### Phase 5: Integration and Package Management (`06_integration_test.sql` & `07_package_management.sql`)
- Run all P1–P15 integration tests.
- Verify rollback and session counters.
- Inspect package objects and dependencies.
- Recompile the registrar package.
- Safely retire old standalone routines.

**Q4. After the `ROLLBACK`, run `print_session_summary` again (before `reset_session`). Explain why the counters did or did not go back to their earlier values.**  
`ROLLBACK` reverses uncommitted database DML changes (such as rows inserted into `ENROLLMENTS` or `REGISTRAR_LOG`), but it does not reset PL/SQL package variables stored in session memory (UGA). The session counters keep their values until `reset_session` is explicitly called or the session ends.

**Q5. Explain why changing a package body does not force the objects that call the package to be recompiled, while changing its specification can.**  
Dependent objects compile against a package's public specification (its interface). Changing only the package body keeps the public interface unchanged, so dependent objects remain `VALID`. Modifying the package specification alters the interface and invalidates dependent objects, forcing them to be recompiled.

## 4. Conclusion
Through this assignment, I organized PL/SQL programs into modular packages, implemented public and private elements, used function overloading, managed package dependencies, and handled session state and database transactions effectively.
