 Assignment 2: PL/SQL Fundamentals

Student Name: Uwase Quesie
Student ID: 29208
Branch: 29208_quesie_uwase_assignment2

 1. A1 README Question
Joining EMPLOYEES and COURSES to DEPARTMENTS in the same query without careful grouping causes a Cartesian product. Because one department has multiple employees and multiple courses, joining them directly multiplies the rows (e.g., 5 employees * 3 courses = 15 rows for that department). This inflates both the total salary bill and the course count. Using a correlated subquery for the courses prevents this multiplication, ensuring accurate aggregates.

 2. Approach and Lessons Learned
*   **Variables (%TYPE and %ROWTYPE):** Using `%TYPE` and `%ROWTYPE` ensured that my variables automatically adapted to the table's data types. It made fetching data with `SELECT INTO` much cleaner.
*   **Conditional Logic:** I practiced `IF/ELSIF/ELSE` for range-based logic and `CASE` for exact-match or complex searches. The `CASE` expression inside `DBMS_OUTPUT.PUT_LINE` was very useful for inline formatting.
*   **Loops:** 
    *   I used a basic `LOOP` with an `EXIT WHEN` condition for the tuition calculator.
    *   For the WHILE loop, I manually opened an explicit cursor and fetched rows until `%FOUND` was false.
    *   The FOR loop was perfect for iterating over a known range of student IDs (1001 to 1010).

## 3. Challenges Faced
*   The most challenging part was the combined challenge (F1). Combining `%ROWTYPE` with an embedded `FOR` loop to calculate department statistics required careful variable management.
*   Formatting the dates and numbers (using `TO_CHAR` and `EXTRACT`) to match the exact sample outputs took a few tries. I also had to adjust the format masks (e.g., `999,999,999`) because the total tuition was larger than expected.
*   I encountered `NO_DATA_FOUND` errors when the specific IDs from the assignment instructions (like course 110 or student 1020) didn't exist in my database. I fixed this by using `MIN(id)` or switching to IDs that I knew existed (like 101 or 1001).