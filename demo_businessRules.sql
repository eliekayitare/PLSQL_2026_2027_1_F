-- =====================================================================
-- ARMS - break each business rule once, then do it the right way
-- Run after verify_load.sql (rule R3 uses the dataset's 4-credit courses),
-- on a fresh run of the scripts: update.sql and delete.sql change the
-- sample grades this demo relies on, so do not run them before it.
--
-- Users: 2 = registrar.ange, 3 = grace.mukamana (instructor 1),
--        5 = linda.uwera (instructor 3), 6 = alice.johnson (student 1)
-- Students: 1 Alice, 2 Bob, 3 Charlie (Graduated), 4 Diana, 5 Ethan (Inactive)
-- Courses: 1 DBMS, 2 Data Structures, 3 AI (needs 2), 4 Operating Systems,
--          5 Networks (needs 4), 101-107 dataset modules (4 credits each)
-- =====================================================================
SET SERVEROUTPUT ON

-- ---------------- Enrollment (registrar = user 2) --------------------
-- R1: Ethan is Inactive                                   -> ORA-20401
EXEC pkg_academic.enroll(2, 5, 2, 'Spring 2027');

-- R4: Fall 2026 enrollment closed 14 days after it began  -> ORA-20404
EXEC pkg_academic.enroll(2, 4, 2, 'Fall 2026');

-- R5: Bob already passed DBMS (B in Fall 2024)            -> ORA-20405
EXEC pkg_academic.enroll(2, 2, 1, 'Spring 2027');

-- R2: Diana has not passed Data Structures, needed for AI -> ORA-20402
EXEC pkg_academic.enroll(2, 4, 3, 'Spring 2027');

-- Correct: Bob passed Data Structures, so he can take AI
EXEC pkg_academic.enroll(2, 2, 3, 'Spring 2027');
-- R5 again: the same enrollment twice                     -> ORA-20405
EXEC pkg_academic.enroll(2, 2, 3, 'Spring 2027');

-- R3: Diana fills up Spring 2027 (limit 18 credits).
--     Data Structures 4, Networks 3 (she passed OS), modules 101 and 102
--     4 each = 15 credits; module 103 would make 19  -> ORA-20403
EXEC pkg_academic.enroll(2, 4, 2,   'Spring 2027');
EXEC pkg_academic.enroll(2, 4, 5,   'Spring 2027');
EXEC pkg_academic.enroll(2, 4, 101, 'Spring 2027');
EXEC pkg_academic.enroll(2, 4, 102, 'Spring 2027');
EXEC pkg_academic.enroll(2, 4, 103, 'Spring 2027');

-- A student enrolls themselves; not someone else          -> ORA-20409
EXEC pkg_academic.enroll(6, 1, 2, 'Spring 2027');
EXEC pkg_academic.enroll(6, 2, 4, 'Spring 2027');

-- ---------------- Grading (instructor Grace = user 3) ----------------
-- R7: no grade E                                          -> ORA-20408
EXEC pkg_academic.submit_grade(3, 4, 1, 'Fall 2026', 'E');
-- R6: Linda does not teach DBMS in Fall 2026              -> ORA-20407
EXEC pkg_academic.submit_grade(5, 4, 1, 'Fall 2026', 'A');
-- R6: Charlie is not enrolled in DBMS for Fall 2026       -> ORA-20406
EXEC pkg_academic.submit_grade(3, 3, 1, 'Fall 2026', 'A');
-- R6: Spring 2027 has not started yet                     -> ORA-20413
EXEC pkg_academic.submit_grade(3, 2, 3, 'Spring 2027', 'A');
-- Correct: Grace grades Diana in her running course, then corrects it
EXEC pkg_academic.submit_grade(3, 4, 1, 'Fall 2026', 'B', 'Good project');
EXEC pkg_academic.submit_grade(3, 4, 1, 'Fall 2026', 'A', 'Re-marked final exam');

-- ---------------- Grade change after the term (rule R8) --------------
-- Fall 2024 has ended: changing Bob's B becomes a request
EXEC pkg_academic.submit_grade(3, 2, 1, 'Fall 2024', 'A', 'Missed marks found on the final project');
-- Asking again while it waits                             -> ORA-20410
EXEC pkg_academic.submit_grade(3, 2, 1, 'Fall 2024', 'A');
-- Grace cannot approve her own request (role)             -> ORA-20002
EXEC pkg_academic.list_pending_changes(3);
-- The registrar sees it; rejecting needs a reason         -> ORA-20411
EXEC pkg_academic.list_pending_changes(2);
EXEC pkg_academic.reject_grade_change(2, 1, NULL);
-- Correct: the registrar approves; Bob's grade is now A
EXEC pkg_academic.approve_grade_change(2, 1, 'Checked against the marked project');

SELECT request_id, old_grade, new_grade, status, decided_by, decision_note
FROM   Grade_Change_Requests ORDER BY request_id;
SELECT student_id, course_id, term, TRIM(grade) AS grade
FROM   Grades WHERE student_id = 2 AND course_id = 1;

-- End of the demo: forget the logged-in user, so later direct SQL is
-- recorded in AUDIT_LOG as (direct SQL) and not under a demo user
EXEC pkg_security.log_out;
