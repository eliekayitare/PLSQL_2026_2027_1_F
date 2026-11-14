# **README**

---

*This document contains 7 sections that explains: 1\. Objects and what each one does, 2\. Which object calls which, 3\. Why the order of creation matters, 4\. How missing data is handled, 5\. How logging works, 6\. Other questions, and 7\. Whats for the future*

---

## **1\. Objects and what each one does**

---

**Functions**

### None of the functions change data, so all of them can be called from a SELECT.

* **fn\_letter\_grade** takes p\_score IN NUMBER and returns a VARCHAR2. It converts a score to a letter grade (A to F). Rule: R6.  
* **fn\_student\_name** takes p\_student\_id IN students.student\_id%TYPE and returns a VARCHAR2. Given a student ID, it gives back the student's name.  
* **fn\_seats\_left** takes p\_course\_id IN courses.course\_id%TYPE and returns a NUMBER. It subtracts the number of Active enrollments from max\_students, which gives the remaining seats. Rule: R3.  
* **fn\_student\_average** takes p\_student\_id IN students.student\_id%TYPE and returns a NUMBER. It gives the average of the student's graded scores, rounded to 2 decimal places, or NULL when nothing is graded. Rule: R7.  
* **fn\_can\_enroll** takes p\_student\_id and p\_course\_id, both IN, and returns a VARCHAR2. It checks the student and the course against the enrollment rules and returns 'OK', or the reason for the first rule that fails. Rules: R1 to R4.

### **Procedures**

* **pr\_log\_action** takes p\_action and p\_student\_id as IN parameters, and p\_course\_id and p\_details as IN parameters with DEFAULT NULL. It inserts one row into REGISTRAR\_LOG. Rule: R8.  
* **pr\_round\_score** takes p\_score IN OUT NUMBER. It rounds the score to the nearest 0.5 and puts the result back in the same parameter. Rule: R5.  
* **pr\_enroll\_student** takes p\_student\_id and p\_course\_id as IN parameters, and p\_message OUT VARCHAR2. It either inserts the enrollment or rejects it, and it writes to the log in both cases. Rules: R1 to R4 and R8.  
* **pr\_record\_score** takes p\_enrollment\_id and p\_score as IN parameters, and p\_message as OUT. It validates the score, rounds it, and stores the score and the grade. Rules: R5, R6 and R8.  
* **pr\_recalculate\_gpa** takes p\_student\_id as IN, and p\_old\_gpa and p\_new\_gpa as OUT. It applies R7 to one student. Rules: R7 and R8.  
* **pr\_recalculate\_all\_gpas** takes p\_min\_graded IN with DEFAULT 1, and p\_changed and p\_unchanged as OUT. It applies R7 to all Active students in one batch. Rules: R7 and R8.  
* **pr\_course\_report** takes p\_department IN VARCHAR2 with DEFAULT NULL. It prints a report of capacity and grades. Rules: R3 and R6.

---

## **2\. Which object calls which**

* fn\_can\_enroll calls fn\_seats\_left.  
* pr\_log\_action uses the sequence REGISTRAR\_LOG\_SEQ.  
* pr\_enroll\_student calls fn\_can\_enroll, fn\_student\_name and pr\_log\_action.  
* pr\_record\_score calls pr\_round\_score, fn\_letter\_grade and pr\_log\_action.  
* pr\_recalculate\_gpa calls fn\_student\_average and pr\_log\_action.  
* pr\_recalculate\_all\_gpas calls pr\_recalculate\_gpa.  
* pr\_course\_report calls fn\_seats\_left and fn\_letter\_grade.

## ---

**3\. Why the order of creation matters**

PL/SQL looks for every object that a program calls at the moment the program is compiled. If fn\_can\_enroll is created before fn\_seats\_left, it fails with PLS-00201 and is created INVALID, so it cannot be used. This is why the order is fixed:

* fn\_seats\_left before fn\_can\_enroll.  
* pr\_round\_score and fn\_letter\_grade before pr\_record\_score.  
* pr\_log\_action before every procedure that writes to the log.  
* pr\_recalculate\_gpa before pr\_recalculate\_all\_gpas.

## ---

**4\. How missing data is handled**

fn\_seats\_left returns NULL, not 0, when the course does not exist. A 0 would mean the course is full, which is a different fact. For the same reason, fn\_can\_enroll checks that the course exists before asking for its seats, so the NULL never reaches the R3 test.

fn\_student\_average needs no handler. AVG over zero graded rows already returns NULL.

pr\_recalculate\_gpa sets both OUT parameters on every path. When the student has no graded course, it returns the current GPA twice and writes nothing.

In pr\_course\_report, NULLIF(graded, 0\) prevents a division by zero, and NVL(instructor, '(none)') keeps the column aligned when a course has no instructor.

## ---

**5\. How logging works**

**One place to write.** Every event goes through pr\_log\_action. It is the only place that inserts into REGISTRAR\_LOG, and the other procedures give it only the five allowed action values, so the CHECK constraint is never violated.

**User and time.** logged\_by and logged\_at come from the column defaults, not from parameters. The database supplies USER and SYSDATE by itself, so no caller can forget them or send a wrong value.

**Reading the old values first.** pr\_record\_score reads the old values before the update, because after the update the old score is gone, and the log needs both the old and the new score. This SELECT ... INTO can find no row, so NO\_DATA\_FOUND is handled there. After the update, SQL%ROWCOUNT is the check for an enrollment that does not exist, as the task requires.

**Enrollment date.** The enrollment uses TRUNC(SYSDATE). The column holds dates, not timestamps, and the exact time of the event is already recorded in logged\_at.

**GPA changes only.** The GPA is logged only when it really changes. If a recalculation gives the same rounded value, nothing is written, so a GPA\_UPDATE row always means that a change happened. The comparison uses NVL(old, \-1), so a NULL old GPA counts as a change.

## ---

**6\. Other questions**

**Why does pr\_enroll\_student take no score?** Enrolling and grading are two separate events in the registrar's office. A student can enroll before any score exists, so the score and grade stay empty at enrollment and are filled in later by pr\_record\_score.

**What happens on a second identical enrollment?** Rule R2 rejects it and the attempt is logged as ENROLL\_REJECTED. Nothing is inserted.

## ---

**7\. For the future**

Some cases are outside the scope of this assignment, and I would like to look at them later. For example: what happens if two students try to enroll in the last seat at the same time?

