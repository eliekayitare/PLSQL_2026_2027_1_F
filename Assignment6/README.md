

**README**  
---

*This document Readme.md was made specifically for Assignment5, contains 4 sections that explains: 1\. Trigger Flow, 2\. Challenges, 3\. Lesson, 4\. Readme Question.* 

---

**Trigger flow for an INSERT on ENROLLMENTS**  
---

the flow is:

1. Before statement: *trg\_enrollments\_maintenance* checks whether maintenance mode blocks enrollment DML. It runs once for the statement, even if the statement affects no rows.  
     
2. Before each inserted row: *trg\_enrollments\_before\_insert* supplies missing date/status values and enforces the Active-student and advanced-course GPA rules. trg\_enrollments\_score validates/rounds a score and derives the grade.  
     
   Both are BEFORE EACH ROW triggers. The SQL does not specify their relative firing order, so it should not be assumed from their creation order.  
     
3. After each row: *trg\_enrollments\_audit* records the row change. Its :NEW values reflect changes made by the before-row triggers.  
     
4. After the statement: *trg\_enrollments\_capacity* checks the resulting enrollment counts and rejects over-capacity data.

The capacity check is statement-level because it queries ENROLLMENTS. Querying that table from a row-level trigger while it is being changed can raise ORA-04091, the mutating-table error. The statement-level trigger can inspect the completed statement’s results. The audit trigger is row-level so it can record each change and its old/new values; the maintenance check is statement-level because it applies to the whole DML statement. The student-status cascade and course-protection triggers concern different events, so they do not participate in this insert flow.

---

**Challenge**  
---

Merging my scattered workflows into a single system did come with a few expected hurdles. Moving pieces around temporarily disrupted other parts of my setup that quietly depended on the old layout, especially when items were removed out of order, similar commands got mixed up, or old shortcuts were blocked. I also dealt with leftover data from earlier runs spilling into new tests, making normal results look like fresh errors. In the end, centralizing everything paid off by reducing mistakes, as long as I clearly document how things connect and keep track of every change to my rules and test examples.

---

**Lesson**  
---

Defining shared names and rules clearly up front ensures I always have a dependable way to connect to the system. Meanwhile, keeping the inner mechanics hidden lets me fix bugs, adjust formulas, or boost speed anytime I need without breaking anything or rebuilding my other workflows, as long as the main rules stay consistent.

---

**README Questions**  
---

**Why *reg\_constants\_pkg* has no body? And what changes if tuition changes?**  
---

*02\_reg\_constants\_pkg.sql* defines only public constants, each declared and initialized in the package specification. There are no procedures, functions, or other executable implementation details that require a body.

The tuition rate is *c\_tuition\_per\_credit* in that specification. Changing it next year means recompiling the specification. Compiled code that depends on the changed package specification may be invalidated and need recompilation. In these scripts, the tuition calculation is in *03\_reg\_util\_pkg.sql*, and the tuition report reads the rate directly in *05\_report\_pkg.sql*. *04\_registrar\_pkg.sql* also depends on the constants package. Recompile invalidated dependents; the package-management script compiles the package set in dependency order.

**Package initialization and session behavior**  
---

The initialization section in *04\_registrar\_pkg.sql* runs the first time that session uses the package. It initializes its counters to zero. Later calls in that same session use the same in-memory package state; another database session has its own state and initializes separately.

*06\_integration\_test.sql* demonstrates same-session behavior: after the A1 enrollment and a ROLLBACK, the summary still shows the A1 counter value. The script does not show an actual second-session run; a new session is expected to start with its own zeroed counters.

**Counters after ROLLBACK**  
---

A ROLLBACK undoes transactional table changes, such as the enrollment and log row, but it does not undo package variables held in session memory. So after A1’s rollback, its counter remains 1 enrollment saved. After the later code-based tests and their rollback, the counters remain 1 enrollment saved and 1 rejected. reset\_session explicitly zeros those counters; it is separate from transaction rollback.

**Changing a package body versus its specification**  
---

Callers compile against a package’s public specification. A body-only change leaves that interface unchanged, so callers do not need recompilation just because the implementation changed. A specification change can alter declarations or public values that dependents compile against, so Oracle may invalidate dependent objects. The package body itself still needs compiling after its implementation is changed.