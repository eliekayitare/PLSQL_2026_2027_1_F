# Assignment 3: Cursors and Advanced Data Processing

- **Students:** UGANJE Lorie Altessa — 28820 | INEMA SENTAMA Laure — 28954
- **Course:** INSY 8311 – Database Development with PL/SQL
- **Branch:** `28820_28954_assignment3`
- **Database:** Oracle Database 21c XE (`XEPDB1`), user `lecturer`
- **Tool:** Oracle SQL Developer extension for VS Code

## Files

| File | Description |
|---|---|
| `28820_28954_assignment3.sql` | All answers (Sections A–G) |
| `28820-28954_Assignment3_report.pdf` | Report with code, output screenshots and explanations |
| `README.md` | How to run the script |

## How to Run

### Step 1 — Install

- Oracle Database 21c XE (service running)
- VS Code with the Oracle SQL Developer extension

### Step 2 — Get the files

```bash
git clone https://github.com/eliekayitare/PLSQL_2026_2027_1_F.git
cd PLSQL_2026_2027_1_F
git checkout 28820_28954_assignment3
```

### Step 3 — Connect

| Setting | Value |
|---|---|
| Hostname | `localhost` |
| Port | `1521` |
| Service name | `XEPDB1` |
| Username | `lecturer` |

Click **Test**, then **Connect**.

### Step 4 — Check the data

The script uses the five tables from the Assignment 1 setup script: `students`, `courses`, `enrollments`, `employees`, `departments`.

```sql
SELECT COUNT(*) FROM students;     -- 50
SELECT COUNT(*) FROM courses;      -- 15
SELECT COUNT(*) FROM enrollments;  -- 70 on our database (brief says 75)
```

### Step 5 — Run the file

Open `Assignment3/28820_28954_assignment3.sql`, then:

- **Whole file:** press **F5**. Output appears in **Script Output**.
- **One task:** select the block from `DECLARE` to its closing `/` and press **F5**. Run `SET SERVEROUTPUT ON;` first in a new session.

### Step 6 — Blocks that change data

| Task | Statement | Effect |
|---|---|---|
| B1 | `UPDATE` | Marks graded Mathematics enrollments `Completed` |
| B2 | `DELETE` | Deletes student 1050's enrollment (course 999, then 105) |
| F1 | `FOR UPDATE` + `WHERE CURRENT OF` | Adds 3 to course 101 scores below 80 |

Each ends with `ROLLBACK`, so the data is unchanged and reruns give the same output.

### Step 7 — Check results

| Task | Expected result |
|---|---|
| A1 | 28 students (Opal Turner, 95.0, rank 1) |
| B2 run 1 | `No enrollment found for student 1050 in course 999` |
| B2 run 2 | `Enrollment removed` |
| C2 | `%ROWCOUNT after loop: 5` |
| E1 run 4 | `Unknown report type` |
| F1 | Students 1008 and 1046 curved, then rolled back |

## Task Answers

**A1:** 28 students have an average of 85 or above, from Opal Turner (95.0) down to Amy King and Leo Jackson (tied rank 27, 85.0).

**A2:** [In your own words: the loop runs 2 SELECT INTO per course (30 queries for 15 courses); one cursor joining COURSES and ENROLLMENTS with GROUP BY would do it in a single query.]

## Notes on the Data

- ENROLLMENTS has 70 rows, not 75.
- Student 1040 (F1 example in the brief) is not in course 101, so F1 curves students 1008 and 1046.
- Some instructor names contain a line feed; G1 replaces it with a space.
- E1 runs four times: `HONOURS`, `PROBATION`, `NEW_INTAKE` and the unknown value `ALUMNI`.

## Testing Steps

[Describe how you tested the script and checked the ROLLBACK blocks.]
