# Assignment 2: PL/SQL Fundamentals (Variables, Conditions, and Loops)

**Student Name:** Iradukunda Diane  
**Student ID:** 20251SEN123  
**Course Code:** INSY 8311 – Database Development with PL/SQL  
**Institution:** Adventist University of Central Africa (AUCA)  
**Lecturer:** Elie Kayitare  

---

## 1. Technical Approach & Testing Process

For this assignment, I developed and verified all solutions directly inside Oracle SQL Developer, targeting the `XEPDB1` pluggable database container logged in as the `lecturer` user.

### Execution & Verification Steps:
1. **Output Initialization:** Executed `SET SERVEROUTPUT ON;` prior to running any anonymous PL/SQL blocks to enable the printing of `DBMS_OUTPUT.PUT_LINE` messages.
2. **Schema Binding & Type Safety:** Implemented `%TYPE` for individual variable declarations and `%ROWTYPE` for whole-record retrievals. This ensured dynamic schema synchronization with the underlying database tables (`STUDENTS`, `COURSES`, `ENROLLMENTS`, `EMPLOYEES`, and `DEPARTMENTS`).
3. **Data Integrity:** Used `NVL()` to handle `NULL` numerical fields (such as missing sales commissions) and formatted currency, dates, and precision metrics using `TO_CHAR()`, `TRUNC()`, and `ROUND()`.
4. **Validation:** Each PL/SQL block and SQL query was executed independently in SQL Developer to verify script compilation, syntax accuracy, and logical correctness against the dataset.

---

## 2. Multi-Table Join Reflection (Section A Analysis)

In **Task A1(a)**, joining `EMPLOYEES` and `COURSES` directly to `DEPARTMENTS` in a single query would generate a **Cartesian Product Duplicate Effect**.

### Why Direct Joins Fail:
* A single department (such as *Computer Science*) has **16 employees** and offers **10 courses**.
* Performing a direct `JOIN` across `DEPARTMENTS`, `EMPLOYEES`, and `COURSES` simultaneously multiplies every employee row by every course row, producing **160 combined rows** ($16 \times 10$) for that single department.
* Consequently, aggregate functions like `COUNT()` and `SUM(e.salary)` return severely inflated numbers (e.g., calculating 10 times the actual total salary bill).

### Implemented Solution:
To preserve accuracy, I used a `LEFT JOIN` on the `EMPLOYEES` table to aggregate salary metrics while isolating the `COURSES` count using a **correlated subquery**. This approach prevents row multiplication while ensuring departments with zero employees or zero courses still appear with `0` values.

---

## 3. Comparison Analysis: Task E2 (PL/SQL Loop) vs. Task G1 (Set-Based SQL)

Both **Task E2** (procedural cursor with a `WHILE` loop) and **Task G1** (single set-based SQL query) produce identical summary statistics for the Computer Science department:

* **Total Employees:** 16  
* **Total Salary Bill:** RWF 1,147,000  
* **Average Salary:** RWF 71,687.50  
* **High Earners (>75k):** 5  
* **Low Earners (<65k):** 4  
* **Highest Paid Employee:** Amy Professor (RWF 102,000)  

### Practical Recommendation:
In a production database environment, **I would choose Task G1 (Plain SQL)**.

### Technical Justification:
* **Performance Efficiency:** SQL is set-based and executed natively within the database engine kernel. It eliminates the computational overhead of row-by-row context switching between the SQL query engine and the PL/SQL procedural runtime engine.
* **Code Simplicity & Maintainability:** Task G1 accomplishes the aggregate calculation in a clean 10-line query using conditional aggregation (`COUNT(CASE WHEN...)`) and analytical ranking (`KEEP (DENSE_RANK LAST ORDER BY...)`). 
* **Reduced Bug Risk:** Task E2 requires managing cursor state (`OPEN`, `FETCH`, `CLOSE`), boolean status checks (`%FOUND`), and manual loop variables, introducing points where infinite loops or fetch errors can occur if uncaught.
* **When to use PL/SQL:** I would only utilize the **PL/SQL loop (Task E2)** approach if the business requirement demands multi-stage procedural transformations, external API triggers, or complex row-by-row transactional writes that SQL cannot natively process alone.

---

## 4. Lessons Learned

1. **Boolean Printing Constraints:** `DBMS_OUTPUT.PUT_LINE` cannot output scalar `BOOLEAN` types directly. I resolved this by evaluating the boolean condition and mapping the resulting state to a string literal (`'TRUE'` / `'FALSE'`).
2. **PL/SQL Control Flow Rules:** Learned that numeric `FOR` loops automatically manage their counter indices and require the explicit `END LOOP;` closing statement rather than `END FOR;`.
3. **CASE Constructs:** Searched `CASE` statements provide cleaner, more readable conditional structures than deeply nested `IF/ELSIF` blocks, particularly when evaluating pattern-matching expressions (`LIKE`) across string variables.

---

## 5. Challenges Faced & Solutions

* **Syntax Exception in Iterative Loop (PLS-00103):** Encountered a compilation error when closing a numeric `FOR` loop using `END FOR;`.  
  * *Resolution:* Corrected the syntax to standard PL/SQL `END LOOP;`.
* **Database Account Connection (ORA-01017):** Experienced initial authentication failures when connecting to SQL Developer as the `lecturer` account.  
  * *Resolution:* Connected to `XEPDB1` via SQL*Plus as `SYSDBA` using OS authentication, dropped the corrupted user state, and recreated `lecturer` cleanly with explicit table space and session grants.