 Assignment 6: PL/SQL Triggers

Name: Karinijabo Lynda
Student ID: 20251IMA041

 What this assignment is about

This assignment uses triggers to protect the data in a student registration system. The triggers check new data and changes, record what happens to enrollments, and block actions that break the rules.

 Approach

The work was done in phases, with one file for each step.

The first step was to prepare the database. An audit table and its sequence were created, so that changes to enrollments could be recorded. The setup script also has checks for wrong grades, courses over capacity and badly formatted names or emails.

Next, a support package was created. It keeps the error codes and messages in one place and controls maintenance mode. It was tested before the triggers used it.

The validation triggers came after that. They check student details, prepare and check new enrollments, check scores and their grades, and protect courses.

Another group of triggers records every change to enrollments in the audit table, drops a student's active enrollments when the student is no longer active, stops courses from going over capacity and blocks changes during maintenance.

The report package prints transcripts, course reports and an audit report.

A Go-Live test then checked the rules together and undid all its changes at the end. The last step was trigger management, which includes turning the audit trigger off and on again and running the mutating table experiment.

The mutating table experiment

A temporary trigger that runs once for each row was created to count active enrollments in the enrollment table. Then two students were added to a course in a single action.

Oracle stopped the action with error ORA-04091, which says that the enrollment table is mutating. This means the table was still being changed, so a trigger working row by row was not allowed to read it.

A trigger that runs once for the whole action solves this. The capacity trigger waits until all the rows have been added or updated, and only then counts them. If a course has too many students, the whole action is undone. The temporary trigger was removed after the experiment.

 Results

The support package and all the triggers shown compiled with no errors.

The transcript for Alice Johnson showed four courses, 14 credits, a GPA of 3.80 and tuition of RWF 2,100,000. The course reports showed the seats left and the grades in each course.

All the Go-Live checks from G1 to G18 passed. Messy student details were cleaned, invalid actions were refused, and a score was saved as 87.5 with grade B. The audit recorded 1 insert, 68 updates and no deletes. After the changes were undone, there were 70 enrollments, 50 students and no audit rows, and the final check passed.

 Challenges

The mutating table error.** A row-by-row trigger could not count the rows in its own table, so the capacity rule needed a trigger that runs once for the whole action.

Removing a trigger twice.** After the temporary trigger had been removed, trying to remove it again gave an error saying it does not exist.

Many rules working together.** One action can start several triggers. For example, changing a student's status also changes enrollments, which are then recorded in the audit.

Testing without changing the data.** The test had to try real changes and then undo them, and the data had to be compared afterwards.

 Lessons learned

Triggers can enforce rules automatically, whoever makes the change.

A trigger that runs row by row should not read the table it is working on.

An audit table shows what changed, who changed it and when.

Keeping error codes in one package makes messages clear and consistent.

Some errors are expected and show how the database behaves.

Good testing checks both allowed and refused actions, and then confirms that the data was restored.