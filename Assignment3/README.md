# Assignment 3: Cursors and Advanced Data Processing
**Course:** INSY 8311 – Database Development with PL/SQL  
**Department:** Department of Information Technology  
**Institution:** Adventist University of Central Africa (AUCA)  

---

## Group Members
* **Student 1:** Dushimimana Rukundo Bless | **ID:** 20251SEN476  
* **Student 2:** Nurssah ufitinema | **ID:** 29584  
* **Dedicated Branch Name:** 20251SEN476_29584_assignment3  

---

## How to Run the Script

Follow these steps to execute the queries against your database instance:

### Step 1: Connect to the Database
Open your SQL Developer or command terminal and log into your configuration schema:
```sql
sqlplus lecturer/AUCA2025@localhost:1521/XEPDB1
```

### Step 2: Enable Console Output
Before running any PL/SQL block, run the following line in your worksheet so that `DBMS_OUTPUT` results print on your screen:
```sql
SET SERVEROUTPUT ON;
```

### Step 3: Run the Code blocks
* Open the `.sql` script file inside your SQL Developer worksheet.
* Select the specific task block you want to check and execute it (`Ctrl + Enter`).
* For tasks that update or delete data (**B1**, **B2**, and **F1**), a `ROLLBACK` statement is already written at the end of the blocks to keep the table data original for other questions.

---

## Answers to Theoretical Assignment Questions

### Task A1 Summary
* **Result Set:** Our plain SQL query successfully processed the enrollments table and returned **[Insert the number of rows you see when you run it, e.g., 5]** students who have an average score of 85 or above with at least one graded course.

### Task A2 Question: Multi-Query Loops vs. Explicit Cursors
* **Why it runs one query per course:** The numeric loop goes from 101 to 115 one step at a time. Because the `SELECT INTO` statement is placed inside this loop body, the database engine is forced to open, execute, and compile a query 15 separate times.
* **Alternative Efficiency:** An **Explicit Cursor** or a **Cursor FOR Loop** would be much more efficient. Instead of running 15 separate database hits, it pulls the data using a single join query layout, saving system resources and reducing context switches.

### Task B2 Question: Why `SQL%ISOPEN` Always Returns FALSE
* **Explanation:** An implicit cursor handles its own lifecycle automatically. When an `UPDATE` or `DELETE` statement runs, Oracle opens the cursor, processes the rows, and automatically closes the cursor immediately after finishing the statement. Since it is already closed by the time the next line runs, `SQL%ISOPEN` will always evaluate to `FALSE`.

### Task F1 Question: `FOR UPDATE` Protections and Lock Durations
* **Explanation:** The `FOR UPDATE` clause places an exclusive row-level lock on the records selected by the cursor. This protects data integrity by stopping other concurrent users or database sessions from updating or reading uncommitted changes on those specific rows while your script recalculates the metrics.
* **Lock Release:** These row locks are safely held throughout the transaction and are only released when a definitive **`COMMIT`** or **`ROLLBACK`** statement is executed.

---

## Reflections on Assignment Challenges

* **Resetting Variables in Nested Loops:** In Task G1, we initially noticed that data figures were incorrect because the minimum, maximum, and average values from the first course were bleeding into the next course calculation. We fixed this by explicitly resetting our accumulator variables back to `0` (and baselines like `999` and `-999` for limits) at the start of each course loop iteration.
* **Typing Cursor Parameters:** In Task D2, passing plain string parameters caused compilation mismatch errors depending on the data size. We learned to strongly type our cursor parameters using the table columns (`employees.department%TYPE`), which cleared the errors instantly.
* **The Two-Pass Approach for Averages:** In Task G1, we found out we could not easily print the names of students scoring below the class average while calculating the average at the same time. To solve this, we used a two-pass approach: the first pass calculates the average score for the course, and the second pass checks the student list again to print the names falling below that average.
