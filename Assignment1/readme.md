## Assignment 1

**Name:** Hirwa Elysee 
**Reg No:** 29058 
**Course:** Database Development with PL/SQL  

---

### Description
SQL solutions covering basic queries, joins, groupings, subqueries, table modifications, and analytical functions.

All queries run on Oracle Database 21c XE using the lecturer account on XEPDB1.

---

### Files
* 29058_Hirwa_Elysee_Assignment1.sql - Complete SQL script containing solutions for Sections A through F.
* README.md - README that demonstrates how to start with the assignment and how it was done.
* 29058_Hirwa_Elysee_Assignment1.pdf - Complete report containing screenshots evidence of the output and explanations for every query.

---

### Content Breakdown
* **Section A:** Basic SELECT, string concatenation, CASE expressions, and WHERE filtering.
* **Section B:** COUNT, AVG, MIN, MAX, GROUP BY, and HAVING.
* **Section C:** Inner, left, and self joins across students, courses, employees, and departments.
* **Section D:** Single-row, multi-row, and correlated subqueries.
* **Section E:** DDL and DML (ALTER TABLE, UPDATE, DELETE, and CREATE VIEW).
* **Section F:** Window function (RANK() OVER).

---

### How to Run
1. Open Oracle SQL Developer (or VS Code with the Oracle extension) and connect to `localhost:1521/XEPDB1` as `lecturer`.
2. Open `Assignment1.sql` and make sure your active connection is set to `lecturer`.
3. To run a single query, place your cursor on it (or highlight it) and press the green button to run it.
4. For Section E (UPDATE and DELETE), review the matching rows first before executing, and use `COMMIT;` to save changes or `ROLLBACK;` if you want to undo them.