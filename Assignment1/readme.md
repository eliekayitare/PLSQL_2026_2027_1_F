# Assignment 1

Student: Hirwa Elysee  
Student ID: 29058  
Branch: 29058_hirwa_elysee_assignment1  
Course: Database Development with PL/SQL  

---

### Prerequisites

Before running anything, make sure you have:
* Oracle Database 21c XE installed and running locally
* The pluggable database `XEPDB1` mounted and accessible
* Oracle SQL Developer or VS Code (with the Oracle SQL Developer extension)
* Starter tables created and populated using the script from the course starter PDF

Tables required:
* `STUDENTS`
* `COURSES`
* `ENROLLMENTS`
* `EMPLOYEES`
* `DEPARTMENTS`

---

### Database Connection

Open SQL Developer or VS Code and connect with these details:

| Field | Value |
|---|---|
| Host | localhost |
| Port | 1521 |
| Service Name | XEPDB1 |
| Username | lecturer |
| Password | AUCA2025 |

Test the connection first, then connect.

---

### How to Run

1. Open `29058_Hirwa_Elysee_Assignment1.sql` in SQL Developer or VS Code.
2. Ensure your active connection is pointing to `XEPDB1` under the `lecturer` user.
3. Run queries one by one or execute the full script:
   * **SQL Developer:** Press `Ctrl + Enter` to run the current line/selection, or `F5` to run the whole file.
   * **VS Code:** Right-click and choose **Execute SQL**, or use the run icon on the top right.

---

### Files Included

* `29058_Hirwa_Elysee_Assignment1.sql`  Main SQL script with answers for Sections A to F.
* `29058_Hirwa_Elysee_Assignment1.pdf`  PDF submission with query explanations and output screenshots.
* `README.md`  Setup and run instructions.

---

### Sections

| Section | Topic |
|---|---|
| A | Basic SELECT, string concatenation, CASE, WHERE filtering |
| B | Aggregations (COUNT, AVG, MIN, MAX), GROUP BY, HAVING |
| C | Joins (Inner, Left, Self) |
| D | Subqueries (Single-row, Multi-row, Correlated) |
| E | DDL and DML (ALTER TABLE, UPDATE, DELETE, CREATE VIEW) |
| F | Window functions (RANK() OVER) |

---

### Notes on Section E

Section E modifies data and table structures:
* **E1 (ALTER TABLE):** Adds a column to `STUDENTS`. Running it more than once will throw an error saying the column already exists.
* **E2 (UPDATE):** Updates salaries. Running it multiple times will keep increasing the values.
* **E3 (DELETE):** Deletes rows permanently once committed. Use `ROLLBACK;` if you run it by mistake before committing.
* **E4 (CREATE VIEW):** Running this again fails if the view already exists unless you run `DROP VIEW <view_name>;` first.

Run Section E statements one at a time.

---

### Resetting the Database

If you need a clean slate:
1. Drop the created view and newly added column (or drop all tables).
2. Re-run the starter population script from the course PDF.
3. Re-run `29058_Hirwa_Elysee_Assignment1.sql`.