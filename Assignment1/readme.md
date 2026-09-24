### Name:Mucyo Peace
### ID:29613
### Branch Name: 29613_mucyo_peace_assignment1

- Oracle Database XE (XEPDB1) installed and running
- SQL*Plus, SQL Developer, or another Oracle SQL client
- The lecturer schema already set up with STUDENTS, COURSES,
  ENROLLMENTS, EMPLOYEES, and DEPARTMENTS tables, populated per
  the course install/config guide (50 students, 15 courses, ~90
  enrollments, 40 employees, 6 departments)

 Steps to Run

1. Connect to the database as the lecturer user against the
   XEPDB1 pluggable database:
   
   sqlplus lecturer/<password>@localhost:1521/XEPDB1
   
   (or open the same connection in SQL Developer)

2. Confirm the schema is present before running anything:
   sql
   SELECT table_name FROM user_tables;
   
   You should see STUDENTS, COURSES, ENROLLMENTS, EMPLOYEES,
   DEPARTMENTS.

3. Open the .sql file in your client (or @path/to/file.sql
   from SQL*Plus).

4. Run queries section by section not all at once the first
   time — each section (A–F) is independent, so you can execute one
   block, review its output, then move to the next. This makes it
   easier to catch an error in one query without losing track of
   which one failed.

5. For Section E (DDL/DML) 
   - Run E1 (ALTER TABLE) once — running it twice will error
     since the column will already exist.
   - For E3, run the SELECT first and check the returned rows
     look correct *before* running the DELETE.
   - E4 uses CREATE OR REPLACE VIEW, so it's safe to re-run.

6. Verify results after running each query by checking row
   counts and spot-checking values against what you'd expect from
   the known data volumes (e.g. B5's GPA range should fall within
   whatever bounds your STUDENTS data uses).

7. *Roll back if needed.* If you're testing E2/E3 repeatedly
   and want to reset your data, either restore from a backup of the
   schema or wrap your testing in a transaction and ROLLBACK;
   instead of COMMIT; until you're satisfied with the result.
Notes

- All queries are plain SQL — no PL/SQL blocks, loops, or cursors.
- Comments above each query in the .sql file explain the intent
  and technique used (join, subquery, aggregation, etc.) per the
  assignment's commenting requirement.
