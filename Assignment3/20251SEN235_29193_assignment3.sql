-- ============================================================================
-- AUCA - INSY 8311 Database Development with PL/SQL
-- Assignment 3: Cursors and Advanced Data Processing
-- Students : MICO SHINGIRO Abou Nasaire (20251SEN235)
--            Nsabimana Gervais           (29193)
-- ============================================================================


-- ===========================================
-- TASK A1: Plain SQL - Students averaging 85 or above, ranked
-- Student: MICO SHINGIRO Abou Nasaire | ID: 20251SEN235
-- Student: Nsabimana Gervais | ID: 29193
-- ===========================================
-- Joins students to their enrollments, keeps only graded rows, groups per
-- student and keeps those whose average score is >= 85. COUNT(e.score) counts
-- only graded enrollments. RANK() assigns the position based on the average.
SET SERVEROUTPUT ON
SELECT s.first_name || ' ' || s.last_name AS full_name,
       COUNT(e.score)                    AS graded_courses,
       ROUND(AVG(e.score), 1)            AS avg_score,
       MAX(e.score)                      AS highest_score,
       RANK() OVER (ORDER BY AVG(e.score) DESC) AS rank_position
FROM students s
JOIN enrollments e ON e.student_id = s.student_id
WHERE e.score IS NOT NULL
GROUP BY s.student_id, s.first_name, s.last_name
HAVING AVG(e.score) >= 85
ORDER BY rank_position;


-- ===========================================
-- TASK A2: Anonymous block - Fill rate for courses 101-115
-- Student: MICO SHINGIRO Abou Nasaire | ID: 20251SEN235
-- Student: Nsabimana Gervais | ID: 29193
-- ===========================================
-- A FOR loop over the numeric range 101..115. Each course is fetched with a
-- SELECT ... INTO anchored with %TYPE. The enrolled count comes from a scalar
-- subquery. The CASE expression labels each course by fill rate and the three
-- counters produce a summary. NO_DATA_FOUND is handled for missing courses.
SET SERVEROUTPUT ON;
DECLARE
  v_course_id    courses.course_id%TYPE;
  v_course_code  courses.course_code%TYPE;
  v_credits      courses.credits%TYPE;
  v_max_students courses.max_students%TYPE;
  v_enrolled     NUMBER;
  v_fill_rate    NUMBER;
  v_label        VARCHAR2(20);
  v_low_count    NUMBER := 0;
  v_mod_count    NUMBER := 0;
  v_high_count   NUMBER := 0;
BEGIN
  DBMS_OUTPUT.PUT_LINE('================================');
  FOR v_course_id IN 101..115 LOOP
    BEGIN
      SELECT c.course_code,
             c.credits,
             c.max_students,
             (SELECT COUNT(*) FROM enrollments e WHERE e.course_id = c.course_id)
        INTO v_course_code, v_credits, v_max_students, v_enrolled
        FROM courses c
       WHERE c.course_id = v_course_id;

      v_fill_rate := ROUND(v_enrolled / v_max_students * 100, 1);

      v_label := CASE
                   WHEN v_fill_rate < 20 THEN 'Low Demand'
                   WHEN v_fill_rate < 50 THEN 'Moderate Demand'
                   ELSE 'High Demand'
                 END;

      IF v_label = 'Low Demand' THEN
        v_low_count := v_low_count + 1;
      END IF;
      IF v_label = 'Moderate Demand' THEN
        v_mod_count := v_mod_count + 1;
      END IF;
      IF v_label = 'High Demand' THEN
        v_high_count := v_high_count + 1;
      END IF;

      DBMS_OUTPUT.PUT_LINE(v_course_code || ' | Credits: ' || v_credits ||
                           ' | Enrolled: ' || v_enrolled || ' | Fill rate: ' ||
                           v_fill_rate || '% | ' || v_label);
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('Course ' || v_course_id || ' not found');
    END;
  END LOOP;
  DBMS_OUTPUT.PUT_LINE('================================');
  DBMS_OUTPUT.PUT_LINE('Low Demand: ' || v_low_count);
  DBMS_OUTPUT.PUT_LINE('Moderate Demand: ' || v_mod_count);
  DBMS_OUTPUT.PUT_LINE('High Demand: ' || v_high_count);
END;
/


-- ===========================================
-- TASK B1: Implicit cursor - bulk UPDATE with SQL%ROWCOUNT
-- Student: MICO SHINGIRO Abou Nasaire | ID: 20251SEN235
-- Student: Nsabimana Gervais | ID: 29193
-- ===========================================
-- A single UPDATE (implicit cursor) marks every graded enrollment in
-- Mathematics courses as 'Completed'. SQL%FOUND tells whether any row matched
-- and SQL%ROWCOUNT reports how many were touched. The change is rolled back.
-- COMMIT would have made the new 'Completed' status permanent for everyone;
-- ROLLBACK is used here so the lab data stays identical for the other tasks.
SET SERVEROUTPUT ON;
BEGIN
  UPDATE enrollments
     SET status = 'Completed'
   WHERE score IS NOT NULL
     AND course_id IN (SELECT course_id
                         FROM courses
                        WHERE department = 'Mathematics');
  IF SQL%FOUND THEN
    DBMS_OUTPUT.PUT_LINE(SQL%ROWCOUNT || ' enrollment(s) marked as Completed');
  ELSE
    DBMS_OUTPUT.PUT_LINE('No enrollments updated');
  END IF;
  ROLLBACK;
  DBMS_OUTPUT.PUT_LINE('Changes rolled back');
END;
/


-- ===========================================
-- TASK B2: Implicit cursor - DELETE and SQL%NOTFOUND
-- Student: MICO SHINGIRO Abou Nasaire | ID: 20251SEN235
-- Student: Nsabimana Gervais | ID: 29193
-- ===========================================
-- Deletes a specific enrollment. SQL%NOTFOUND is TRUE when the DELETE removed
-- no rows. The block is run twice: student 1050 / course 999 (nothing deleted)
-- and student 1050 / course 105 (one row deleted). SQL%ISOPEN is always FALSE
-- for implicit cursors - Oracle opens and closes them automatically around the
-- statement, so it can never be queried as TRUE.
-- COMMIT would have permanently removed the enrollment; each run ends with
-- ROLLBACK so the row stays in the table for the next tasks.
SET SERVEROUTPUT ON;
DECLARE
  v_student_id enrollments.student_id%TYPE := 1050;
  v_course_id  enrollments.course_id%TYPE  := 999;
BEGIN
  DELETE FROM enrollments
   WHERE student_id = v_student_id
     AND course_id  = v_course_id;
  IF SQL%NOTFOUND THEN
    DBMS_OUTPUT.PUT_LINE('No enrollment found for student ' || v_student_id ||
                         ' in course ' || v_course_id);
  ELSE
    DBMS_OUTPUT.PUT_LINE('Enrollment removed');
  END IF;
  ROLLBACK;
END;
/

-- Run 2: student 1050 / course 105 (this enrollment exists, so it is deleted).
SET SERVEROUTPUT ON;
DECLARE
  v_student_id enrollments.student_id%TYPE := 1050;
  v_course_id  enrollments.course_id%TYPE  := 105;
BEGIN
  DELETE FROM enrollments
   WHERE student_id = v_student_id
     AND course_id  = v_course_id;
  IF SQL%NOTFOUND THEN
    DBMS_OUTPUT.PUT_LINE('No enrollment found for student ' || v_student_id ||
                         ' in course ' || v_course_id);
  ELSE
    DBMS_OUTPUT.PUT_LINE('Enrollment removed');
  END IF;
  ROLLBACK;
END;
/


-- ===========================================
-- TASK C1: Explicit Cursor with OPEN-FETCH-CLOSE and %ROWTYPE
-- Student: MICO SHINGIRO Abou Nasaire | ID: 20251SEN235
-- Student: Nsabimana Gervais | ID: 29193
-- ===========================================
-- An explicit cursor c_cohort selects the 2024-09-01 intake ordered by GPA.
-- A %ROWTYPE record receives each fetch. The loop exits on %NOTFOUND and the
-- cursor is closed explicitly. Counts and the average GPA are accumulated.
set serveroutput on
declare
  cursor c_cohort is
    select student_id,
           first_name || ' ' || last_name as full_name,
           email,
           gpa
      from students
     where enrollment_date = date '2024-09-01'
     order by gpa desc;
  r_student c_cohort%rowtype;
  v_count   pls_integer := 0;
  v_gpa_sum number      := 0;
  v_gpa_cnt pls_integer := 0;
begin
  open c_cohort;
  loop
    fetch c_cohort into r_student;
    exit when c_cohort%notfound;
    v_count := v_count + 1;
    dbms_output.put_line(v_count || '. ' || r_student.full_name || ' (' ||
                         r_student.student_id || ') | ' || r_student.email ||
                         ' | GPA ' || to_char(r_student.gpa, 'FM990.0'));
    if r_student.gpa is not null then
      v_gpa_sum := v_gpa_sum + r_student.gpa;
      v_gpa_cnt := v_gpa_cnt + 1;
    end if;
  end loop;
  close c_cohort;
  dbms_output.put_line('Total students: ' || v_count);
  if v_gpa_cnt > 0 then
    dbms_output.put_line('Cohort average GPA: ' ||
                         to_char(v_gpa_sum / v_gpa_cnt, 'FM990.0'));
  else
    dbms_output.put_line('Cohort average GPA: n/a');
  end if;
end;
/


-- ===========================================
-- TASK C2: Cursor attributes %ISOPEN and %ROWCOUNT
-- Student: MICO SHINGIRO Abou Nasaire | ID: 20251SEN235
-- Student: Nsabimana Gervais | ID: 29193
-- ===========================================
-- Checks %ISOPEN before opening, after opening and after closing. The loop
-- fetches the top 5 earners and stops with EXIT WHEN %ROWCOUNT >= 5, then
-- %ROWCOUNT is printed to show how many rows were fetched.
SET SERVEROUTPUT ON;
DECLARE
  CURSOR c_emp IS
    SELECT employee_id,
           first_name || ' ' || last_name AS full_name,
           salary
      FROM employees
     ORDER BY salary DESC NULLS LAST;
  v_row c_emp%ROWTYPE;
BEGIN
  IF c_emp%ISOPEN THEN
    DBMS_OUTPUT.PUT_LINE('Cursor state: OPEN');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Cursor state: CLOSED');
  END IF;

  OPEN c_emp;
  IF c_emp%ISOPEN THEN
    DBMS_OUTPUT.PUT_LINE('Cursor state: OPEN');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Cursor state: CLOSED');
  END IF;

  LOOP
    FETCH c_emp INTO v_row;
    EXIT WHEN c_emp%NOTFOUND;
    DBMS_OUTPUT.PUT_LINE(c_emp%ROWCOUNT || '. ' || v_row.full_name ||
                         ' | Salary: ' || v_row.salary);
    EXIT WHEN c_emp%ROWCOUNT >= 5;
  END LOOP;
  DBMS_OUTPUT.PUT_LINE('ROWCOUNT after loop: ' || c_emp%ROWCOUNT);

  CLOSE c_emp;
  IF c_emp%ISOPEN THEN
    DBMS_OUTPUT.PUT_LINE('Cursor state: OPEN');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Cursor state: CLOSED');
  END IF;
END;
/


-- ===========================================
-- TASK D1: Parameterized cursor with a FOR loop
-- Student: MICO SHINGIRO Abou Nasaire | ID: 20251SEN235
-- Student: Nsabimana Gervais | ID: 29193
-- ===========================================
-- c_roster takes a course id parameter. A SYS.ODCINUMBERLIST holds the course
-- ids 101, 103 and 110 and is iterated with a FOR loop; for each id the cursor
-- FOR loop prints every student with score and grade and computes the average
-- of the graded scores only.
SET SERVEROUTPUT ON;
DECLARE
  CURSOR c_roster (p_course_id NUMBER) IS
    SELECT s.first_name || ' ' || s.last_name AS full_name,
           e.score,
           e.grade
      FROM enrollments e
      JOIN students s ON s.student_id = e.student_id
     WHERE e.course_id = p_course_id
     ORDER BY e.score DESC NULLS LAST;

  v_ids         SYS.ODCINUMBERLIST := SYS.ODCINUMBERLIST(101, 103, 110);
  v_course_name courses.course_name%TYPE;
  v_count       NUMBER;
  v_graded      NUMBER;
  v_sum         NUMBER;
BEGIN
  FOR i IN 1..v_ids.COUNT LOOP
    SELECT course_name INTO v_course_name FROM courses WHERE course_id = v_ids(i);
    DBMS_OUTPUT.PUT_LINE('================================');
    DBMS_OUTPUT.PUT_LINE('Course ' || v_ids(i) || ': ' || v_course_name);

    v_count  := 0;
    v_graded := 0;
    v_sum    := 0;

    FOR r IN c_roster(v_ids(i)) LOOP
      v_count := v_count + 1;
      IF r.score IS NULL THEN
        DBMS_OUTPUT.PUT_LINE(r.full_name || ' | Not graded');
      ELSE
        v_graded := v_graded + 1;
        v_sum    := v_sum + r.score;
        DBMS_OUTPUT.PUT_LINE(r.full_name || ' | Score: ' || r.score ||
                             ' | Grade: ' || r.grade);
      END IF;
    END LOOP;

    IF v_count = 0 THEN
      DBMS_OUTPUT.PUT_LINE('No students enrolled');
    ELSE
      DBMS_OUTPUT.PUT_LINE('Students: ' || v_count || ' | Graded: ' || v_graded);
      IF v_graded > 0 THEN
        DBMS_OUTPUT.PUT_LINE('Average of graded scores: ' ||
                             ROUND(v_sum / v_graded, 1));
      ELSE
        DBMS_OUTPUT.PUT_LINE('Average of graded scores: n/a');
      END IF;
    END IF;
  END LOOP;
END;
/


-- ===========================================
-- TASK D2: Nested cursors - staff above their department average
-- Student: MICO SHINGIRO Abou Nasaire | ID: 20251SEN235
-- Student: Nsabimana Gervais | ID: 29193
-- ===========================================
-- The outer implicit FOR loop walks every department. For each one the average
-- salary is computed and then the parameterized cursor c_above lists the staff
-- earning above that average. Departments with no staff are skipped.
SET SERVEROUTPUT ON;
DECLARE
  CURSOR c_above (p_department VARCHAR2, p_min_salary NUMBER) IS
    SELECT first_name || ' ' || last_name AS full_name,
           salary
      FROM employees
     WHERE department = p_department
       AND salary > p_min_salary
     ORDER BY salary DESC;

  v_avg    NUMBER;
  v_listed NUMBER;
  v_total  NUMBER := 0;
BEGIN
  FOR d IN (SELECT department_name FROM departments ORDER BY department_name) LOOP
    DBMS_OUTPUT.PUT_LINE('================================');
    DBMS_OUTPUT.PUT_LINE('Department: ' || d.department_name);

    SELECT AVG(salary) INTO v_avg
      FROM employees
     WHERE department = d.department_name;

    IF v_avg IS NULL THEN
      DBMS_OUTPUT.PUT_LINE('No staff in this department');
    ELSE
      DBMS_OUTPUT.PUT_LINE('Average salary: ' || ROUND(v_avg, 2));

      v_listed := 0;
      FOR e IN c_above(d.department_name, v_avg) LOOP
        v_listed := v_listed + 1;
        DBMS_OUTPUT.PUT_LINE(e.full_name || ' | Salary: ' || e.salary ||
                             ' | Above average by: ' ||
                             ROUND(e.salary - v_avg, 2));
      END LOOP;

      IF v_listed = 0 THEN
        DBMS_OUTPUT.PUT_LINE('No employees above the average');
      END IF;
      v_total := v_total + v_listed;
    END IF;
  END LOOP;
  DBMS_OUTPUT.PUT_LINE('================================');
  DBMS_OUTPUT.PUT_LINE('Total employees listed: ' || v_total);
END;
/


-- ===========================================
-- TASK E1: SYS_REFCURSOR across multiple reports
-- Student: MICO SHINGIRO Abou Nasaire | ID: 20251SEN235
-- Student: Nsabimana Gervais | ID: 29193
-- ===========================================
-- A single SYS_REFCURSOR is opened for one of three reports based on v_report:
-- HONOURS (GPA >= 3.7), PROBATION (GPA < 3.0) or NEW_INTAKE (from 2024-09-01).
-- The same fetch loop then reads whatever query was opened.
-- Run the block four times, once for each value of v_report: 'HONOURS',
-- 'PROBATION', 'NEW_INTAKE' and one unknown value such as 'OTHER' (which prints
-- 'Unknown report type' without opening the cursor).
SET SERVEROUTPUT ON;
DECLARE
  v_cursor      SYS_REFCURSOR;
  v_report      VARCHAR2(20) := 'HONOURS';
  v_student_id  students.student_id%TYPE;
  v_full_name   VARCHAR2(100);
  v_gpa         students.gpa%TYPE;
  v_enroll_date students.enrollment_date%TYPE;
BEGIN
  IF v_report = 'HONOURS' THEN
    OPEN v_cursor FOR
      SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
        FROM students WHERE gpa >= 3.7 ORDER BY gpa DESC;
  ELSIF v_report = 'PROBATION' THEN
    OPEN v_cursor FOR
      SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
        FROM students WHERE gpa < 3.0 ORDER BY gpa ASC;
  ELSIF v_report = 'NEW_INTAKE' THEN
    OPEN v_cursor FOR
      SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
        FROM students WHERE enrollment_date >= DATE '2024-09-01'
       ORDER BY enrollment_date DESC;
  ELSE
    DBMS_OUTPUT.PUT_LINE('Unknown report type');
  END IF;

  IF v_cursor%ISOPEN THEN
    DBMS_OUTPUT.PUT_LINE('Report: ' || v_report);
    LOOP
      FETCH v_cursor INTO v_student_id, v_full_name, v_gpa, v_enroll_date;
      EXIT WHEN v_cursor%NOTFOUND;
      DBMS_OUTPUT.PUT_LINE(v_student_id || ' | ' || v_full_name || ' | GPA ' ||
                           TO_CHAR(v_gpa, 'FM0.0') || ' | ' ||
                           TO_CHAR(v_enroll_date, 'YYYY-MM-DD'));
    END LOOP;
    DBMS_OUTPUT.PUT_LINE('Rows: ' || v_cursor%ROWCOUNT);
    CLOSE v_cursor;
  END IF;
END;
/


-- ===========================================
-- TASK F1: FOR UPDATE with WHERE CURRENT OF (score curve)
-- Student: MICO SHINGIRO Abou Nasaire | ID: 20251SEN235
-- Student: Nsabimana Gervais | ID: 29193
-- ===========================================
-- The cursor selects the course 101 rows scored below 80 and locks them FOR
-- UPDATE OF score, grade. Each fetched row is curved by +3 points (capped at
-- 100) and the grade is recomputed. WHERE CURRENT OF updates the exact row
-- that was just fetched, so no other row is affected.
-- FOR UPDATE prevents another session from changing the same rows between the
-- moment we read them and the moment we write them (lost updates); the row
-- locks are released when we COMMIT or ROLLBACK.
-- COMMIT would have kept the curved scores; ROLLBACK is used so the lab data
-- returns to its original values.
SET SERVEROUTPUT ON;
DECLARE
  CURSOR c_curve IS
    SELECT enrollment_id, student_id, score, grade
      FROM enrollments
     WHERE course_id = 101
       AND score IS NOT NULL
       AND score < 80
     FOR UPDATE OF score, grade;

  v_new_score NUMBER;
  v_new_grade VARCHAR2(2);
  v_count     NUMBER := 0;
BEGIN
  FOR r IN c_curve LOOP
    v_new_score := LEAST(r.score + 3, 100);
    v_new_grade := CASE
                     WHEN v_new_score >= 90 THEN 'A'
                     WHEN v_new_score >= 80 THEN 'B'
                     WHEN v_new_score >= 70 THEN 'C'
                     WHEN v_new_score >= 60 THEN 'D'
                     ELSE 'F'
                   END;
    UPDATE enrollments
       SET score = v_new_score,
           grade = v_new_grade
     WHERE CURRENT OF c_curve;
    v_count := v_count + 1;
    DBMS_OUTPUT.PUT_LINE('Student ' || r.student_id || ': ' || r.score ||
                         ' (' || r.grade || ') -> ' || v_new_score ||
                         ' (' || v_new_grade || ')');
  END LOOP;
  DBMS_OUTPUT.PUT_LINE('Enrollments curved: ' || v_count);
  ROLLBACK;
END;
/


-- ===========================================
-- TASK G1: Combined report - Computer Science department
-- Student: MICO SHINGIRO Abou Nasaire | ID: 20251SEN235
-- Student: Nsabimana Gervais | ID: 29193
-- ===========================================
-- An outer explicit cursor c_cs gets each Computer Science course and its
-- header information. For every course the enrolled/grade statistics are
-- computed in one pass, then a second pass over the same parameterized cursor
-- lists the students below the course average. A final summary prints the
-- number of courses, the best course average and the total below-average count.
SET SERVEROUTPUT ON;
DECLARE
  CURSOR c_cs IS
    SELECT course_id, course_code, course_name, instructor, max_students
      FROM courses
     WHERE department = 'Computer Science'
     ORDER BY course_code;

  v_course c_cs%ROWTYPE;

  CURSOR c_enr (p_course_id NUMBER) IS
    SELECT s.first_name || ' ' || s.last_name AS full_name, e.score
      FROM enrollments e
      JOIN students s ON s.student_id = e.student_id
     WHERE e.course_id = p_course_id;

  v_enrolled    NUMBER;
  v_graded      NUMBER;
  v_sum         NUMBER;
  v_min         NUMBER;
  v_max         NUMBER;
  v_avg         NUMBER;
  v_label       VARCHAR2(20);
  v_below       NUMBER;
  v_courses     NUMBER := 0;
  v_total_below NUMBER := 0;
  v_best_avg    NUMBER;
  v_best_code   courses.course_code%TYPE;
BEGIN
  OPEN c_cs;
  LOOP
    FETCH c_cs INTO v_course;
    EXIT WHEN c_cs%NOTFOUND;

    v_courses := v_courses + 1;
    v_enrolled := 0;
    v_graded   := 0;
    v_sum      := 0;
    v_min      := NULL;
    v_max      := NULL;
    v_avg      := NULL;
    v_below    := 0;

    -- Pass 1: totals
    FOR r IN c_enr(v_course.course_id) LOOP
      v_enrolled := v_enrolled + 1;
      IF r.score IS NOT NULL THEN
        v_graded := v_graded + 1;
        v_sum    := v_sum + r.score;
        IF v_min IS NULL OR r.score < v_min THEN v_min := r.score; END IF;
        IF v_max IS NULL OR r.score > v_max THEN v_max := r.score; END IF;
      END IF;
    END LOOP;

    IF v_graded > 0 THEN
      v_avg := v_sum / v_graded;
    END IF;

    v_label := CASE
                 WHEN v_graded = 0 THEN 'No results yet'
                 WHEN v_avg >= 85 THEN 'Strong'
                 WHEN v_avg >= 75 THEN 'Satisfactory'
                 ELSE 'Needs Attention'
               END;

    DBMS_OUTPUT.PUT_LINE('================================');
    DBMS_OUTPUT.PUT_LINE(v_course.course_code || ' - ' || v_course.course_name);
    DBMS_OUTPUT.PUT_LINE('Instructor: ' || v_course.instructor);
    DBMS_OUTPUT.PUT_LINE('Enrolled: ' || v_enrolled || ' / ' || v_course.max_students);
    DBMS_OUTPUT.PUT_LINE('Graded: ' || v_graded);
    IF v_graded > 0 THEN
      DBMS_OUTPUT.PUT_LINE('Min: ' || v_min || ' | Max: ' || v_max ||
                           ' | Average: ' || ROUND(v_avg, 1));
    ELSE
      DBMS_OUTPUT.PUT_LINE('Min: n/a | Max: n/a | Average: n/a');
    END IF;
    DBMS_OUTPUT.PUT_LINE('Label: ' || v_label);

    -- Pass 2: students below the average
    IF v_graded > 0 THEN
      DBMS_OUTPUT.PUT_LINE('Below average:');
      FOR r IN c_enr(v_course.course_id) LOOP
        IF r.score IS NOT NULL AND r.score < v_avg THEN
          v_below := v_below + 1;
          DBMS_OUTPUT.PUT_LINE('  - ' || r.full_name || ' (' || r.score || ')');
        END IF;
      END LOOP;
      IF v_below = 0 THEN
        DBMS_OUTPUT.PUT_LINE('  None');
      END IF;
      v_total_below := v_total_below + v_below;

      IF v_best_avg IS NULL OR v_avg > v_best_avg THEN
        v_best_avg  := v_avg;
        v_best_code := v_course.course_code;
      END IF;
    END IF;
  END LOOP;
  CLOSE c_cs;

  DBMS_OUTPUT.PUT_LINE('================================');
  DBMS_OUTPUT.PUT_LINE('SUMMARY');
  DBMS_OUTPUT.PUT_LINE('Courses processed: ' || v_courses);
  IF v_best_code IS NULL THEN
    DBMS_OUTPUT.PUT_LINE('Highest average: no graded courses');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Highest average: ' || v_best_code ||
                         ' (' || ROUND(v_best_avg, 1) || ')');
  END IF;
  DBMS_OUTPUT.PUT_LINE('Below-average students found: ' || v_total_below);
END;
/
