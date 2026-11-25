**Assignment 6 README**

**SHEJA SANDRA 29549**

it contains the following files

Assignment6/

&#x20;01\_setup\_and\_baseline.sql -- Phase 0

&#x20;02\_trg\_support\_pkg.sql -- Phase 1

&#x20;03\_validation\_triggers.sql -- Phase 2

&#x20;04\_audit\_cascade\_triggers.sql -- Phase 3

&#x20;05\_report\_pkg\_audit.sql -- Phase 4

&#x20;06\_go\_live\_test.sql -- Phase 5

&#x20;07\_trigger\_management.sql -- Phase 5

&#x20;README.md

&#x20;29549\_sheja\_sandra\_assignment6.pdf

1\)**How the .sql files were done**



The database environment I used is oracle sql developer and I had created a schema called lecturer  in a database called XEPDB1 so I connected to the lecturer schema

and the i started writing the codes for each and every question and run one question at a time i made sure i included the comments to show what each question was

I then run each code after writing it using run script and checked the output to see if it matched what i was asked.



b)RUN SCRIPT to get the output this involves selecting the whole query you want and click run script or f5 and to know where it ends look for the sign/



2\)**How the 29549\_sheja\_sandra\_assignment6.pdf report was done**



After running each sql and pl/sql code i took a screenshot of the code and output and put them in the  pdf document and few explanations  and  i included test table in Phase 5 so if you open the pdf that is what will be there.



**Questions**

a)In your README, record how many rows each query returned.

The three baseline queries returned the following results:



Baseline query                Rows returned

Grade mismatches                0

Course capacity violations      0

Student formatting problems     0



These results showed that the existing data had no issues according to the three baseline checks.



&#x20;**question 1:  explain what it means, and explain why the statement-level trigger**

**solves the problem.**

I used an AFTER STATEMENT trigger to fix this. In order to safely query ENROLLMENTS and determine whether the number of active enrollments exceeds the course capacity, it runs once the entire SQL statement has completed processing.



Because the trigger would attempt to query ENROLLMENTS while Oracle is still processing changes to the ENROLLMENTS table , verifying course capacity inside a row-level trigger on the ENROLLMENTS table would result in this issue.



**README question 3: now that the triggers enforce rules R3, R4 and R11, which checks inside**

**your Assignment 5 registrar\_pkg have become redundant? Explain whether you would remove**

**them or keep them, and why.**

I would keep the checks in registrar\_pkg

They allow the application to give users helpful feedback before attempting a database operation.



**README question 2: ALTER TRIGGER is a DDL statement. Explain what that means for any**

**uncommitted changes in your session, and why trigger management is therefore kept out of the**

**Go-Live test script.**

it is a ddl statement because it chamges definition instead of modifying the table data DDL statements automatically execute an implicit COMMIT before and after they run. This implies that any uncommitted changes made prior to executing ALTER TRIGGER might be saved permanently.

