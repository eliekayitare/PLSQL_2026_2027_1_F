# PL/SQL Assignment 4 – AUCA Registrar Module

## 1. Organisation of the Module

The project is organised into five SQL files. Each file handles a different phase of the assignment.

### Phase 0 – Setup and SQL Baseline

**File:** `01_setup_and_baseline.sql`

This file prepares the database for the registrar module. It creates the `REGISTRAR_LOG` table and its sequence, which are used to record activities performed in the system.

It also contains baseline SQL queries that help examine course capacity, student GPA information, and students who have courses without recorded scores.

### Phase 1 – Functions

**File:** `02_functions.sql`

This file contains the functions used by the registrar module. The functions convert scores into letter grades, retrieve a student's full name, calculate available seats, calculate a student's average score, and check whether a student is allowed to enroll in a course.

I learned that functions are useful when I need to calculate or return a value that can be used again in different parts of a program.

### Phase 2 – Procedures

**File:** `03_procedures.sql`

This file contains procedures that perform actions in the database. The procedures handle activity logging, score rounding, student enrollment, recording scores, and recalculating student GPA.

Unlike functions, procedures are mainly used to perform operations rather than simply return a calculated value.

### Phase 3 – Batch Processing and Reports

**File:** `04_batch_and_reports.sql`

This file contains procedures for recalculating GPA for multiple students and generating course reports. It also uses cursors to retrieve and process records from the database.

This phase helped me understand how cursors can be used when working with several database records.

### Phase 4 – Registration Day Testing

**File:** `05_registration_day_test.sql`

This file contains tests used to check whether the registrar module follows the required business rules. The tests cover successful enrollment, rejected enrollment, score validation, grade assignment, GPA recalculation, activity logging, and rollback.

The purpose of this phase is to verify that the different functions and procedures work together correctly.

## 2. Design Decisions

###  Why I Used Functions and Procedures

I used functions when I needed to return a value, such as a letter grade, student name, average score, or enrollment eligibility result.
I used procedures when I needed to perform an operation, such as enrolling a student, recording a score, or updating GPA.

### Why `fn_can_enroll` Returns `VARCHAR2` Instead of `BOOLEAN`

The `fn_can_enroll` function returns `VARCHAR2` because it needs to provide more information than simply saying whether enrollment is allowed or not.

For example, the function can return messages such as:

- `ELIGIBLE`
- `STUDENT NOT FOUND`
- `STUDENT NOT ACTIVE`
- `ALREADY ENROLLED`
- `COURSE FULL`
- `GPA TOO LOW`
- `COURSE NOT FOUND`

If I used `BOOLEAN`, the function would only return `TRUE`, `FALSE`, or `NULL`. This would not clearly explain the reason why a student was rejected.

Another reason is that in traditional Oracle SQL, a PL/SQL `BOOLEAN` return value cannot be used directly in a normal SQL `SELECT` statement. SQL expects SQL-compatible data types, while older Oracle versions supported `BOOLEAN` only in PL/SQL. Returning `VARCHAR2` makes it possible to display the result in a query, for example:

```sql
SELECT fn_can_enroll(1010, 103)
FROM dual;
```

The function can return a readable result such as `ELIGIBLE`.

If I tried to use a traditional PL/SQL `BOOLEAN` function directly in a `SELECT` statement on an Oracle version without SQL BOOLEAN support, Oracle would report a datatype-related error because that PL/SQL BOOLEAN value is not a SQL datatype in that version.

###  Why I Used `%TYPE`

I used `%TYPE` when declaring parameters and variables that refer to existing table columns. This helps a variable use the same datatype as the database column. It also makes the code easier to maintain if the column datatype changes.

### Why I Used Cursors

Cursors are used when a program needs to process query results one record at a time. In the course report procedure, cursors help retrieve course and enrollment information and process the results for reporting.

###  Why I Used Exception Handling

Exception handling helps the program deal with unexpected situations instead of stopping without a clear explanation. For example, a student might not exist, or an enrollment record might not be found. Exception handling helps deal with such situations.

## 3. Lessons Learned

This assignment helped me understand several PL/SQL concepts:

1. I learned how functions return values while procedures perform operations
2. I gained more understanding of parameters and parameter modes such as `IN` and `OUT`.
3.I learned how to use `%TYPE` when declaring variables and parameters.
4. I learned how to use cursors to process multiple records.
5. I understood how exception handling can help manage errors.
6.  I learned how to use transactions and why `COMMIT` and `ROLLBACK` should be controlled by the program that calls the procedures.

## 4. Challenges Faced

### 1: Understanding Functions and Procedures

At first, it was not easy to understand the difference between functions and procedures or when each one should be used.

**How I approached it:** I compared what each task needed to do. I understood that a function returns a value, while a procedure is used to carry out an operation. This helped me decide which type of object was appropriate for each task.

### Challenge 2: Understanding Parameters and Return Values

I needed to understand how parameters work, especially the difference between `IN` and `OUT` parameters. I also needed to understand why `fn_can_enroll` returns `VARCHAR2` instead of `BOOLEAN`.

**How I approached it:** I followed how values are passed into functions and procedures and how results are returned. I also considered how the return value would be used in a SQL query.

### Challenge 3: Working with Cursors

Cursors were challenging because they involve retrieving query results and processing records. Understanding the steps of opening, fetching from, and closing an explicit cursor required attention.

**How I approached it:** I reviewed the cursor structure and followed the steps used to retrieve records. This helped me understand how cursors are useful when generating reports from multiple records.

### Challenge 4: Applying Business Rules

Another challenge was making sure that the functions and procedures followed the registration rules. For example, a student should not be allowed to register for a full course or register for the same course twice.

**How I approached it:** I separated the conditions and used conditional statements to check each requirement. I also used test cases to examine how the system responds to different situations.

### Challenge 5: Testing and Debugging

I learned that writing the code is not enough. Each function and procedure needs to be compiled and tested to make sure it works correctly. Finding the cause of an error can take time, especially when one database object depends on another.

**How I approached it:** I worked through the implementation in phases and checked the output after executing the code. This made it easier to identify problems without changing many parts of the program at once.

## 6. Conclusion

I also understood that database programming requires testing each part carefully because functions and procedures depend on one another.
Overall, the assignment improved my understanding of how PL/SQL can be used to develop a database application that follows specific business rules.
