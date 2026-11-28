# Assignment 6: Guarding the Registrar Data (Triggers)

**Student:** Kalisa Jedidia  
**Student ID:** 29565  
**Branch:** `29565_kalisa_jedidia_assignment6`

## 1. Overview

This assignment uses PL/SQL triggers to protect the registrar database and keep its data consistent. The triggers enforce business rules, validate records, prevent invalid changes, maintain audit records, and handle related updates automatically.

All scripts should be run in numerical order, from `01` to `07`, using the `LECTURER` account in `XEPDB1`.

## 2. Baseline Results

Before creating the triggers, I checked the existing data.

| Check | Result |
|---|---:|
| Grade mismatches | 13 |
| Capacity violations | 0 |
| Formatting violations | 0 |

The 13 grade mismatches were found in enrollment IDs 2, 14, 16, 24, 31, 35, 43, 47, 53, 62, 68, 69, and 73.

## 3. How the Triggers Work Together

The triggers work together to enforce the registrar's rules:

- **Validation triggers** check student information, enrollment details, scores, grades, and course restrictions.
- **Audit triggers** record changes made to enrollment records.
- **Cascade triggers** automatically update active enrollments when a student's status changes.
- **Capacity triggers** check that a course does not exceed its allowed number of students.
- **Maintenance triggers** prevent changes to enrollment records when maintenance mode is enabled.

### INSERT order for ENROLLMENTS

When a new enrollment is inserted, the triggers work in this order:

1. The maintenance trigger checks whether maintenance mode is enabled.
2. The `BEFORE INSERT` trigger checks the student, enrollment status, defaults, and course requirements.
3. The score trigger validates the score and derives the correct grade.
4. The row is inserted.
5. The audit trigger records the new enrollment.
6. The statement-level capacity trigger checks the course capacity after the statement finishes.

## 4. Design Decisions

- I used `trg_support_pkg.raise_error` and the package error constants to keep error handling consistent.
- I reused the utility functions from Assignment 5 for score rounding and grade calculation.
- I allowed email addresses to remain NULL because they are not required for every student.
- I relied on foreign key constraints to reject references to records that do not exist.
- I used a statement-level trigger for capacity checking to avoid querying the table while its rows are being changed.
- I used a `WHEN` condition for the student status cascade so that it only applies when the relevant status condition is met.

## 5. Questions and Answers

### Q1. Why does checking capacity inside a row-level trigger cause an error?

A row-level trigger cannot query the same table that is currently being modified. Doing so causes the mutating-table error `ORA-04091`.

I tested this using a temporary trigger. The solution is to perform the capacity check in an `AFTER STATEMENT` trigger, when the statement has finished changing the table.

### Q2. Why is trigger management kept separate from the Go-Live tests?

Commands such as `ALTER TRIGGER` are DDL statements. They can cause an implicit commit, which could affect the transaction used by the Go-Live tests.

For this reason, trigger disabling and enabling are handled separately from the main tests. The test update is rolled back before the audit trigger is enabled again.

### Q3. Should the package checks be removed now that triggers enforce the rules?

I kept the package checks because they still provide useful validation and clear error messages. The triggers enforce the rules automatically when data is changed, while the package can also be useful when other procedures need to perform checks.

## 6. Go-Live Test Results

The Go-Live tests check the main business rules and confirm that invalid operations are rejected.

The audit test recorded:

- **INSERT:** 1
- **UPDATE:** 73
- **DELETE:** 0

After the tests were rolled back, the original database state was confirmed:

- 75 enrollments
- 50 students
- 35 available seats for course 115
- No remaining audit records from the rolled-back tests

## 7. Lessons Learned

This assignment helped me understand how triggers can enforce business rules automatically and protect database consistency.

I also learned the importance of choosing the correct trigger timing and level. In particular, statement-level triggers are useful when a check needs to query a table that is being modified.

One of the main challenges was avoiding mutating-table errors and making sure that audit records and cascade updates worked correctly.

Overall, I learned how different triggers and packages can work together to protect a database.
