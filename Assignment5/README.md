# Assignment 5: Registrar Module 2.0 - Packages

**Student Name:** Munyurangabo Manzi Sonny 
**Student ID:** 20251SEN186
**Course:** INSY 8311 - Database Development with PL/SQL  
**Submission Date:** 01/12/2026

---

## Overview

For this assignment, I reorganized the Registrar Module from Assignment 4 into four separate packages. The main goal was to eliminate code duplication, centralize all the constants, and hide internal helper functions that shouldn't be accessible from outside.

The four packages are:
- **reg_constants_pkg** - holds all fixed values like grade boundaries and tuition rates
- **reg_util_pkg** - common functions used by other packages
- **registrar_pkg** - handles enrollment, scores, and GPA calculations
- **report_pkg** - generates reports and calculates tuition

Working with packages made the code much cleaner and easier to understand compared to having everything as standalone procedures.

---

## Package Dependencies

Each package builds on the previous ones:

**reg_constants_pkg** doesn't depend on anything - it just defines constants.

**reg_util_pkg** uses constants from reg_constants_pkg for things like grade boundaries and rounding.

**registrar_pkg** needs both reg_constants_pkg and reg_util_pkg to do enrollments and calculate GPAs.

**report_pkg** also uses both reg_constants_pkg and reg_util_pkg for formatting and calculations.

## Public vs Private Elements

### reg_constants_pkg
Everything is public because all the other packages need access to these constants. There's no body for this package since constants are just declared in the specification.

### reg_util_pkg  
All functions are public since they're meant to be reusable utilities. I made them all callable from SQL queries too by not including any DML operations.

### registrar_pkg
Public procedures: enroll_student (both versions), record_score, recalculate_gpa, print_session_summary, reset_session

Private elements: can_enroll function and log_action procedure

I made can_enroll private because it's just an internal check - users shouldn't call it directly, they should use enroll_student instead. The log_action procedure is private because only the package itself should write to the log, not external code.

The session counters are also private variables that track activity during a session.

### report_pkg
Everything is public since these are all reporting functions meant to be called by users. The tuition_for_credits function could have been private but I left it public in case someone needs it separately.

---

## Answers to README Questions

### Question 1: Why does reg_constants_pkg have no body, and what would need recompilation if tuition changes?

The reg_constants_pkg package doesn't need a body because it only contains constant declarations. Constants can be fully defined in the specification without any implementation code, so there's nothing to put in a body.

If the tuition rate changes next year, we would have to recompile the package specification with the new value. When the specification changes, Oracle automatically invalidates any packages that depend on it - in this case, that would be reg_util_pkg, registrar_pkg, and report_pkg. All three would need to be recompiled so they pick up the new constant value.

### Question 2: When does the initialization section run?

The initialization section runs once per session, the first time you reference anything in the package. I tested this by calling registrar_pkg.enroll_student and saw the "registrar_pkg loaded for Fall 2024" message appear.

When I called the package again in the same session, the initialization section didn't run again - the message didn't appear and the session counters kept their values from before. But when I disconnected and reconnected (new session), the initialization ran again and I saw the message, and all the counters were back at zero.

So basically the package initializes once when you first use it in a session, and then it stays in memory with its state preserved until you disconnect.

### Question 3: What happens to counters after ROLLBACK?

After running the tests and doing ROLLBACK, I ran print_session_summary again. The counters still showed the same values - they didn't reset.

This makes sense because package variables are stored in memory (session state), not in the database. ROLLBACK only undoes database changes like INSERT, UPDATE, DELETE. It doesn't affect PL/SQL variables. 

The counters track what operations were attempted during the session regardless of whether those changes were committed or rolled back. To reset the counters, you have to explicitly call reset_session - ROLLBACK won't do it.

### Question 4: Why does changing a package body not force recompilation?

When you change a package body, dependent objects don't need recompilation because the public interface (the specification) hasn't changed. The specification defines what parameters each procedure takes and what each function returns - that's the contract that other code relies on. As long as that contract stays the same, it doesn't matter if you change the internal implementation.

But if you change the specification - like adding a parameter or changing a return type - then Oracle has to recompile everything that calls the package because the contract changed and the calling code might not work anymore.

---

## What I Learned

Working with packages was really different from standalone procedures. The biggest benefit is that you can hide things - like the can_enroll function that checks eligibility. Before, anyone could call it directly, but now it's private so it can only be used inside registrar_pkg where it belongs.

Having all the constants in one place (reg_constants_pkg) made everything cleaner. In Assignment 4 I had the number 25 for GPA calculation repeated in multiple places, which was messy. Now if something needs to change, I only change it once.

The overloading feature is useful - I can call enroll_student with either a course ID or course code, and Oracle figures out which version to use based on the parameter type. This makes the interface simpler for users.

Package variables for session tracking were interesting. They persist across procedure calls but reset when you start a new session. I had to be careful with the initialization section timing - it only runs once per session when the package first loads.

## Challenges I Ran Into

The hardest part was getting the cursor syntax right in course_report. The assignment wanted an explicit cursor with OPEN/FETCH/CLOSE for the outer loop, which I hadn't used much before. I kept forgetting to CLOSE the cursor at first.

Understanding autonomous transactions took some time. I needed it for log_action so the logs would stay even after ROLLBACK, but the syntax with PRAGMA AUTONOMOUS_TRANSACTION was new to me.

Testing was tricky because I had to set up specific conditions (like making course 115 have max_students = 3) to trigger the "COURSE FULL" rejection. Had to be careful to ROLLBACK everything after testing.

The dependency stuff confused me at first - why does changing a package body not invalidate other packages, but changing the spec does? Eventually it made sense that the spec is like a contract that other code depends on.

## Test Results

All 15 tests passed when I ran 06_integration_test.sql:
- Enrollments worked for valid students and rejected properly for the 5 test cases
- Overloaded functions both returned the same value (14 seats left)
- Score rounding worked (87.3 became 87.5)
- GPA calculation updated correctly
- Tuition matched the baseline query from Phase 0
- Session counters tracked everything and reset worked
- The private function test showed it can't be called from outside (expected behavior)
- ROLLBACK restored the database but didn't affect session counters

The tuition calculations from report_pkg matched exactly with my SQL baseline query from Phase 0, which was a good confirmation that the formula was right.
