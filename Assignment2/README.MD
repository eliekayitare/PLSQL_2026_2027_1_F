# PL/SQL Assignment – README

## 1. Approach Used

I approached the assignment by solving and testing each task separately before moving to the next one. I first used SQL queries to work with departments, employees, salaries, and courses. I then progressed to PL/SQL blocks covering variables, `DBMS_OUTPUT`, anchored data types, `%ROWTYPE`, conditional statements, `CASE` expressions, and different types of loops.

For each task, I followed this general process:

1. Identify what the question requires.
2. Select the appropriate SQL or PL/SQL technique.
3. Write the code using the existing database tables.
4. Execute the code in Oracle SQL Developer.
5. Check the output and errors.
6. Correct the code where necessary and test it again.

The completed work includes SQL aggregation, salary analysis, PL/SQL variables, employee and course processing, decision-making, loops, and a combined employee profile report. The code also compares procedural PL/SQL with a plain SQL solution for employee salary analysis.

## 2. Testing Process

I tested my code directly against the Oracle database rather than assuming that the queries would work.

I checked individual queries and PL/SQL blocks separately and used `DBMS_OUTPUT.PUT_LINE` to verify calculated values and messages. For example, the assignment tests employee information, course capacity, student age, grades, salary reports, and employee profiles through actual database records.

I also tested the Oracle environment itself. During testing, I discovered that my original Oracle 10g environment was causing problems with displaying `DBMS_OUTPUT`. I therefore migrated the database environment to Oracle 21c and tested the connection, user, service, privileges, and Data Pump import process before continuing with the assignment.

## 3. Challenges Faced

Several challenges occurred during development and testing:

* `DBMS_OUTPUT` was executing successfully but was not initially displayed in SQL Developer.
* The original database was Oracle 10g, which created compatibility issues with the newer SQL Developer environment.
* During migration to Oracle 21c, the database service changed from `XE` to `ORCL`/`ORCLPDB`.
* Creating the `LECTURER` user in the root container produced `ORA-65096`. I learned that the normal user needed to be created inside the `ORCLPDB` pluggable database.
* Data Pump initially produced authentication, TNS, and privilege errors.
* `orclpdb` was not initially defined in `tnsnames.ora`, causing `ORA-12154`.
* The `LECTURER` user initially lacked `CREATE SESSION`, which caused `ORA-01045`.
* An existing sequence named `STUDENT_SEQ` caused `ORA-00955` when I attempted to create it again.

These errors were resolved by testing each problem separately rather than changing several things at once.

## 4. Lessons Learned

The main lesson I learned is that writing SQL/PLSQL code is only part of the development process. The database environment, connection, privileges, and existing objects also affect whether the code works.

I learned to:

* Test code in small sections.
* Read Oracle error messages carefully.
* Verify the current database, service, user, and container before troubleshooting.
* Understand the difference between a SQL Developer connection name and the actual Oracle username.
* Understand the difference between the Oracle root container and a pluggable database.
* Test database connectivity before attempting Data Pump operations.
* Check whether an object already exists before creating it.
* Use actual database output to confirm that my code is producing the expected result.

Overall, the testing process helped me understand not only how to write PL/SQL, but also how to diagnose and solve problems in a real Oracle database environment.
