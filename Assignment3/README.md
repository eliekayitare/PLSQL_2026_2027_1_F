

# Assignment 3: Cursors and Advanced Data Processing

**Course:** INSY 8311 – Database Development with PL/SQL
**Students:** Mpano Benjamin (20251SEN283) and Rwigamaba Irakoze Corban (20251SEN254)
**Branch:** `20251SEN283_20251SEN254_assignment3` 

## 1. What is in this folder

| File | Purpose |
|---|---|
| `20251SEN283_20251SEN254_assignment3.sql` | All tasks (A1 to G1), one block per task, each with its comment header |
| `20251SEN283_20251SEN254_assignment3.pdf` | Report: every query and block with a screenshot of its output, approach, lessons learned, challenges |
| `README.md` | This file: how to run the `.sql` and what we checked |

## 2. Environment

- Database: Oracle Database XE, set up and runs in Docker
- Client used: SQL Developer and VS Code
- Schema: the lab schema in `XEPDB1`, user `lecturer` (STUDENTS, COURSES, ENROLLMENTS, EMPLOYEES, DEPARTMENTS: 50 students, 15 courses, 75 enrollments, 40 employees, 6 departments)

## 3. How to run the .sql file

1. Connect to `XEPDB1` as `lecturer`.
2. Turn on output before running anything, once per session:
   ```sql
   SET SERVEROUTPUT ON;
   ```
3. Run the tasks one at a time, in order (A1, A2, B1, B2, C1, C2, D1, D2, E1, F1, G1).
   - A1 is a plain SQL query that ends with `;`.
   - Every other task is a PL/SQL anonymous block that ends with `/`.
  
4. B1, B2 and F1 change data but end with `ROLLBACK`, so the lab data is the same after they run. They can be re-run safely.
5. B2 is two blocks in the file. The first run uses student 1050 with course 999, the second uses student 1050 with course 105.
6. E1 holds the report name in `v_report`. To produce all four outputs, change the value and run the block again for each case: `'HONOURS'`, `'PROBATION'`, `'NEW_INTAKE'`



## 4. Some assignment answers

**A1: 28 students/records

**A2: why does this approach run one query per course, and which cursor from this assignment would do the same work more efficiently?**
A2 runs one query per course because the FOR loop selects a course ID each time, then runs separate SELECT statements to fetch that course’s details and count its enrollments. This makes the logic straightforward, but repeats database queries for every course.
The parameterized cursor in D1, c_students_of_course, shows how a cursor can accept a course ID and fetch that course’s related rows. For A2’s specific calculations, a single query grouped by course_id could fetch the course details and enrollment counts for all five courses at once, avoiding repeated queries.


## 5. How we tested

Each one of us run each query to see if they provide the oput reequired in the task description

## 6. Problems we ran into

Errors and typos could arise and we would debug them and fix thme to geet the desired ooutput

## 7. Who did what

We both worked on each question and only had to agree on what to finally write s that each one can understand.
MPANO Benjamin wrote the README file while RWIGAMBA Irakoze Corban made the PDF report