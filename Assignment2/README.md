# PL/SQL Assignment (Assignment 2)

**Name:** Ineza Ange Promise   
**ID:**29803  
**Course:** Database Development with PL/SQL  
**Branch Name:** 29803_ineza_ange_promise_assignment2
---

## 1. Project Overview
This repository contains the solution for Assignment 2, covering plain SQL recaps, anonymous blocks, variable scope ('%TYPE' and '%ROWTYPE'), conditional statements ('IF/ELSIF/ELSE', 'CASE'), loops ('FOR LOOP', 'WHILE LOOP'), and combined challenge applications.

All scripts were executed and verified against the Oracle database instance ('XEPDB1').

## 2. Technical Approach
**SQL Aggregation & Subqueries:** Used correlated subqueries and 'LEFT JOIN' structures to isolate employee counts from course offerings, avoiding row multiplication issues.  
**Variable Declaration & Scope:** Standardized on dynamic data type anchoring ('%TYPE' and '%ROWTYPE') to maintain runtime compatibility with database schema column changes.   
**Control Structures:** Applied searched 'CASE' statements and 'IF/ELSIF' blocks to handle non-boolean conditions, salary levels, and academic evaluation logic.
**Cursor & Loop Processing:** Implemented explicit cursors paired with 'WHILE' loops for aggregate calculations, and numeric 'FOR' loops for ranged sequence traversals.
 
## 3. SQL Recap Note: Join Multiplying Explanation (Task A1)
Joining both the 'EMPLOYEES'
and 'COURSES' tables directly to the 'DEPARTMENTS' table within a single 'JOIN' query produces a Cartesian product for departments containing multiple courses and employees. 

Because each employee row pairs with every course row for that department, aggregate functions like 'COUNT()', 'SUM()', and 'AVG()' return duplicated and incorrect values. Using a correlated subquery for course counts and a single 'LEFT JOIN' for employees prevents row duplication and ensures accurate metrics.

## 4. Key Lessons Learned
**Dynamic Data Types:** Using '%TYPE' and '%ROWTYPE' prevents variable overflow or conversion errors if column sizes change in the database.
2. **PL/SQL vs. SQL Engine Efficiency:** PL/SQL loops provide procedural flexibility, but set-based SQL queries execute faster due to direct execution inside the database engine without context switching.
3. **Boolean Conversions:** 'DBMS_OUTPUT.PUT_LINE' cannot natively output Boolean variables, requiring explicit string translation ('TRUE'/'FALSE').

## 5. Challenges Faced & Solutions
**Challenge_1:** Handling 'NULL' values in commission percentage calculations during earning estimations.
 *Solution:* Applied the 'NVL()' function ('NVL(commission_pct, 0)') to prevent 'NULL' propagation in arithmetic statements.
**Challenge_2:** Context switching and loop terminations in explicit cursors.
  *Solution:* Ensured 'FETCH' statements were properly placed before and inside 'WHILE c_cursor%FOUND' loops to prevent infinite processing.

