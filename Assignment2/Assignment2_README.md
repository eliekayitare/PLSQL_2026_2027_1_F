# PL/SQL Assignment 2 - Database Implementation & Fundamentals

**Course:** INSY 8311 - PL/SQL Programming (2026-2027)  
**Student Name:** Chance Irene Irakoze  
**Student ID:** 28345  
**Branch:** `28345_irakoze_chance_irene_assignment2`  
**Target Folder:** `Assignment2/`

---

## 1. Overview & Approach

This assignment focuses on practical PL/SQL development covering key database programming concepts including anonymous blocks, variable scope, control structures, explicit cursors, and exception handling.

### Approach:
- **Modular Structure:** Built the submission incrementally in `28345_irakoze_chance_irene_assignment2.sql` inside the `Assignment2/` directory.
- **Human-Readable Documentation:** Used structured header blocks for each task with clear, concise comments explaining the logic without boilerplate.
- **Schema Compatibility:** Ensured all data types leverage `%TYPE` and `%ROWTYPE` attributes for dynamic schema matching against the standard Oracle demonstration schema (employees, departments).

---

## 2. Technical Implementation Summary

### Section A & B: PL/SQL Fundamentals & Data Retrieval
- Declared scalar and composite variables (`%TYPE`, `%ROWTYPE`).
- Retrieved single-row dataset attributes using `SELECT INTO` clauses.
- Applied arithmetic operations to calculate employee bonus multipliers and total compensation.

### Section C: Control Structures
- **IF-THEN-ELSIF:** Categorized employee salaries into structured tiers (`Executive`, `Senior`, `Mid`, `Entry`).
- **CASE Statement:** Implemented department-based bonus allocation rates with dynamic fallback handling.

### Section D: Explicit Cursors & Iteration
- **Cursor FOR Loop:** Iterated over multi-row queries to process department employee logs and aggregate total salary expenditure.
- **Parameterized Cursor:** Built flexible cursor operations passing parameters into manual `OPEN`, `FETCH`, `EXIT WHEN %NOTFOUND`, and `CLOSE` execution blocks.

### Section E: Exception Handling
- **Predefined Exceptions:** Intercepted `NO_DATA_FOUND` and `TOO_MANY_ROWS` runtime conditions gracefully using `SQLERRM` logging.
- **User-Defined Exception:** Enforced minimum wage business constraints, triggering custom application errors via `RAISE_APPLICATION_ERROR(-20001, ...)`.

---

## 3. Testing Process & Challenges Faced

### Testing Process:
1. Enabled DBMS output using `SET SERVEROUTPUT ON`.
2. Tested logic using boundary values (e.g., non-existent employee ID `9999` for `NO_DATA_FOUND` testing, salary of `$1500` against `$2500` threshold for exception validation).
3. Verified clean execution with no syntax or runtime compilation errors.

### Challenges Faced & Lessons Learned:
- **Git Branch Management:** Navigated class repository structure where individual branches host student work without a centralized `main` branch, ensuring work remained strictly within `28345_irakoze_chance_irene_assignment2`.
- **Cursor Management:** Verified proper closure of parameterized cursors in manual loops to avoid resource leaks.
- **Dynamic Data Types:** Learned the importance of using `%TYPE` to avoid runtime precision mismatch errors when database schema column definitions change.
