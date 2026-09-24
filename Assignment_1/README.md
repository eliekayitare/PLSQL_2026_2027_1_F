# INSY 8311 - Database Development with PL/SQL
## Assignment 1: SQL Mastery

**Student Name:** Mark Rwabuneza

**Student ID:** 28750 

**Institution:** Adventist University of Central Africa (AUCA)  

---

## 1. Project Overview

This assignment validates proficiency in core, set-based relational database querying using Oracle Database 21c/23c (Express Edition / `XEPDB1`). The tasks cover:
- Data filtering, multi-column sorting, and `CASE` conditional expressions.
- Aggregate reporting, `GROUP BY`, and group filtering using `HAVING`.
- Multi-table inner joins, outer joins, self-referential joins, and anti-joins.
- Correlated subqueries and set membership operators (`IN`, `NOT IN`).
- Schema evolution (`ALTER TABLE`), data modification (`UPDATE`, `DELETE`), and database views (`CREATE OR REPLACE VIEW`).
- Analytical window functions (`DENSE_RANK() OVER (...)`).

---

## 2. Directory & Branch Structure

Adhering strictly to the submission guidelines:
- **Dedicated Branch Name:** `28750_Mark_Rwabuneza_assignment1`
- **Folder Location:** All deliverables reside inside the root-level `Assignment1/` folder.

```text
├── Assignment1/
│   ├── 28750_Mark_Rwabuneza_Assignment1.sql
│   ├── 28750_Mark_Rwabuneza_Assignment1.pdf
│   └── READme.md
```

---

## 3. Database Prerequisites & Environment Setup

### Required Tools
- Oracle Database (XE instance with pluggable database `XEPDB1`)
- SQL Client:
  - **Visual Studio Code** with the **Oracle Developer Tools for VS Code (SQL and PL/SQL)** extension, OR
  - **Oracle SQL Developer (Desktop)**, OR
  - **Command-Line SQL\*Plus**

### Connection Parameters
- **Hostname:** `localhost`
- **Port:** `1521`
- **Service Name:** `XEPDB1`
- **Username:** `lecturer`
- **Password:** `AUCA2025`

---

## 4. Step-by-Step Execution Guide

### Step 1: Running the Assignment Script

#### Option A: Inside Visual Studio Code
1. Open the project folder in VS Code.
2. Ensure the Oracle Database Extension is connected to `XEPDB1` as user `lecturer`.
3. Open `Assignment1/28750_Mark_Rwabuneza_Assignment1.sql`.
4. Run queries selectively via `Ctrl + Enter` (Windows/Linux) or `Cmd + Enter` (macOS) to view live results in the Results Grid.

#### Option B: Inside Oracle SQL Developer
1. Launch SQL Developer and connect using the `lecturer_xepdb1` profile.
2. Select **File > Open** and load the `.sql` script.
3. Highlight any query block and press `Ctrl + Enter`.
4. To run all tasks continuously as a batch script, press `F5` (**Run Script**).

#### Option C: Running via SQL\*Plus Terminal
Navigate to the directory in terminal and execute:
```bash
sqlplus lecturer/AUCA2025@//localhost:1521/XEPDB1
```
Then execute:
```sql
@28750_Mark_Rwabuneza_Assignment1.sql
```
---

## 5. Git Version Control Workflow

1. Check current branch:
   ```bash
   git status
   git branch
   ```
2. Stage and commit changes incrementally:
   ```bash
   git add Assignment1/
   git commit -m "Add Section A-F queries, verification log, and documentation"
   ```
3. Push to your dedicated branch on the class repository:
   ```bash
   git push -u origin 28750_Mark_Rwabuneza_assignment1
   ```
*(Do NOT push directly to `main` or merge via pull request).*