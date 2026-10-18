-------------- Section A: Recap of Previous Chapters----------

-- ===========================================
-- TASK A1: Top Students by Average Score (plain SQL)
-- Student: Nyange Arnold | ID: 23094
-- Student: Aisha Niyodusaba | ID: 29557
-- ===========================================
-- JOIN: links each student to their enrollments so we can work only with
-- graded rows.
-- WHERE: keeps only enrollments that have a score (score IS NOT NULL).
-- COUNT: counts how many graded courses each student has taken.
-- AVG(e.score), 1: adds up the scores and divides by the count to give the
-- average, rounded to 1 decimal place.
-- MAX(e.score): returns the highest single score the student achieved.
-- RANK() OVER (ORDER BY ... DESC): gives the position of each student when
-- sorted by average score; students with the same average share a rank.
-- HAVING: keeps only students whose average is 85 or above; this is done
-- after grouping, so WHERE could not be used here.
-- ORDER BY rnk: prints the list starting from the best-ranked student.

SELECT s.student_id,
       s.first_name || ' ' || s.last_name AS full_name,
       COUNT(e.enrollment_id) AS graded_courses,
       ROUND(AVG(e.score), 1) AS avg_score,
       MAX(e.score) AS highest_score,
       RANK() OVER (ORDER BY ROUND(AVG(e.score), 1) DESC) AS rnk
FROM students s
JOIN enrollments e ON e.student_id = s.student_id
WHERE e.score IS NOT NULL
GROUP BY s.student_id, s.first_name, s.last_name
HAVING ROUND(AVG(e.score), 1) >= 85
ORDER BY rnk;


-- ===========================================
-- TASK A2: Course Fill Rate Report (FOR loop, no cursors)
-- Student: Nyange Arnold | ID: 23094
-- Student: Aisha Niyodusaba | ID: 29557
-- ===========================================
-- FOR i IN 101..115 LOOP: the numeric FOR loop walks through every course
-- id from 101 to 115 by itself and stops after 115.
-- SELECT INTO: loads the course code, credits and seat capacity of the
-- current course using the loop variable i.
-- COUNT(*): counts how many enrollments that course has.
-- fill rate: enrolled divided by max_students times 100, rounded to 1
-- decimal place.
-- IF / ELSIF: labels each course from its fill rate and adds 1 to the
-- matching counter; the three counters are printed after the loop.
-- %TYPE variables: declared with the same data type as the columns, so
-- they always match the table.
SET SERVEROUTPUT ON
DECLARE
   v_code     courses.course_code%TYPE;
   v_credits  courses.credits%TYPE;
   v_max      courses.max_students%TYPE;
   v_enrolled NUMBER;
   v_rate     NUMBER;
   v_label    VARCHAR2(20);
   v_low      NUMBER := 0;
   v_mod      NUMBER := 0;
   v_high     NUMBER := 0;
BEGIN
   for i in 101..115 loop
      select c.course_code, c.credits, c.max_students
      into v_code, v_credits, v_max
      from courses c
      where c.course_id = i;

      select count(*) into v_enrolled
      from enrollments
      where course_id = i;

      v_rate := round(v_enrolled / v_max * 100, 1);

      if v_rate < 20 then
         v_label := 'Low Demand';
         v_low := v_low + 1;
      elsif v_rate < 50 then
         v_label := 'Moderate Demand';
         v_mod := v_mod + 1;
      else
         v_label := 'High Demand';
         v_high := v_high + 1;
      end if;

      dbms_output.put_line(i || ' | ' || v_code ||
         ' | credits ' || v_credits ||
         ' | enrolled ' || v_enrolled ||
         ' | fill ' || v_rate || '% | ' || v_label);
   end loop;

   dbms_output.put_line('----------------------------------------');
   dbms_output.put_line('Low Demand: ' || v_low);
   dbms_output.put_line('Moderate Demand: ' || v_mod);
   dbms_output.put_line('High Demand: ' || v_high);
end;
/
---------------Section B: Implicit Cursors--------------
-- ===========================================
-- TASK B1: Implicit Cursor after UPDATE
-- Student: Nyange Arnold | ID: 23094
-- Student: Aisha Niyodusaba | ID: 29557
-- ===========================================
-- Subquery on COURSES: finds the course ids of the Mathematics department
-- automatically, so no course id is typed by hand.
-- UPDATE: sets the status of every graded enrollment in those courses to
-- 'Completed' in one single statement; this single statement is what the
-- implicit cursor SQL tracks for us.
-- SQL%FOUND: checks whether the UPDATE touched at least one row; it is
-- TRUE only when one or more rows were updated.
-- SQL%ROWCOUNT: tells how many rows the UPDATE actually changed.
-- ROLLBACK: undoes the update so the database stays exactly as it was for
-- the other tasks; a COMMIT here would have saved the changes permanently
-- for every later user.
SET SERVEROUTPUT ON
DECLARE
   v_count NUMBER;
BEGIN
   update enrollments
   set status = 'Completed'
   where course_id in (
      select course_id
      from courses
      where department = 'Mathematics'
   )
   and score is not null;

   if sql%found then
      v_count := sql%rowcount;
      dbms_output.put_line(v_count || ' enrollment(s) marked as Completed');
   else
      dbms_output.put_line('No enrollments updated');
   end if;

   rollback;
   dbms_output.put_line('Changes rolled back');
end;
/

-- ===========================================
-- TASK B2: DELETE with SQL%NOTFOUND
-- Student: Nyange Arnold | ID: 23094
-- Student: Aisha Niyodusaba | ID: 29557
-- ===========================================
-- %TYPE variables: v_student_id and v_course_id are declared with the same
-- data type as the columns they will be compared to.
-- DELETE: removes the single enrollment row that matches both the student
-- id and the course id.
-- SQL%NOTFOUND: checks whether the DELETE removed nothing; if it is TRUE,
-- it means no row matched, so we print the 'not found' message.
-- SQL%ISOPEN: always returns FALSE for the implicit cursor because the
-- implicit cursor is opened and closed automatically by the SQL statement
-- itself; we never open or close it by hand, so it can never still be open.
-- ROLLBACK: undoes the delete so the enrollment stays in the database for
-- the next run and for the other tasks; a COMMIT would have removed it
-- permanently.
-- Run 1: student 1050, course 999 (no enrollment exists).
-- Run 2: student 1050, course 105 (enrollment exists).

SET SERVEROUTPUT ON
DECLARE
   v_student_id enrollments.student_id%TYPE := 1050;
   v_course_id  enrollments.course_id%TYPE  := 999;
BEGIN
   delete from enrollments
   where student_id = v_student_id
     and course_id  = v_course_id;

   if sql%notfound then
      dbms_output.put_line('No enrollment found for student ' || v_student_id
         || ' in course ' || v_course_id);
   else
      dbms_output.put_line('Enrollment removed');
   end if;

   rollback;
   dbms_output.put_line('Changes rolled back');
   dbms_output.put_line('SQL%ISOPEN is always FALSE for implicit cursor');
end;
/
------------ Section C: Explicit Cursors and Cursor Attributes -----------
-- ===========================================
-- TASK C1: Explicit Cursor with OPEN-FETCH-CLOSE
-- Student: Nyange Arnold | ID: 23094
-- Student: Aisha Niyodusaba | ID: 29557
-- ===========================================
-- Cursor c_students: returns every student in the 2024-09-01 cohort with
-- their full name, email and GPA, sorted from highest GPA to lowest.
-- rec c_students%ROWTYPE: one record variable that can hold a whole row
-- fetched from the cursor; its columns match the cursor exactly.
-- OPEN: starts the cursor and runs the query, ready to be fetched.
-- LOOP with FETCH: pulls one row at a time into rec; the loop body then
-- prints that student and adds their GPA to the running total.
-- EXIT WHEN c_students%NOTFOUND: stops the loop as soon as the cursor has
-- no more rows to give; this is required so we never fetch past the end.
-- CLOSE: releases the cursor; it must always be closed when we are done.
-- v_gpa_total / v_count: the average GPA is built inside the loop by
-- adding each GPA, then dividing once at the end; AVG() is not used.

SET SERVEROUTPUT ON
DECLARE
   cursor c_students is
      select student_id, first_name || ' ' || last_name as full_name,
             email, gpa
      from students
      where enrollment_date = date '2024-09-01'
      order by gpa desc;

   rec c_students%rowtype;
   v_count     NUMBER := 0;
   v_gpa_total NUMBER := 0;
BEGIN
   open c_students;

   loop
      fetch c_students into rec;
      exit when c_students%notfound;

      v_count := v_count + 1;
      v_gpa_total := v_gpa_total + rec.gpa;

      dbms_output.put_line(v_count || '. ' || rec.full_name ||
         ' (' || rec.student_id || ') | ' || rec.email ||
         ' | GPA ' || rec.gpa);
   end loop;

   close c_students;

   dbms_output.put_line('----------------------------------------');
   dbms_output.put_line('Total students: ' || v_count);
   if v_count > 0 then
      dbms_output.put_line('Average GPA: ' || round(v_gpa_total / v_count, 2));
   end if;
end;
/

------------Section D: Cursor FOR Loops and Cursors with Parameters (20 pts)----

-- ===========================================
-- TASK C2: Cursor Attributes %ISOPEN, %ROWCOUNT, %NOTFOUND
-- Student: Nyange Arnold | ID: 23094
-- Student: Aisha Niyodusaba | ID: 29557
-- ===========================================
-- Cursor c_emp: returns every employee ordered by salary, highest first.
-- rec c_emp%ROWTYPE: one record variable that matches the cursor's columns.
-- %ISOPEN: checked three times - before OPEN (FALSE), after OPEN (TRUE)
-- and after CLOSE (FALSE) - to show the cursor's state at each stage.
-- FETCH: pulls one row at a time; %ROWCOUNT automatically counts how many
-- rows have been fetched so far, so it is used both to number each line
-- and to stop the loop after 5 rows.
-- EXIT WHEN c_emp%NOTFOUND: stops the loop when the cursor runs out of
-- rows; this is required so we never fetch past the end.
-- EXIT WHEN c_emp%rowcount >= 5: a second exit that stops the loop once
-- the top 5 earners have been printed.
-- %ROWCOUNT after the loop: is 5 because the loop stopped after fetching
-- 5 rows, not because the table has 5 employees. The cursor only fetched
-- 5 rows, so %ROWCOUNT reflects what was fetched, not the whole table.
-- CLOSE: releases the cursor; %ISOPEN then returns FALSE again.

SET SERVEROUTPUT ON
DECLARE
   cursor c_emp is
      select employee_id, first_name, last_name, salary
      from employees
      order by salary desc;

   rec c_emp%rowtype;
BEGIN
   if c_emp%isopen then
      dbms_output.put_line('Cursor is open');
   else
      dbms_output.put_line('Cursor is closed (before OPEN)');
   end if;

   open c_emp;

   if c_emp%isopen then
      dbms_output.put_line('Cursor is open (after OPEN)');
   else
      dbms_output.put_line('Cursor is closed');
   end if;

   loop
      fetch c_emp into rec;
      exit when c_emp%notfound;

      dbms_output.put_line(c_emp%rowcount || '. ' || rec.first_name || ' ' ||
         rec.last_name || ' - RWF ' || rec.salary);

      exit when c_emp%rowcount >= 5;
   end loop;

   dbms_output.put_line('----------------------------------------');
   dbms_output.put_line('%ROWCOUNT after loop: ' || c_emp%rowcount);

   close c_emp;

   if c_emp%isopen then
      dbms_output.put_line('Cursor is open');
   else
      dbms_output.put_line('Cursor is closed (after CLOSE)');
   end if;
end;
/

----------Section D: Cursor FOR Loops and Cursors with Parameters--------
-- ===========================================
-- TASK D1: Course Roster with a Parameterized Cursor
-- Student: Nyange Arnold | ID: 23094
-- Student: Aisha Niyodusaba | ID: 29557
-- ===========================================
-- Cursor c_roster: takes one parameter p_course_id and returns every
-- student in that course with their score and grade, sorted by score
-- highest first; ungraded students (NULL score) appear last thanks to
-- NULLS LAST.
-- Collection t_ids: holds the three course ids to report on (101, 103,
-- 110) so the outer loop just walks through them.
-- Cursor FOR loop: for each course, the inner loop rec in c_roster(...)
-- opens the cursor, fetches every row and closes it automatically; no
-- OPEN, FETCH or CLOSE is written by hand.
-- NULL check: shows 'Not graded' when the score is empty, and only adds
-- to the graded count and score total when there is a real score.
-- Average: built inside the loop by adding scores, then dividing by the
-- graded count at the end; AVG() is not used.

SET SERVEROUTPUT ON
DECLARE
   cursor c_roster (p_course_id courses.course_id%TYPE) is
      select s.first_name || ' ' || s.last_name as full_name,
             e.score, e.grade
      from enrollments e
      join students s on s.student_id = e.student_id
      where e.course_id = p_course_id
      order by e.score desc nulls last;

   v_name      courses.course_name%TYPE;
   v_count     NUMBER := 0;
   v_graded    NUMBER := 0;
   v_score_sum NUMBER := 0;

   type t_ids is table of courses.course_id%TYPE;
   v_ids t_ids := t_ids(101, 103, 110);
BEGIN
   for k in 1..3 loop
      select course_name into v_name
      from courses where course_id = v_ids(k);

      dbms_output.put_line('===== ' || v_name || ' (course ' || v_ids(k) || ') =====');

      v_count := 0;
      v_graded := 0;
      v_score_sum := 0;

      for rec in c_roster(v_ids(k)) loop
         v_count := v_count + 1;

         if rec.score is null then
            dbms_output.put_line(v_count || '. ' || rec.full_name ||
               ' | Not graded | ' || rec.grade);
         else
            v_graded := v_graded + 1;
            v_score_sum := v_score_sum + rec.score;
            dbms_output.put_line(v_count || '. ' || rec.full_name ||
               ' | score ' || rec.score || ' | ' || rec.grade);
         end if;
      end loop;

      if v_count = 0 then
         dbms_output.put_line('No students enrolled');
      else
         dbms_output.put_line('Students: ' || v_count ||
            ' | Graded: ' || v_graded);
         if v_graded > 0 then
            dbms_output.put_line('Average of graded scores: ' ||
               round(v_score_sum / v_graded, 2));
         end if;
      end if;

      dbms_output.put_line('');
   end loop;
end;
/

-- ===========================================
-- TASK D2: Staff Above Their Department Average
-- Student: Nyange Arnold | ID: 23094
-- Student: Aisha Niyodusaba | ID: 29557
-- ===========================================
-- Outer cursor FOR loop c_depts: walks through every department in the
-- departments table, one department per pass.
-- SELECT INTO with AVG: calculates the average salary of the current
-- department before opening the inner cursor; the result is passed to it.
-- Inner cursor c_above_avg: takes two parameters - the department name
-- and the minimum salary - and returns the employees of that department
-- earning more than that minimum, highest first.
-- IF v_avg is null: a department with no staff has no average at all, so
-- we print 'No staff in this department' and skip the inner cursor.
-- Difference: e.salary - v_avg shows how far each employee is above their
-- own department's average.
-- v_total: adds up every employee listed across all departments and is
-- printed once at the end.

SET SERVEROUTPUT ON
DECLARE
   cursor c_depts is
      select department_name
      from departments
      order by department_name;

   cursor c_above_avg (p_department employees.department%TYPE,
                       p_min_salary employees.salary%TYPE) is
      select first_name, last_name, salary
      from employees
      where department = p_department
        and salary > p_min_salary
      order by salary desc;

   v_dept  departments.department_name%TYPE;
   v_avg   NUMBER;
   v_count NUMBER;
   v_total NUMBER := 0;
BEGIN
   for d in c_depts loop
      select round(avg(salary), 2)
      into v_avg
      from employees
      where department = d.department_name;

      if v_avg is null then
         dbms_output.put_line('--- ' || d.department_name || ' ---');
         dbms_output.put_line('No staff in this department');
         dbms_output.put_line('');
         continue;
      end if;

      dbms_output.put_line('--- ' || d.department_name || ' ---');
      dbms_output.put_line('Department average: RWF ' || v_avg);

      v_count := 0;

      for e in c_above_avg(d.department_name, v_avg) loop
         v_count := v_count + 1;
         v_total := v_total + 1;
         dbms_output.put_line('  ' || e.first_name || ' ' || e.last_name ||
            ' | RWF ' || e.salary ||
            ' | RWF ' || round(e.salary - v_avg, 2) || ' above average');
      end loop;

      if v_count = 0 then
         dbms_output.put_line('  No employees above average');
      end if;

      dbms_output.put_line('');
   end loop;

   dbms_output.put_line('========================================');
   dbms_output.put_line('Total employees listed above average: ' || v_total);
end;
/

----------------------- Section E: Cursor Variables --------------

-- ===========================================
-- TASK E1: One Cursor Variable, Three Reports
-- Student: Nyange Arnold | ID: 23094
-- Student: Aisha Niyodusaba | ID: 29557
-- ===========================================
-- SYS_REFCURSOR: a cursor variable that can be opened for different
-- queries; unlike a normal cursor, the query is decided at run time.
-- IF / ELSIF: chooses which query to attach to the cursor variable:
--   HONOURS    - students with GPA 3.7 or above, highest first;
--   PROBATION  - students with GPA below 3.0, lowest first;
--   NEW_INTAKE - students enrolled on or after 01-SEP-24, most recent
--                first;
--   anything else: prints 'Unknown report type' without opening the
--                cursor at all.
-- OPEN v_cursor FOR: attaches the chosen SELECT to the cursor variable;
-- this is how a ref cursor is opened, not with a plain OPEN.
-- Common loop: the same FETCH loop prints rows for all three reports,
-- because each query returns the same four columns in the same order.
-- %ROWCOUNT: the cursor variable counts the rows fetched, so it is
-- printed after the loop without a separate counter.
-- Close: the cursor variable must be closed once the loop is finished.
-- Run the block four times: HONOURS, PROBATION, NEW_INTAKE, INVALID.

SET SERVEROUTPUT ON
DECLARE
   v_report VARCHAR2(20) := 'HONOURS';   -- change for each run
   v_cursor SYS_REFCURSOR;
   v_sid    students.student_id%TYPE;
   v_name   VARCHAR2(60);
   v_gpa    students.gpa%TYPE;
   v_enr    students.enrollment_date%TYPE;
   v_count  NUMBER := 0;
BEGIN
   if v_report = 'HONOURS' then
      open v_cursor for
         select student_id, first_name || ' ' || last_name, gpa, enrollment_date
         from students
         where gpa >= 3.7
         order by gpa desc;
   elsif v_report = 'PROBATION' then
      open v_cursor for
         select student_id, first_name || ' ' || last_name, gpa, enrollment_date
         from students
         where gpa < 3.0
         order by gpa asc;
   elsif v_report = 'NEW_INTAKE' then
      open v_cursor for
         select student_id, first_name || ' ' || last_name, gpa, enrollment_date
         from students
         where enrollment_date >= date '2024-09-01'
         order by enrollment_date desc;
   else
      dbms_output.put_line('Unknown report type');
   end if;

   if v_report in ('HONOURS', 'PROBATION', 'NEW_INTAKE') then
      loop
         fetch v_cursor into v_sid, v_name, v_gpa, v_enr;
         exit when v_cursor%notfound;
         v_count := v_count + 1;
         dbms_output.put_line(v_count || '. ' || v_name ||
            ' (' || v_sid || ') | GPA ' || v_gpa ||
            ' | enrolled ' || v_enr);
      end loop;

      dbms_output.put_line('----------------------------------------');
      dbms_output.put_line('Rows printed: ' || v_cursor%rowcount);

      close v_cursor;
   end if;
end;
/

-------------------- Section F: FOR UPDATE and WHERE CURRENT OF ----------------
-- ===========================================
-- TASK F1: Score Curve for Introduction to Programming
-- Student: Nyange Arnold | ID: 23094
-- Student: Aisha Niyodusaba | ID: 29557
-- ===========================================
-- Cursor c_curve: selects every graded enrollment of course 101 whose
-- score is below 80, so only those rows can be curved.
-- FOR UPDATE OF score, grade: locks those rows so that no other session
-- can change the score or the grade at the same time; the lock is held
-- until we COMMIT or ROLLBACK.
-- least(score + 3, 100): adds 3 points but never lets the score go above
-- 100.
-- IF / ELSIF: recalculates the letter grade from the new score using the
-- scale 90+ A, 80-89.99 B, 70-79.99 C, 60-69.99 D, below 60 F.
-- UPDATE ... WHERE CURRENT OF c_curve: updates the exact row the cursor
-- is sitting on, so we do not need to know the enrollment id.
-- ROLLBACK: undoes every update so the database stays exactly as it was;
-- a COMMIT would have saved the curved scores permanently.
-- FOR UPDATE protects against other sessions changing the same rows
-- between our FETCH and our UPDATE; the row locks are released only
-- when the transaction ends with COMMIT or ROLLBACK.

SET SERVEROUTPUT ON
DECLARE
   cursor c_curve is
      select student_id, score, grade
      from enrollments
      where course_id = 101
        and score is not null
        and score < 80
      for update of score, grade;

   v_new_score NUMBER;
   v_new_grade VARCHAR2(2);
   v_count     NUMBER := 0;
BEGIN
   for rec in c_curve loop
      v_new_score := least(rec.score + 3, 100);

      if v_new_score >= 90 then
         v_new_grade := 'A';
      elsif v_new_score >= 80 then
         v_new_grade := 'B';
      elsif v_new_score >= 70 then
         v_new_grade := 'C';
      elsif v_new_score >= 60 then
         v_new_grade := 'D';
      else
         v_new_grade := 'F';
      end if;

      update enrollments
      set score = v_new_score,
          grade = v_new_grade
      where current of c_curve;

      v_count := v_count + 1;

      dbms_output.put_line('Student ' || rec.student_id || ': ' ||
         rec.score || ' (' || rec.grade || ') -> ' ||
         v_new_score || ' (' || v_new_grade || ')');
   end loop;

   dbms_output.put_line('----------------------------------------');
   dbms_output.put_line('Enrollments curved: ' || v_count);

   rollback;
   dbms_output.put_line('Changes rolled back');
end;
/

------------- Section G: Combined Challenge ----------------
-- ===========================================
-- TASK G1: Computer Science Course Performance Report
-- Student: Nyange Arnold | ID: 23094
-- Student: Aisha Niyodusaba | ID: 29557
-- ===========================================
-- Outer cursor c_cs_courses: an explicit cursor opened by hand; it
-- returns every Computer Science course in course_code order and is
-- walked with OPEN, FETCH and CLOSE.
-- Inner cursor c_enroll: takes a course id parameter and returns that
-- course's students with their scores, highest first; it is processed
-- with a cursor FOR loop, so Oracle opens, fetches and closes it
-- automatically once per course.
-- First inner pass: counts graded rows, builds the sum, and finds the
-- minimum and maximum score without any separate aggregate query.
-- Average: the sum divided by the graded count, rounded to 2 decimals.
-- CASE-style labels: 'Strong' (85 or more), 'Satisfactory' (75 to 84.99),
-- 'Needs Attention' (below 75), or 'No results yet' when nothing is
-- graded.
-- Second inner pass: finds every student scoring below the course's own
-- average and collects their names into one line.
-- Summary: after the last course, prints how many courses were processed,
-- which course had the highest average, and the total number of
-- below-average students found across all courses.

SET SERVEROUTPUT ON
DECLARE
   cursor c_cs_courses is
      select course_id, course_code, course_name, instructor, max_students
      from courses
      where department = 'Computer Science'
      order by course_code;

   cursor c_enroll (p_course_id courses.course_id%TYPE) is
      select s.first_name || ' ' || s.last_name as full_name, e.score
      from enrollments e
      join students s on s.student_id = e.student_id
      where e.course_id = p_course_id
      order by e.score desc nulls last;

   rec_course    c_cs_courses%rowtype;
   v_enrolled    NUMBER;
   v_graded      NUMBER := 0;
   v_min         NUMBER;
   v_max         NUMBER;
   v_sum         NUMBER := 0;
   v_avg         NUMBER;
   v_label       VARCHAR2(20);
   v_below       VARCHAR2(400);
   v_below_cnt   NUMBER := 0;
   v_total_below NUMBER := 0;
   v_courses     NUMBER := 0;
   v_best_code   courses.course_code%TYPE := NULL;
   v_best_avg    NUMBER := -1;
BEGIN
   open c_cs_courses;
   loop
      fetch c_cs_courses into rec_course;
      exit when c_cs_courses%notfound;

      v_courses := v_courses + 1;
      v_graded := 0;
      v_sum := 0;
      v_min := NULL;
      v_max := NULL;
      v_below := '';
      v_below_cnt := 0;

      select count(*) into v_enrolled
      from enrollments where course_id = rec_course.course_id;

      for rec in c_enroll(rec_course.course_id) loop
         if rec.score is not null then
            v_graded := v_graded + 1;
            v_sum := v_sum + rec.score;
            if v_min is null or rec.score < v_min then
               v_min := rec.score;
            end if;
            if v_max is null or rec.score > v_max then
               v_max := rec.score;
            end if;
         end if;
      end loop;

      if v_graded > 0 then
         v_avg := round(v_sum / v_graded, 2);

         if v_avg >= 85 then
            v_label := 'Strong';
         elsif v_avg >= 75 then
            v_label := 'Satisfactory';
         else
            v_label := 'Needs Attention';
         end if;

         for rec in c_enroll(rec_course.course_id) loop
            if rec.score is not null and rec.score < v_avg then
               v_below_cnt := v_below_cnt + 1;
               if v_below_cnt > 1 then
                  v_below := v_below || ', ';
               end if;
               v_below := v_below || rec.full_name;
            end if;
         end loop;
      else
         v_avg := NULL;
         v_label := 'No results yet';
      end if;

      dbms_output.put_line('=== ' || rec_course.course_code || ' - ' ||
         rec_course.course_name || ' ===');
      dbms_output.put_line('Instructor: ' || rec_course.instructor);
      dbms_output.put_line('Enrolled: ' || v_enrolled || ' / ' ||
         rec_course.max_students);
      dbms_output.put_line('Graded: ' || v_graded);

      if v_graded > 0 then
         dbms_output.put_line('Min: ' || v_min || ' | Max: ' || v_max ||
            ' | Average: ' || v_avg);
         dbms_output.put_line('Label: ' || v_label);

         if v_below_cnt > 0 then
            dbms_output.put_line('Below average (' || v_below_cnt || '): ' || v_below);
         else
            dbms_output.put_line('Below average: none');
         end if;

         v_total_below := v_total_below + v_below_cnt;

         if v_avg > v_best_avg then
            v_best_avg := v_avg;
            v_best_code := rec_course.course_code;
         end if;
      else
         dbms_output.put_line('Label: ' || v_label);
      end if;

      dbms_output.put_line('');
   end loop;
   close c_cs_courses;

   dbms_output.put_line('========================================');
   dbms_output.put_line('SUMMARY');
   dbms_output.put_line('Courses processed: ' || v_courses);
   dbms_output.put_line('Highest average: ' || v_best_code ||
      ' (' || v_best_avg || ')');
   dbms_output.put_line('Total below-average students: ' || v_total_below);
end;
/
