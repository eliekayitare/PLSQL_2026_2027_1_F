SET SERVEROUTPUT ON SIZE UNLIMITED;
-- ============================================
-- TASK A1(a): Department Overview
-- ============================================
-- Student: Qketzia Mpole | ID: 29027
-- ============================================
SELECT
    d.department_name,
    d.location,
    COUNT(e.employee_id) AS num_employees,
    NVL(SUM(e.salary), 0) AS total_salary_bill,
    ROUND(NVL(AVG(e.salary), 0), 2) AS avg_salary,
    (
        SELECT COUNT(*)
        FROM COURSES c
        WHERE c.department = d.department_name
    ) AS num_courses
FROM DEPARTMENTS d
LEFT JOIN EMPLOYEES e
    ON d.department_name = e.department
GROUP BY d.department_name, d.location
ORDER BY total_salary_bill DESC;

-- ============================================
-- TASK A1(b): Over-Budget Departments
-- ============================================
-- Student: Qketzia Mpole | ID: 29027
-- ============================================
SELECT
    d.department_name,
    d.budget,
    SUM(e.salary) AS total_salary_bill,
    (SUM(e.salary) - d.budget) AS amount_over_budget
FROM DEPARTMENTS d
JOIN EMPLOYEES e
    ON d.department_name = e.department
GROUP BY d.department_name, d.budget
HAVING SUM(e.salary) > d.budget;
-- ============================================
-- TASK B1: Variables and DBMS_OUTPUT
-- ============================================
-- Student: Qketzia Mpole | ID: 29027
-- ============================================
DECLARE
    v_course_title VARCHAR2(100);
    v_credit_count NUMBER(1);
    v_start_date   DATE := DATE '2024-09-01';
    v_is_heavy     BOOLEAN;
    v_heavy_status VARCHAR2(5);
BEGIN
    -- Pull a real course so the printed values come from the database
    -- rather than being typed in by hand.
    SELECT course_name, credits
    INTO v_course_title, v_credit_count
    FROM COURSES
    WHERE course_id = 101;

    -- BOOLEAN cannot be sent straight to DBMS_OUTPUT, so the flag is
    -- evaluated first and then translated into a printable string.
    v_is_heavy := (v_credit_count >= 3);

    IF v_is_heavy THEN
        v_heavy_status := 'TRUE';
    ELSE
        v_heavy_status := 'FALSE';
    END IF;

    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_title);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credit_count);
    DBMS_OUTPUT.PUT_LINE('Semester Start: ' || TO_CHAR(v_start_date, 'DD-MON-YY'));
    DBMS_OUTPUT.PUT_LINE('Heavy Course: ' || v_heavy_status);
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('Task B1: no course found with course_id = 101 - skipped.');
END;
/

