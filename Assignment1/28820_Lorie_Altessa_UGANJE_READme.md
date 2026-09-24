# Assignment 1: SQL Mastery — Lorie Altessa UGANJE (28820)

- **Student:** UGANJE Lorie Altessa — 28820
- **Branch:** `28820_lorie_altessa_uganje_assignment1`
- **Database:** Oracle Database 21c XE (pluggable database `XEPDB1`)
- **Tool:** Oracle SQL Developer extension for VS Code (Oracle SQL Developer desktop also works)

## Files

| File | Description |
|---|---|
| `28820_Lorie_Altessa_UGANJE_assignment1.sql` | All answers (Sections A–F), one query per question |
| `28820_Lorie_Altessa_UGANJE_Assignment1_Report.pdf` | Report with code, output screenshots and explanations |
| `READme.md` | This file — how to run the queries |

## How to Run the SQL Queries

### Step 1 — Install the requirements
1. Install **Oracle Database 21c XE** and make sure the database service is running.
2. Install **VS Code** with the **Oracle SQL Developer extension** (or install Oracle SQL Developer desktop).

### Step 2 — Get the files
```bash
git clone https://github.com/eliekayitare/PLSQL_2026_2027_1_F.git
cd PLSQL_2026_2027_1_F
git checkout 28820_lorie_altessa_uganje_assignment1
```
The SQL file is in the `Assignment1/` folder.

### Step 3 — Connect to the database
Create a new connection in SQL Developer with:

| Setting | Value |
|---|---|
| Hostname | `localhost` |
| Port | `1521` |
| Service name | `XEPDB1` |
| Username / Password | your schema user (the one that owns the assignment tables) |

Click **Test**, then **Connect**.

### Step 4 — Create the tables and data (do this first)
The assignment file **does not create any tables**. Before running it, run the setup script provided with the assignment. It creates and fills these 5 tables:

| Table | Rows |
|---|---|
| `STUDENTS` | 50 |
| `COURSES` | 15 |
| `ENROLLMENTS` | 75 |
| `EMPLOYEES` | 40 |
| `DEPARTMENTS` | 6 |

Check that the setup worked:
```sql
SELECT COUNT(*) FROM students;     -- expected 50
SELECT COUNT(*) FROM enrollments;  -- expected 75
```

### Step 5 — Open and run the assignment file
1. Open `Assignment1/28820_Lorie_Altessa_UGANJE_assignment1.sql` in the SQL worksheet connected in Step 3.
2. Choose one of these:
   - **Run one query:** put the cursor inside a query and press **Ctrl + Enter**. The result appears in the Query Result tab.
   - **Run the whole file:** press **F5** (Run Script). Every result appears in the Script Output tab.
3. Run the sections **in order (A → F)**. Each question is labelled in the file (for example, `-----------A1-----------`).

### Step 6 — Be careful with Section E (it changes data)
Sections A–D and F only read data. **Section E changes the database:**

| Question | Statement | What it changes |
|---|---|---|
| E1 | `ALTER TABLE` | Adds the `advisor_id` column and a foreign key to `students`. **Fails if run twice** because the column already exists. |
| E2 | `UPDATE` | Raises Engineering salaries by 5%. **Each extra run adds another 5%.** |
| E3 | `SELECT` then `DELETE` | Run the `SELECT` first to preview the rows, then run the `DELETE` to remove them. |
| E4 | `CREATE OR REPLACE VIEW` | Creates the `honor_roll` view. It is safe to rerun. |

The file contains no `COMMIT`. To make the E2/E3 changes permanent, run `COMMIT;`. To undo them instead, run `ROLLBACK;`. E1 and E4 are DDL statements, and Oracle commits them automatically.

**To start over**, run the setup script from Step 4 again. That resets the tables to the original data.

### Step 7 — Check your results
Your results should match the screenshots in the PDF report. Some quick checks:

| Question | Expected result |
|---|---|
| A1 | 25 rows |
| A3 | 50 rows |
| B2 | 15 rows |
| B5 | Highest GPA 3.9, lowest 2.7, average 3.39 |
| C4 | 3 students (Jack Anderson, Paul Thompson, Nick Roberts) |
| D1 | 9 students |
| D4 | 0 rows (every course has at least one enrollment) |
| E2 | `6 rows updated.` |
| F1 | 50 rows |

> **Note:** Your results after Section E can differ if E2 or E3 was run more than once. Reset the tables with Step 4 and run everything again.

## Troubleshooting

| Error | Cause | Fix |
|---|---|---|
| `ORA-00942: table or view does not exist` | Setup script not run, or connected as the wrong user | Do Step 4, and check your connection user |
| `ORA-01430: column being added already exists` | E1 was already run | Skip E1, or reset the tables (Step 4) |
| `ORA-12514` / connection refused | Wrong service name, or the database is stopped | Use service `XEPDB1` and start the Oracle XE service |
