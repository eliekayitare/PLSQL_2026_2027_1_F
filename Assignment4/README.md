# Assignment 4

**Student:** Munyurangabo Manzi Sonny
**ID:** 20251SEN186
**Course:** INSY 8311 – Database Development with PL/SQL
**Branch:** 20251SEN186\_munyurangabo\_manzi\_sonny\_assignment4

## 

## 1\. How the module is organised



|File|Phase|Tests|Contents|
|-|-|-|-|
|01\_setup\_and\_baseline.sql|0|Completed|REGISTRAR\_LOG table, REGISTRAR\_LOG\_SEQ, three baseline queries|
|02\_functions.sql|1|Compiled|fn\_letter\_grade, fn\_student\_name, fn\_seats\_left, fn\_student\_average, fn\_can\_enroll|
|03\_procedures.sql|2|Rollback complete|pr\_log\_action, pr\_round\_score, pr\_enroll\_student, pr\_record\_score, pr\_recalculate\_gpa|
|04\_batch\_and\_reports.sql|3|Rollback complete|pr\_recalculate\_all\_gpas (cursor FOR loop), pr\_course\_report (explicit cursors)|
|05\_registration\_day\_test.sql|4|Tested|Registration Day test: seven requests, scores, GPA, report, verification, rollback|

The scripts run in number order. Each one is self-contained: it creates its objects with CREATE OR REPLACE and ends its test blocks with ROLLBACK where the brief requires it.



## 

## 2\. Design decisions



**Standalone objects.** The brief forbids packages, so every function and procedure is standalone. Assignment 5 will move them into a package.

**One place for the rules.** fn\_can\_enroll checks R1 to R4 in the order the brief gives and returns the first failure. pr\_enroll\_student calls it and does not repeat its logic. Each rule therefore lives in one place.

**Why fn\_can\_enroll returns VARCHAR2 instead of BOOLEAN.** A BOOLEAN can only say yes or no. The Registrar also needs the reason for a rejection, and both the message and the log use it. PL/SQL's BOOLEAN type has no SQL equivalent, so a BOOLEAN function cannot be called inside a SELECT. \[Add the exact error you got when you tested this yourself.]

**Read-only functions.** The five functions contain no INSERT, UPDATE, DELETE, COMMIT or ROLLBACK (R9). That lets them be called from SQL statements safely.

**Rounding before grading.** pr\_round\_score runs before fn\_letter\_grade, so the rules are applied in the order R5 then R6. For example, a score of 89.8 rounds to 90.0 and receives an A.

**GPA.** fn\_student\_average returns the average of the graded scores to two decimal places. pr\_recalculate\_gpa divides that by 25, rounds to two decimals, caps the result at 4.00 and updates STUDENTS only when the value changes. A student with no graded course keeps the current GPA.

**Detecting a missing enrollment.** pr\_record\_score checks the score range first. For the enrollment ID it uses SQL%ROWCOUNT after the UPDATE, so an ID that does not exist is rejected without a separate query.

**Named and positional notation.** pr\_recalculate\_all\_gpas is called with named OUT parameters in its default call. Its first positional parameter is the IN parameter with a default. Passing two positional arguments would put the output variable into the input parameter.

**Repeatable tests.** The test blocks in files 03, 04 and 05 end with ROLLBACK, so every run starts from the same data.

## 

## 5\. Test results



I ran the Registration Day script with Autocommit off. Everything worked as expected. One student enrolled successfully, the six bad requests were rejected with the right reasons, the two scores were saved (87.3 became 87.5 B, 91.2 became 91 A), and the two GPAs updated correctly (3.80 → 3.57 and 2.80 → 3.05). After ROLLBACK there were still 75 enrollments and the test log rows were gone.The only differences from the short expected table are the wording. The procedures print the full sentences the brief requires (for example “Enrolled: \[name] in \[course]” instead of just “Enrolled”, and “Rejected: score must be between 0 and 100” instead of “Rejected, score unchanged”). The decisions themselves match.

## 

## 6\. Lessons learned



Putting the rules inside procedures is safer than writing INSERT/UPDATE by hand. fn\_can\_enroll stops at the first failed rule, so the message is always the real reason. Capacity, rounding and letter grades each live in one place, which avoids inconsistencies. Returning text instead of BOOLEAN lets the reason be stored in the log and also lets the function be called from SQL. Nothing inside the procedures commits or rolls back — the calling script owns the transaction. That is why the batch GPA run and the full Registration Day test can both finish with the original data intact.

## 

## 7\. Challenges faced



The class repo has no branch called main, so git checkout main failed. I had to run git branch -a and create my branch from the real default branch. The brief never lists the column names, so I had to DESCRIBE the tables first. Autocommit is dangerous — if it is on, ROLLBACK does nothing and the later GPA tests break. I also had to use F5 (Run Script) instead of running single statements, otherwise later objects stayed invalid.

## 

## 8\. How to run

1. Connect to XEPDB1 as the lecturer user.
2. Turn autocommit OFF in SQL Developer.
3. Run 01, 02, 03, 04 and 05 in that order with Run Script (F5).
4. Before running 05, confirm the enrollment count is 75.


