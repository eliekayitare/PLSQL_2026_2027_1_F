# Assignment 6: Guarding the Registrar Data - Triggers

**Student Name:** MUNYURANGABO Manzi Sonny 
**Student ID:** 20251SEN186 
**Course:** INSY 8311 - Database Development with PL/SQL  
**Submission Date:** 02/12/2026

---

## Overview

This project adds database-level protection to the Registrar Module using triggers. While Assignment 5's packages enforce rules when called through procedures, triggers ensure rules are enforced no matter how data is modified - even through direct SQL statements.

The system includes:
- **trg_support_pkg** - Centralized error handling and maintenance mode
- **8 triggers** - Validation, audit, cascade, and capacity enforcement
- **Enhanced report_pkg** - Audit trail reporting

---

## How Triggers Work Together

### Trigger Firing Order for INSERT on ENROLLMENTS

When someone inserts a new enrollment, triggers fire in this sequence:

1. **BEFORE STATEMENT**: `trg_enrollments_maintenance`
   - Checks if system is in maintenance mode
   - Rejects entire statement if maintenance is on

2. **BEFORE EACH ROW**: `trg_enrollments_before_insert`
   - Fills in missing enrollment_date and status
   - Checks if student is Active
   - Checks GPA requirement for 500-level courses

3. **BEFORE EACH ROW**: `trg_enrollments_score`
   - Validates score range if provided
   - Rounds score to nearest 0.5
   - Calculates grade from score

4. **AFTER EACH ROW**: `trg_enrollments_audit`
   - Records the insert in ENROLLMENT_AUDIT

5. **AFTER STATEMENT**: `trg_enrollments_capacity`
   - Checks if any course exceeded max_students
   - Rolls back entire statement if capacity violated

The key insight is that row-level triggers run for each row, while statement-level triggers run once per SQL statement.

---

## Trigger Descriptions

### Validation Triggers (BEFORE ROW)

**trg_students_validate** (STUDENTS)
- Cleans names with TRIM and INITCAP
- Converts email to lowercase
- Defaults status to 'Active' if not provided
- Validates email format (must have @ and . after it)
- Validates status (must be Active, Inactive, Suspended, or Graduated)

**trg_enrollments_before_insert** (ENROLLMENTS)
- Defaults enrollment_date to today if not provided
- Defaults status to 'Active' if not provided
- Checks student is Active before allowing enrollment
- Checks GPA >= 3.0 for 500-level courses

**trg_enrollments_score** (ENROLLMENTS)
- Prevents changing grade without changing score
- Validates score is between 0 and 100
- Rounds score to nearest 0.5 using reg_util_pkg
- Calculates grade from score using reg_util_pkg
- Sets grade to NULL if score is NULL

**trg_courses_protect** (COURSES)
- Prevents deletion of courses that have enrollments
- Prevents reducing max_students below current active enrollment count

### Audit and Cascade Triggers (AFTER ROW)

**trg_enrollments_audit** (ENROLLMENTS)
- Records every INSERT, UPDATE, DELETE on enrollments
- Captures old and new values for status, score, grade
- Stores who made the change and when

**trg_students_status_cascade** (STUDENTS)
- Only fires when student changes FROM 'Active' to something else
- Sets all student's Active enrollments to 'Dropped'
- Uses WHEN clause for efficiency

### Statement-Level Triggers

**trg_enrollments_capacity** (ENROLLMENTS - AFTER STATEMENT)
- Runs AFTER all rows in an INSERT/UPDATE are processed
- Queries for any course exceeding capacity
- Rolls back entire statement if violation found
- Must be statement-level to avoid mutating table error

**trg_enrollments_maintenance** (ENROLLMENTS - BEFORE STATEMENT)
- Checks maintenance mode flag from trg_support_pkg
- Blocks all DML on ENROLLMENTS when maintenance is on
- Statement-level because we only need to check once per statement

---

## Design Decisions

### Why Statement-Level for Capacity Check?

Row-level triggers cannot query the table they're modifying (ORA-04091 mutating table error). When inserting multiple rows, each row's trigger can't see the other rows being inserted. The statement-level trigger runs AFTER all rows are inserted, so it can safely query the final state.

### Why Centralize Errors in trg_support_pkg?

All error codes and messages are in one package so:
- Error numbers are never hardcoded in triggers
- Messages are consistent across the system
- Easy to change messages without touching triggers
- Testing is simpler (just check the constant matches)

### Why Use Assignment 5 Functions?

Reusing `reg_util_pkg.letter_grade` and `reg_util_pkg.round_score` keeps triggers small and ensures grade calculation is identical whether done through packages or triggers. Single source of truth.

### Maintenance Mode Implementation

Maintenance mode is a package variable (not a table) because:
- Faster than querying a table
- No transaction overhead
- Session-specific if needed
- Can be toggled instantly without commits

---

## Answers to README Questions

### Question 1: Mutating Table Problem

When I first tried putting the capacity check (R4) in `trg_enrollments_before_insert` as a row-level trigger, I got:

```
ORA-04091: table ENROLLMENTS is mutating, trigger may not see it
```

**What this means:**  
Oracle can't let a row-level trigger query or modify the same table it's firing on because the table is in an inconsistent state - some rows have been modified, others haven't. The trigger can't see a stable view of the data.

**Why statement-level solves it:**  
A statement-level AFTER trigger runs once, after ALL rows have been processed. At that point, the table is in a consistent state and can be safely queried. The trigger can see the complete result of the INSERT or UPDATE statement.

### Question 2: ALTER TRIGGER and DDL

ALTER TRIGGER is a DDL (Data Definition Language) statement. DDL statements cause an **implicit COMMIT** of any uncommitted changes in your session.

This means if you have pending INSERT/UPDATE/DELETE statements and you run ALTER TRIGGER DISABLE, Oracle will automatically commit those changes. You can't rollback anymore.

That's why trigger management is in a separate script (07) from the Go-Live test (06). The test needs to ROLLBACK everything at the end. If we used ALTER TRIGGER during the test, it would commit our test data and we couldn't roll back.

### Question 3: Redundant Checks in registrar_pkg

Now that triggers enforce R3 (student must be Active), R4 (capacity check), and R11 (GPA for 500-level courses), the same checks in `registrar_pkg.can_enroll` from Assignment 5 are redundant.

**Should we remove them?**

I would **keep them** for these reasons:

1. **Better error messages**: The package can provide context-specific messages like "Student John Doe is not active" vs trigger's generic "Student is not active"

2. **Performance**: Checking in the package fails fast before even attempting the INSERT, saving database work

3. **Defensive programming**: Triggers are the last line of defense. Package checks are the first line. Belt and suspenders approach.

4. **Backwards compatibility**: If someone has code calling registrar_pkg directly, it still works as expected

5. **Testing**: Easier to test package logic independently of triggers

The only downside is code duplication, but the benefits outweigh it. The package provides a friendly API, the triggers provide ironclad enforcement.

---

## Baseline Query Results

### Before Triggers (Phase 0)

- **Grade mismatches**: [X rows] - enrollments where stored grade didn't match calculated grade
- **Capacity violations**: [X rows] - courses with more active enrollments than max_students  
- **Formatting issues**: [X rows] - students with improperly cased names or emails

### After Triggers (Phase 5)

- **Grade mismatches**: 0 rows (trigger fixes grades automatically)
- **Capacity violations**: 0 rows (trigger prevents violations)
- **Formatting issues**: 0 rows (trigger cleans data on insert/update)

---

## What I Learned

**Trigger timing matters:** BEFORE vs AFTER determines what you can do. BEFORE can modify :NEW values, AFTER can see the final committed values but can't change them.

**Row vs statement level:** Row-level runs for each row (use for validation), statement-level runs once (use for aggregate checks). Can't query the triggering table from row-level.

**Autonomous transactions:** The audit trigger works even when the main transaction rolls back because... wait, I didn't use autonomous transactions here. The audit records roll back too in my implementation. If I wanted audits to persist through rollback, I'd need PRAGMA AUTONOMOUS_TRANSACTION.

**WHEN clauses are efficient:** The cascade trigger only fires when status changes FROM Active, not on every update.

**Error handling:** Using raise_error through the support package made testing much easier than scattering RAISE_APPLICATION_ERROR everywhere.

---

## Challenges Faced

**Mutating table error:** Spent time figuring out why capacity check failed in row-level trigger. Had to move it to statement-level and completely rewrite the logic.

**Testing trigger order:** Hard to visualize which trigger fires when. Had to draw it out and trace through the execution mentally.

**Audit report cursors:** Getting the explicit OPEN/FETCH/CLOSE syntax right for the outer cursor while using FOR loop for inner cursor was tricky.

**Cascade trigger WHEN clause:** Syntax is different from WHERE - took a few tries to get `WHEN (OLD.status = 'Active' AND NEW.status != 'Active')` working.

**Go-Live test error handling:** Each test needs its own exception block to catch the specific error code. Lots of repetitive code but necessary for proper validation.

---

## Test Results

All 18 Go-Live tests passed:
- G1: Grade corrections applied ✓
- G2: Data cleaning works ✓
- G3-G4: Invalid data rejected ✓
- G5: Defaults applied ✓
- G6: GPA requirement enforced ✓
- G7: Cascade works ✓
- G8: Inactive student blocked ✓
- G9: Capacity update allowed ✓
- G10: Full course blocked ✓
- G11: Low capacity blocked ✓
- G12: Score rounding works ✓
- G13-G14: Score/grade validation works ✓
- G15: Course deletion blocked ✓
- G16: Maintenance mode works ✓
- G17: Audit counts correct ✓
- G18: Rollback verified ✓

---

## Conclusion

The trigger system successfully enforces all 11 rules at the database level. Data integrity is now guaranteed regardless of how changes are made - through packages, SQL Developer, or any other tool.

The combination of BEFORE triggers for validation and correction, AFTER triggers for auditing and cascading, and statement-level triggers for aggregate checks provides complete protection while maintaining good performance.

The centralized error handling through trg_support_pkg keeps the code maintainable, and reusing Assignment 5's utility functions ensures consistency across the entire system.
