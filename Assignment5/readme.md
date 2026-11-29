# Assignment 5: Registrar Module 2.0 (Packages)

Course: INSY 8311 Database Development with PL/SQL
Student: Nsabimana Gervais, ID 29193
Branch: 29193_Nsabimana_Gervais_assignment5

In this assignment I rebuilt the Registrar module from Assignment 4 as four packages. 
I tested them together inside one transaction and then removed the old standalone functions and procedures. Everything below describes what I did and what I saw in my own database (the RECTURER connection in SQL Developer).

## 1. What is in this folder

The folder has seven SQL scripts, this README and the PDF report. 
Script 01 is Phase 0: it makes sure REGISTRAR_LOG and REGISTRAR_LOG_SEQ exist and then runs the three baseline queries. 
Script 02 is Phase 1 and creates reg_constants_pkg, which has only a specification. 
Script 03 is Phase 2 and creates reg_util_pkg with the shared functions. 
Script 04 is Phase 3 and creates registrar_pkg for enrollment, scores, GPA and the session state. 
Script 05 is Phase 4 and creates report_pkg for tuition, the transcript and the course report. 
Script 06 is the integration test of Phase 5, run in one transaction and ended with a ROLLBACK. 
Script 07 is the package management script of Phase 5. The PDF report is named after my branch.

## 2. How the four packages depend on each other

reg_constants_pkg is at the bottom and depends on nothing, because it only holds constants. 
reg_util_pkg sits on top of it and uses the constants for the grade limits, the rounding step and the Active status. 
registrar_pkg and report_pkg sit at the top, and both of them use reg_constants_pkg and reg_util_pkg. They do not use each other.

I checked this with USER_DEPENDENCIES in script 07. 
The bodies of REGISTRAR_PKG, REG_UTIL_PKG and REPORT_PKG all depend on REG_CONSTANTS_PKG, and the bodies of REGISTRAR_PKG and REPORT_PKG also depend on REG_UTIL_PKG. Because of this order, the scripts have to be run as 02, 03, 04 and 05.

## 3. Public and private elements, and why

I only put in a specification what other programs need. Everything else stays private in the body.

**reg_constants_pkg.** All 21 constants are public, because the other packages must be able to read them. 
They are the four grade limits, the pass mark, the score range and the rounding step, the GPA divisor, maximum and number of decimals, the minimum GPA and the level for advanced courses, the tuition per credit, the two status values and the five log action names. 
Three of them go a little beyond the list in the brief. I added c_gpa_decimals (2) and c_advanced_level ('5') so that I never have to type 2 or '5' inside a package, as the ground rules ask. 
c_pass_mark is defined as c_grade_d_min because the brief asks for a pass mark, but no routine in my module checks pass or fail yet, so for now it is defined and not used.

**reg_util_pkg.** All seven functions are public: letter_grade, round_score, student_name (two versions), seats_left (two versions) and format_rwf. 
registrar_pkg and report_pkg both call them, and they can be used in a SELECT because none of them changes data. 
This package has no private elements.

**registrar_pkg.** Six routines are public: enroll_student (two versions), record_score, recalculate_gpa, print_session_summary and reset_session. The private elements are the following.

 The five counters g_enrolled, g_rejected, g_scores_saved, g_scores_rejected and g_gpa_updates are private because only the package's own routines should change them. 
Outside code can read them through print_session_summary and set them to zero with reset_session.
 g_start_time is set once in the initialization section and is only read by print_session_summary.
 g_semester is set once in the initialization section from COURSES and is only used in the enrollment message.
 c_ok is the text 'OK' that can_enroll returns when every rule passes. 
 It is only an agreement between can_enroll and enroll_student, so it is not part of the rules table.
 can_enroll returns 'OK' or the first failing rule. 
 It is private because callers should use enroll_student, which also logs and counts the result, and calling can_enroll directly would skip both. Test P14 proves that it cannot be called from outside.
log_action is the only place that writes to REGISTRAR_LOG. 
Keeping it private means every log row is written by the package itself and in the same format.
 fmt_num is a small helper that shows a number as 87.5 or 91 without extra zeros in the log messages. 
 Nobody else needs it.

**report_pkg.** All four routines are public: tuition_for_credits, tuition_for_student, student_transcript and course_report. 
The package has no private elements. The cursors, counters and variables inside student_transcript and course_report are local to those procedures.

## 4. How I tested each phase

For Phase 0 I ran the setup script and kept the output of the three queries, because I compared them with my packages later. 
For Phase 1 I compiled the specification, checked that it is VALID in USER_OBJECTS and printed some constants from a PL/SQL block. 
For Phase 2 I ran one SELECT that calls every function for students 1001 to 1003, and a second query with edge cases such as a NULL score, an unknown student, an untidy name, an unknown course and the money format.

For Phase 3 I compiled the package and ran a small test block inside a transaction that I rolled back, which left 75 enrollments and 0 log rows. I also ran the three-session observation for README question 2. 
For Phase 4 I compared tuition_for_student with the Phase 0 baseline for students 1001 to 1010, and all ten rows matched. 
I printed the transcripts of students 1001, 1010 and 9999. 
I also compared course_report('Computer Science') with the Phase 0 grade distribution, and all ten courses agree. 
For Phase 5 I ran the integration test and the package management script and took a screenshot of every output for the PDF.

## 5. Integration test results

The full test table with screenshots is in the PDF report. 
P1 enrolled student 1010 in CS202 and printed "Enrolled: Jack Anderson in CS202 (Fall 2024)". 
P2 to P6 were all rejected with the expected messages: ALREADY ENROLLED, GPA TOO LOW, STUDENT NOT ACTIVE, COURSE FULL and COURSE NOT FOUND. 
P8 saved the score 87.3 as "87.5 (B)". 
P9 rejected the score 105 and the score of enrollment 5 stayed 80 before and after. 
P10 changed the GPA of student 1010 from 2.80 to 3.05. 
P12 printed the counters 1, 5, 1, 1 and 1, as expected, and P13 showed all counters at 0 after reset_session. 
P14 gave a compilation error when I called registrar_pkg.can_enroll(1010, 103) from outside the package: "PLS-00302: component 'CAN_ENROLL' must be declared", followed by "PL/SQL: Statement ignored". 
This proves that can_enroll is private. I then commented the call out in script 06. 
P15 showed 75 enrollments and 0 log rows after the ROLLBACK.

Two results are different from the expected values in the brief, and in both cases the difference comes from my data and not from the code. For P7, both seats_left calls returned 15 and not 14. 
Before the test, CS202 had 9 enrollments in 25 seats, so 16 seats were free, and P1 enrolls one more student, which leaves 15. 
To get 14, the course would need one more enrollment than my data has. 
For P11, tuition_for_student(1001) returned RWF 1,650,000 and not RWF 2,100,000. 
Student 1001 has three Active courses worth 11 credits, so 11 x 150,000 = 1,650,000, which is also what my Phase 0 baseline shows. 
The RWF 2,100,000 in the brief equals 14 credits, which is the tuition of student 1002 in my baseline. 
I followed rule R10 and did not change any data. 
The value for student 1010 matches the brief (RWF 1,500,000), because P1 adds 3 credits to the 7 he already had.

## 6. Answers to the README questions

## Question 1: Why has reg_constants_pkg no body, and what must be recompiled if the tuition rate changes?

A package body is only needed when the package contains something that has code in it, such as a procedure, a function or an initialization section. 
reg_constants_pkg only holds constants, and a constant is completely defined in the specification, with its name, its type and its value. So there is nothing for a body to hold, and Oracle accepts a specification on its own. 
If the tuition rate changes next year, I change the value of c_tuition_per_credit in the specification and recompile that specification. Because the value lives in the specification, the objects that depend on it become invalid and have to be recompiled too. 
In my database USER_DEPENDENCIES shows that these are the bodies of registrar_pkg, reg_util_pkg and report_pkg, and the one that really uses the rate is report_pkg. 
The plain SQL baseline in script 01 also has 150000 typed in it, so that query would have to be edited by hand, because a SQL statement cannot read a package constant directly.

## Question 2: When does the initialization section run?

The initialization section is the BEGIN ... END registrar_pkg block at the bottom of the package body. 
It does not run when the package is compiled. It runs once per session, the first time that session uses anything from the package. 
In my package it records the start time with SYSTIMESTAMP, reads the current semester from COURSES into g_semester, and prints "registrar_pkg loaded for semester". 
After that the package stays in memory for the rest of the session, so the block does not run again.

To check this I called registrar_pkg.print_session_summary three times. 
In the first run, in a new worksheet and therefore a new session, the message "registrar_pkg loaded for Fall 2024" appeared before the summary, all counters were 0 and the session start time was 25-NOV-2026 11:28:40. 
In the second run, in the same session about two minutes later, there was no message and the start time was still 11:28:40, because the package was already in memory.
In the third run, in another new worksheet and therefore a new session, the message appeared again, the start time was 11:36:14, about seven and a half minutes after the first one, and the counters were back at 0. 
This happens because package variables belong to the session, so every session has its own copy of the package state and runs the initialization once. 
SYSTIMESTAMP shows the database server time, which is UTC, and Kigali is two hours ahead, so the printed times are two hours behind my computer clock.

## Question 3: What happened to the counters after the ROLLBACK?

After the ROLLBACK I ran print_session_summary again before calling reset_session, and the counters did not go back. They still showed Enrolled 1, Rejected 5, Scores saved 1, Scores rejected 1 and GPA updates 1, the same as before the rollback. 
The reason is that these counters are private package variables, which live in the memory of my session and not in a table. 
ROLLBACK only undoes changes to database data, and I proved that with SQL: ENROLLMENTS was back to 75 rows, REGISTRAR_LOG had 0 rows, student 1049 was Active again and course 115 had its 35 seats back. 
Package variables are not part of the transaction, so Oracle had nothing to roll back for them. 
They only returned to 0 when I called reset_session (P13). 
This means the summary shows what the session attempted, not what is still stored, so only the tables can be trusted for the real data.

## Question 4: Why does a body change not force callers to recompile, but a specification change can?

A package specification is the public contract of the package: it lists the routine names, their parameters and datatypes, and the public constants. 
When another object calls registrar_pkg, Oracle records its dependency on that specification, not on the code inside the body. 
So when I change only the body, for example to fix a bug, the contract stays exactly the same and the callers are still correct. 
Oracle therefore leaves them VALID, and they do not need to be recompiled. 
In script 07 I ran ALTER PACKAGE registrar_pkg COMPILE BODY, and both REGISTRAR_PKG rows were still VALID afterwards. 
A specification change is different, because it changes the contract itself, such as a renamed routine, a different parameter or datatype, or a changed constant in reg_constants_pkg.
 Oracle then marks every dependent object INVALID, and each one must be recompiled before it can run. 
 That recompilation can also fail, for example with PLS-00302, if a caller still uses a routine that no longer exists.

## 7. Lessons I learned

The specification is the contract and the body is the implementation, so keeping the logic in the bodies lets me fix a routine without disturbing the packages that call it. 
Package state belongs to the session and is not part of the transaction, and I saw this twice, with the initialization message and with the counters after the ROLLBACK. 
Putting every fixed value in reg_constants_pkg means a rule change is made in one place, but a package constant can be used in PL/SQL and not directly in a plain SELECT, which is why my SELECT checks show 150000 as a plain number. 
Overloading only works when the parameter lists differ in number, order or datatype family, so two versions that both take a single NUMBER could not be told apart. 
I also learned to check the data before trusting the expected results in a table, because two of my results (P7 and P11) were different from the brief and the reason was in the data. 
Finally, testing inside one transaction and ending with a ROLLBACK lets me test everything without leaving anything behind in the tables.

## 8. Challenges I faced

My first compile of registrar_pkg failed with PLS-00103 at the end of the file, because only part of the body had been pasted, and pasting the complete file fixed it. 
Some comment lines lost their -- when pasted into SQL Developer, which gave "Unknown Command" and ORA-00928, and I fixed it by running clean blocks with nothing selected. 
The function columns printed 4000 characters wide in the Script Output, which I fixed with SET LINESIZE and COLUMN FORMAT. 
My Phase 0 query showed 17 functions and procedures, but only 12 of them belonged to Assignment 4, so I dropped those 12 by name and kept the other five, which are not related to this assignment.

When I ran script 07 a second time, the twelve DROP statements gave ORA-04043 because the objects were already gone, so I changed the drop step to only drop the objects that still exist, and now it can be run again without errors. 
Two of the expected results in the brief did not match my data (P7 and P11, explained in section 5). 
The session start time printed by the package is in UTC, two hours behind my local time. Finally, README question 3 asks for the summary after the ROLLBACK and before reset_session, so in my script P13 and P14 run after the ROLLBACK. Neither of them changes data, so the test is the same.
