## Assignment3 
### Student: MUNEZERO SANDRA & UMUHIRE KEVINE | ID: 28759 & 28877

## 1. Purpose of the assignment
This assignment is about retrieving, analysing and modifying many database rows with PL/SQL cursors. It covers implicit cursors (`SQL%FOUND`, `SQL%NOTFOUND`, `SQL%ROWCOUNT`), explicit cursors (`OPEN`, `FETCH`, `CLOSE`), cursor attributes (`%ISOPEN`, `%ROWCOUNT`, `%NOTFOUND`), cursor FOR loops, cursors with parameters, cursor variables (`SYS_REFCURSOR`) and row locking with `FOR UPDATE` and `WHERE CURRENT OF`. Apart from A1, which is a plain SQL query, every task is an anonymous block that prints its result with `DBMS_OUTPUT.PUT_LINE`. No procedures or functions are used.

## 2. Environment
- Database: Oracle XEPDB1, connected as the `lecturer` user
- Tool: SQL Developer (results read from the **Script Output** tab)
- Schema: the lab setup script (50 students, 15 courses, 75 enrollments, 40 employees, 6 departments)
- Tables used: `STUDENTS`, `COURSES`, `ENROLLMENTS`, `EMPLOYEES`, `DEPARTMENTS`

## 3. Before you run anything
1. The lab setup script must already have been run so the tables hold their original data.
2. To check, run:
   ```sql
   SELECT (SELECT COUNT(*) FROM students)    AS students,
          (SELECT COUNT(*) FROM courses)     AS courses,
          (SELECT COUNT(*) FROM enrollments) AS enrollments,
          (SELECT COUNT(*) FROM employees)   AS employees,
          (SELECT COUNT(*) FROM departments) AS departments
   FROM dual;
   ```
   Expected: 50, 15, 75, 40, 6.
3. Tasks B1, B2 and F1 change data but end with `ROLLBACK`, so the data is back to this state after each run and the tasks can be repeated.

## 4. How to run the .sql file (step by step)
1. Check out the branch: `git checkout 28759_28877_assignment3`.
2. Open SQL Developer and connect to XEPDB1 as `lecturer`.
3. Open `Assignment3/28759_28877_assignment3.sql` with **File > Open**.
4. Check that the worksheet is using the `lecturer` connection (top right of the worksheet).
5. The first line of the file is `SET SERVEROUTPUT ON;`. It must run before any block, otherwise nothing is displayed.
6. **To run everything:** click **Run Script** (the second green button) or press **F5**.
7. **To run one task:** select the whole block, from its `-- TASK` header down to the `/` line, and press **F5**.
8. Read the results in the **Script Output** tab.
9. Tasks that need more than one run:
   - **B2** has two blocks: run 1 (student 1050, course 999) and run 2 (student 1050, course 105).
   - **E1** is one block run **four times**. Only the line `v_report VARCHAR2(20) := 'HONOURS';` is changed, to `'PROBATION'`, then `'NEW_INTAKE'`, then any other text such as `'SOMETHING_ELSE'`.
10. A block that prints `PL/SQL procedure successfully completed.` ran without errors. Any error message appears in the same tab.

## 5. What each task does and what we observed

| Task | What it does | Technique | Result observed |
|------|--------------|-----------|-----------------|
| **A1** | Students whose average graded score is 85 or more, with graded course count, average (1 decimal), highest score and rank | JOIN, GROUP BY, HAVING, `RANK() OVER` | 28 rows; rank 1 is Opal Turner (95), last rank 27 is Amy King and Leo Jackson (85) |
| **A2** | Course demand report for courses 101 to 115 with fill rate and a demand label, then the three label counts | Numeric FOR loop, `SELECT INTO` with `%TYPE`, CASE, IF | 15 courses printed: 11 Low Demand and 4 Moderate Demand (CS101, CS201, CS202, CS301); label counts printed after the final run: [Low ___, Moderate ___, High ___] |
| **B1** | Marks every graded Mathematics enrollment as Completed with one UPDATE, reports the row count, then rolls back | `SQL%FOUND`, `SQL%ROWCOUNT`, subquery, ROLLBACK | "8 enrollments marked found", then "Changes rolled back" |
| **B2** | Tries to delete one enrollment, reports whether it existed, then rolls back | `SQL%NOTFOUND`, ROLLBACK | Run 1 (course 999): "No enrollment found for student 1050 in course 999". Run 2 (course 105): "Enrollment removed" (then rolled back) |
| **C1** | Students who enrolled on 2024-09-01, highest GPA first, with total and average GPA | Explicit cursor (OPEN, FETCH, CLOSE), `%ROWTYPE`, `%NOTFOUND` | [Write the total number of students and the cohort average GPA printed in your C1 screenshot] |
| **C2** | Cursor state before OPEN, after OPEN and after CLOSE, and the top 5 earners | `%ISOPEN`, `%ROWCOUNT` | Not open, open, then not open after CLOSE; top 5: Amy Professor 102000, Tina Professor 98000, David Professor 95000, Laura Professor 91000, Kyle Researcher 89250; `%ROWCOUNT` after the loop: 6 |
| **D1** | Roster for courses 101, 103 and 110 with each student's score and grade | Cursor with a parameter, cursor FOR loop | Rosters printed for Introduction to Programming, Database Management Systems and PL/SQL Programming |
| **D2** | For every department, the employees earning more than the department average | Outer cursor FOR loop, cursor with two parameters | Computer Science (15 staff, average $72,133.33), Engineering (6, $73,150.00), Psychology (5, $67,000.00); English: "No staff in this department"; total listed: 22 |
| **E1** | One cursor variable produces three student reports and rejects unknown types | `SYS_REFCURSOR`, `OPEN ... FOR` | HONOURS: 17 rows; PROBATION: 8 rows; NEW_INTAKE: 12 rows; SOMETHING_ELSE: "Unknown report type" |
| **F1** | Adds 3 points (maximum 100) to graded scores below 80 in course 101, recalculates the grade, then rolls back | `FOR UPDATE OF`, `WHERE CURRENT OF`, `LEAST`, CASE | 2 enrollments curved: student 1008 78.5 (B) to 81.5 (B), student 1046 75 (C) to 78 (C); "Changes rolled back" |
| **G1** | Performance report for every Computer Science course and a final summary | Explicit outer cursor, parameterised inner cursor FOR loop (read twice), CASE | Courses processed: 10; highest average: CS501 (93.75); below-average students found: 27 |

#####       Some explanation of each section or task ########################

## Section A
#A1: after running the query 28 rows were selected, 28 students were returned.
#A2: It runs one query per course because of select into that is inside the loop body,so every iterartion makes oracle execute the query. Another cursor that could do the same work is outer cursor.

## section B
#B1: Update is used to make a change or add something in the existing data,sql%foundare their the rows affected if it is update/modification are there rows tha are affectd, sql%rowcount used to know the total number rows affected. why roolback in this question if roolback isn't used the update made would be permanent but because of the rollback the table update goes back to its original state(it is just for a short time).
#B2:Sql%isopen always return false because the cursor is not open, Sql%isopen usede to check the state of the cursor so if it is not open it will be false.
## section C
#C1: after fetching we need to exit so when do we exit? we exit when theres is no rows found to be affected or be fetched. SQL%NOTFOUND is the one used to check if no rows remaining to be fetched or affected and then exit is done and then we go to the step of printing and close the cursor which is open. inside begin and end;/ the first thing is to open cursor, fetch,and close the cursor but also before fetch the loop is there and we also close all of this is done when using explicit cursor.
#C2:the reason the sql%rowcount is not the same number as the one in the table, is that as soon as the sql%rowcount>5 (by where 6>5)the loop stop.the rows fetched are 6 but 5 employees are the one printed because the loop stopped when sql%rowcount =6 which is greater than 5 and doesn't continue to the printing steps(dbms_output.put_line();)
## section D
#D1:why cursor with parameters? because it helps us to prevent duplication of codes forexample instead of writing different code that will return may be details needed of different departments. cursor parameters prevents that by where we use the same code but what we change only is the parameter depending on what we want.
NVL help to replace null to antything you wnat like maybe 0, or any comment that will be cleary understood by the reader instead of being null.
#D2: the departments without staff meaning thereis null value we used NVL to replace it with 'no staff in this department'which will be the one to be displayed instead of null. One can wonder how is the syntax of outer cursor or how can you know or recognize it, this is how it looks like this

### FOR dept IN (SELECT department_id, department_name FROM departments ORDER BY department_id) LOOP

## section E
#E1:SYS_REFCURSOR is a built-in PL/SQL data type representing a weakly typed reference cursor — the query is not fixed at declaration; it is supplied later with OPEN ... FOR <query>. That is exactly what E1 needs: the same variable points to three different queries depending on v_report. I ran the block four times and included all four outputs in the PDF report (HONOURS, PROBATION, NEW_INTAKE, and the "Unknown report type" case). 

## section F
#F1:For update locks the selected rows so that another session cannot change them while my cursor loop is running. this prevents lost updates and race conditions. the row locks are released at the end of the transaction or close of the cursor

## section G
#G1: The G1 block uses an explicit outer cursor (c_cs_courses) over the CS courses in course_code order, opened/fetched/closed manually. For each course, an inner parameterised cursor c_enroll(p_course_id) collects the enrollments; a CASE labels the course 'Strong' / 'Satisfactory' / 'Needs Attention' / 'No results yet'. A second pass of the inner cursor lists students below the course average. My summary output was: "Courses processed: [N]; Highest average: [code] ([avg]); Below-average students found: [N]".

the below codes shows how we did G it needs more attention and get to know each step and why it is needed.

DECLARE
CURSOR c_cs_courses IS
SELECT course_id, course_code, course_name, instructor, max_students
FROM courses WHERE department = 'Computer Science'
ORDER BY course_code;
 
rec c_cs_courses%ROWTYPE;
 
CURSOR c_enroll (p_course_id courses.course_id%TYPE) IS
SELECT s.first_name || ' ' || s.last_name AS full_name,
e.score
FROM enrollments e JOIN students s ON s.student_id = e.student_id
WHERE e.course_id = p_course_id
ORDER BY e.score DESC NULLS LAST, full_name;
 
v_enrolled NUMBER;
v_graded NUMBER;
v_sum NUMBER;
v_min enrollments.score%TYPE;
v_max enrollments.score%TYPE;
v_avg NUMBER;
v_label VARCHAR2(20);
v_below NUMBER;
 
v_courses NUMBER := 0;
  v_best_avg NUMBER;
  v_best_code courses.course_code%TYPE;
  v_total_below NUMBER := 0;
BEGIN
  DBMS_OUTPUT.PUT_LINE('COMPUTER SCIENCE COURSE PERFORMANCE REPORT');
  DBMS_OUTPUT.PUT_LINE('==========================================');
 
  OPEN c_cs_courses;
  LOOP
    FETCH c_cs_courses INTO rec;
    EXIT WHEN c_cs_courses%NOTFOUND;
 
v_courses  := v_courses + 1;
 v_enrolled := 0;
 v_graded := 0;
v_sum := 0;
 v_min := NULL;
 v_max := NULL;
 v_avg := NULL;
 v_below := 0;
 

FOR en IN c_enroll(rec.course_id) LOOP
v_enrolled := v_enrolled + 1;
IF en.score IS NOT NULL THEN
v_graded := v_graded + 1;
 v_sum := v_sum + en.score;
 IF v_min IS NULL OR en.score < v_min THEN
v_min := en.score;
END IF;
IF v_max IS NULL OR en.score > v_max THEN
v_max := en.score;
 END IF;
END IF;
END LOOP;
 
IF v_graded > 0 THEN
v_avg := v_sum / v_graded;
END IF;
 
v_label := CASE
WHEN v_graded = 0 THEN 'No results yet'
WHEN v_avg >= 85  THEN 'Strong'
WHEN v_avg >= 75  THEN 'Satisfactory'
ELSE 'Needs Attention'
END;
 
IF v_avg IS NOT NULL AND (v_best_avg IS NULL OR v_avg > v_best_avg) THEN
v_best_avg  := v_avg;
 v_best_code := rec.course_code;
END IF;
 
DBMS_OUTPUT.PUT_LINE('');
DBMS_OUTPUT.PUT_LINE(rec.course_code || ' - ' || rec.course_name);
DBMS_OUTPUT.PUT_LINE('  Instructor: ' || rec.instructor);
DBMS_OUTPUT.PUT_LINE('  Enrolled: ' || v_enrolled || ' of ' || rec.max_students);
DBMS_OUTPUT.PUT_LINE('  Graded: ' || v_graded);
 DBMS_OUTPUT.PUT_LINE('  Min / Max / Avg: ' ||
 NVL(TO_CHAR(v_min), 'n/a') || ' / ' ||
 NVL(TO_CHAR(v_max), 'n/a') || ' / ' || NVL(TO_CHAR(v_avg, 'FM990.00'), 'n/a'));
    DBMS_OUTPUT.PUT_LINE('  Label: ' || v_label);
 

IF v_graded > 0 THEN
DBMS_OUTPUT.PUT_LINE('  Students below the course average:');
FOR en IN c_enroll(rec.course_id) LOOP
IF en.score IS NOT NULL AND en.score < v_avg THEN
v_below := v_below + 1;
DBMS_OUTPUT.PUT_LINE('    - ' || en.full_name || ' (' || en.score || ')');
END IF;
END LOOP;
IF v_below = 0 THEN
DBMS_OUTPUT.PUT_LINE('    (none)');
END IF;
v_total_below := v_total_below + v_below;
END IF;
END LOOP;
CLOSE c_cs_courses;
 
  DBMS_OUTPUT.PUT_LINE('');
  DBMS_OUTPUT.PUT_LINE('==========================================');
  DBMS_OUTPUT.PUT_LINE('SUMMARY');
  DBMS_OUTPUT.PUT_LINE('Courses processed: ' || v_courses);
  IF v_best_code IS NOT NULL THEN
  DBMS_OUTPUT.PUT_LINE('Highest average: ' || v_best_code || ' (' ||
  TO_CHAR(v_best_avg, 'FM990.00') || ')');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Highest average: none (no graded scores)');
  END IF;
  DBMS_OUTPUT.PUT_LINE('Below-average students found: ' || v_total_below);
EXCEPTION
  WHEN OTHERS THEN
    IF c_cs_courses%ISOPEN THEN
      CLOSE c_cs_courses;
    END IF;
    DBMS_OUTPUT.PUT_LINE('Error: ' || SQLERRM);
END;
/


