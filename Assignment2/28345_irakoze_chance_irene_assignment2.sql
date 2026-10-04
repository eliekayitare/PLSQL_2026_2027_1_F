SET SERVEROUTPUT ON;

-- ============================================================================
-- COURSE: INSY 8311 - Database Development with PL/SQL
-- ASSIGNMENT 2: PL/SQL Fundamentals
-- STUDENT: Chance Irene Irakoze | ID: 28345
-- ============================================================================


-- Task A1(a)
SELECT 
    d.department_name,
    d.location,
    COUNT(e.employee_id) AS total_employees,
    NVL(SUM(e.salary), 0) AS total_salary_bill,
    NVL(ROUND(AVG(e.salary), 2), 0) AS avg_salary,
    (SELECT COUNT(*) 
     FROM courses c 
     WHERE c.department = d.department_name) AS total_courses
FROM departments d
LEFT JOIN employees e ON d.department_name = e.department
GROUP BY d.department_name, d.location
ORDER BY total_salary_bill DESC;


-- Task A1(b)
SELECT 
    d.department_name,
    d.budget,
    SUM(e.salary) AS total_salary_bill,
    (SUM(e.salary) - d.budget) AS amount_over_budget
FROM departments d
JOIN employees e ON d.department_name = e.department
GROUP BY d.department_name, d.budget
HAVING SUM(e.salary) > d.budget;

-- Task B1(a)
DECLARE
    v_emp_id       employees.employee_id%TYPE := 101;
    v_first_name   employees.first_name%TYPE;
    v_last_name    employees.last_name%TYPE;
    v_salary       employees.salary%TYPE;
    v_bonus        NUMBER(10, 2);
    v_total_pay    NUMBER(10, 2);
BEGIN
    SELECT first_name, last_name, salary
    INTO v_first_name, v_last_name, v_salary
    FROM employees
    WHERE employee_id = v_emp_id;

    v_bonus := v_salary * 0.10;
    v_total_pay := v_salary + v_bonus;

    DBMS_OUTPUT.PUT_LINE('-------------------------------------------');
    DBMS_OUTPUT.PUT_LINE('EMPLOYEE COMPENSATION DETAILS');
    DBMS_OUTPUT.PUT_LINE('-------------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Employee ID   : ' || v_emp_id);
    DBMS_OUTPUT.PUT_LINE('Full Name     : ' || v_first_name || ' ' || v_last_name);
    DBMS_OUTPUT.PUT_LINE('Base Salary   : $' || TO_CHAR(v_salary, '999,999.00'));
    DBMS_OUTPUT.PUT_LINE('Bonus (10%)   : $' || TO_CHAR(v_bonus, '999,999.00'));
    DBMS_OUTPUT.PUT_LINE('Total Pay     : $' || TO_CHAR(v_total_pay, '999,999.00'));
    DBMS_OUTPUT.PUT_LINE('-------------------------------------------');
END;
/


-- Task B1(b)
DECLARE
    v_dept_rec departments%ROWTYPE;
BEGIN
    SELECT *
    INTO v_dept_rec
    FROM departments
    WHERE ROWNUM = 1;

    DBMS_OUTPUT.PUT_LINE('-------------------------------------------');
    DBMS_OUTPUT.PUT_LINE('DEPARTMENT RECORD DETAILS');
    DBMS_OUTPUT.PUT_LINE('-------------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Department    : ' || v_dept_rec.department_name);
    DBMS_OUTPUT.PUT_LINE('Location      : ' || v_dept_rec.location);
    DBMS_OUTPUT.PUT_LINE('Budget        : $' || TO_CHAR(v_dept_rec.budget, '999,999.00'));
    DBMS_OUTPUT.PUT_LINE('-------------------------------------------');
END;
/
-- Task B1(a)
DECLARE
    v_emp_id       employees.employee_id%TYPE := 101;
    v_first_name   employees.first_name%TYPE;
    v_last_name    employees.last_name%TYPE;
    v_salary       employees.salary%TYPE;
    v_bonus        NUMBER(10, 2);
    v_total_pay    NUMBER(10, 2);
BEGIN
    SELECT first_name, last_name, salary
    INTO v_first_name, v_last_name, v_salary
    FROM employees
    WHERE employee_id = v_emp_id;

    v_bonus := v_salary * 0.10;
    v_total_pay := v_salary + v_bonus;

    DBMS_OUTPUT.PUT_LINE('-------------------------------------------');
    DBMS_OUTPUT.PUT_LINE('EMPLOYEE COMPENSATION DETAILS');
    DBMS_OUTPUT.PUT_LINE('-------------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Employee ID   : ' || v_emp_id);
    DBMS_OUTPUT.PUT_LINE('Full Name     : ' || v_first_name || ' ' || v_last_name);
    DBMS_OUTPUT.PUT_LINE('Base Salary   : $' || TO_CHAR(v_salary, '999,999.00'));
    DBMS_OUTPUT.PUT_LINE('Bonus (10%)   : $' || TO_CHAR(v_bonus, '999,999.00'));
    DBMS_OUTPUT.PUT_LINE('Total Pay     : $' || TO_CHAR(v_total_pay, '999,999.00'));
    DBMS_OUTPUT.PUT_LINE('-------------------------------------------');
END;
/


-- Task B1(b)
DECLARE
    v_dept_rec departments%ROWTYPE;
BEGIN
    SELECT *
    INTO v_dept_rec
    FROM departments
    WHERE ROWNUM = 1;

    DBMS_OUTPUT.PUT_LINE('-------------------------------------------');
    DBMS_OUTPUT.PUT_LINE('DEPARTMENT RECORD DETAILS');
    DBMS_OUTPUT.PUT_LINE('-------------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Department    : ' || v_dept_rec.department_name);
    DBMS_OUTPUT.PUT_LINE('Location      : ' || v_dept_rec.location);
    DBMS_OUTPUT.PUT_LINE('Budget        : $' || TO_CHAR(v_dept_rec.budget, '999,999.00'));
    DBMS_OUTPUT.PUT_LINE('-------------------------------------------');
END;
/


DECLARE
    v_emp_id       employees.employee_id%TYPE := 102;
    v_first_name   employees.first_name%TYPE;
    v_last_name    employees.last_name%TYPE;
    v_salary       employees.salary%TYPE;
    v_tier         VARCHAR2(30);
BEGIN
    SELECT first_name, last_name, salary
    INTO v_first_name, v_last_name, v_salary
    FROM employees
    WHERE employee_id = v_emp_id;

    IF v_salary >= 10000 THEN
        v_tier := 'Executive Level';
    ELSIF v_salary >= 7000 THEN
        v_tier := 'Senior Level';
    ELSIF v_salary >= 4000 THEN
        v_tier := 'Mid Level';
    ELSE
        v_tier := 'Entry Level';
    END IF;

    DBMS_OUTPUT.PUT_LINE('-------------------------------------------');
    DBMS_OUTPUT.PUT_LINE('EMPLOYEE SALARY CLASSIFICATION');
    DBMS_OUTPUT.PUT_LINE('-------------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Employee   : ' || v_first_name || ' ' || v_last_name);
    DBMS_OUTPUT.PUT_LINE('Salary     : $' || TO_CHAR(v_salary, '999,999.00'));
    DBMS_OUTPUT.PUT_LINE('Category   : ' || v_tier);
    DBMS_OUTPUT.PUT_LINE('-------------------------------------------');
END;
/

DECLARE
    v_emp_id       employees.employee_id%TYPE := 101;
    v_first_name   employees.first_name%TYPE;
    v_dept         employees.department%TYPE;
    v_salary       employees.salary%TYPE;
    v_rate         NUMBER(4, 2);
    v_bonus        NUMBER(10, 2);
BEGIN
    SELECT first_name, department, salary
    INTO v_first_name, v_dept, v_salary
    FROM employees
    WHERE employee_id = v_emp_id;

    v_rate := CASE UPPER(v_dept)
        WHEN 'EXECUTIVE' THEN 0.20
        WHEN 'IT'        THEN 0.15
        WHEN 'FINANCE'   THEN 0.12
        WHEN 'SALES'     THEN 0.10
        ELSE 0.05
    END;

    v_bonus := v_salary * v_rate;

    DBMS_OUTPUT.PUT_LINE('-------------------------------------------');
    DBMS_OUTPUT.PUT_LINE('DEPARTMENT BONUS ALLOCATION');
    DBMS_OUTPUT.PUT_LINE('-------------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Employee   : ' || v_first_name);
    DBMS_OUTPUT.PUT_LINE('Department : ' || v_dept);
    DBMS_OUTPUT.PUT_LINE('Bonus Rate : ' || (v_rate * 100) || '%');
    DBMS_OUTPUT.PUT_LINE('Bonus Amt  : $' || TO_CHAR(v_bonus, '999,999.00'));
    DBMS_OUTPUT.PUT_LINE('-------------------------------------------');
END;
/



DECLARE
    CURSOR c_dept_emps IS
        SELECT employee_id, first_name, last_name, salary
        FROM employees
        WHERE UPPER(department) = 'IT'
        ORDER BY salary DESC;

    v_count  NUMBER := 0;
    v_total  NUMBER := 0;
BEGIN
    DBMS_OUTPUT.PUT_LINE('-------------------------------------------');
    DBMS_OUTPUT.PUT_LINE('IT DEPARTMENT EMPLOYEES');
    DBMS_OUTPUT.PUT_LINE('-------------------------------------------');

    FOR r_emp IN c_dept_emps LOOP
        v_count := v_count + 1;
        v_total := v_total + r_emp.salary;
        
        DBMS_OUTPUT.PUT_LINE(RPAD(r_emp.first_name || ' ' || r_emp.last_name, 25) || 
                             ' | Salary: $' || TO_CHAR(r_emp.salary, '999,999.00'));
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('-------------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Total Employees Processed : ' || v_count);
    DBMS_OUTPUT.PUT_LINE('Total Salary Expense      : $' || TO_CHAR(v_total, '999,999.00'));
    DBMS_OUTPUT.PUT_LINE('-------------------------------------------');
END;
/

DECLARE
    CURSOR c_emp_by_dept(p_dept_name VARCHAR2) IS
        SELECT employee_id, first_name, last_name, salary
        FROM employees
        WHERE UPPER(department) = UPPER(p_dept_name);

    v_emp_id     employees.employee_id%TYPE;
    v_first_name employees.first_name%TYPE;
    v_last_name  employees.last_name%TYPE;
    v_salary     employees.salary%TYPE;
    v_target     VARCHAR2(30) := 'Sales';
BEGIN
    DBMS_OUTPUT.PUT_LINE('-------------------------------------------');
    DBMS_OUTPUT.PUT_LINE('FETCHING EMPLOYEES FOR: ' || UPPER(v_target));
    DBMS_OUTPUT.PUT_LINE('-------------------------------------------');

    OPEN c_emp_by_dept(v_target);
    LOOP
        FETCH c_emp_by_dept INTO v_emp_id, v_first_name, v_last_name, v_salary;
        EXIT WHEN c_emp_by_dept%NOTFOUND;

        DBMS_OUTPUT.PUT_LINE('ID: ' || v_emp_id || ' | ' || 
                             RPAD(v_first_name || ' ' || v_last_name, 20) || 
                             ' | $' || TO_CHAR(v_salary, '999,999.00'));
    END LOOP;
    CLOSE c_emp_by_dept;

    DBMS_OUTPUT.PUT_LINE('-------------------------------------------');
END;
/

DECLARE
    v_emp_id       employees.employee_id%TYPE := 9999;
    v_first_name   employees.first_name%TYPE;
    v_last_name    employees.last_name%TYPE;
    v_salary       employees.salary%TYPE;
BEGIN
    DBMS_OUTPUT.PUT_LINE('-------------------------------------------');
    DBMS_OUTPUT.PUT_LINE('TESTING PREDEFINED EXCEPTIONS');
    DBMS_OUTPUT.PUT_LINE('-------------------------------------------');

    SELECT first_name, last_name, salary
    INTO v_first_name, v_last_name, v_salary
    FROM employees
    WHERE employee_id = v_emp_id;

    DBMS_OUTPUT.PUT_LINE('Employee: ' || v_first_name || ' ' || v_last_name);

EXCEPTION
    WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('ERROR: No employee found with ID ' || v_emp_id);
    WHEN TOO_MANY_ROWS THEN
        DBMS_OUTPUT.PUT_LINE('ERROR: Query returned multiple rows instead of a single record.');
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('UNEXPECTED ERROR: ' || SQLERRM);
END;
/

DECLARE
    v_emp_id       employees.employee_id%TYPE := 101;
    v_new_salary   NUMBER(10, 2) := 1500;
    v_min_salary   CONSTANT NUMBER(10, 2) := 2500;

    e_below_min_wage EXCEPTION;
BEGIN
    DBMS_OUTPUT.PUT_LINE('-------------------------------------------');
    DBMS_OUTPUT.PUT_LINE('TESTING USER-DEFINED EXCEPTION');
    DBMS_OUTPUT.PUT_LINE('-------------------------------------------');

    IF v_new_salary < v_min_salary THEN
        RAISE e_below_min_wage;
    END IF;

    UPDATE employees
    SET salary = v_new_salary
    WHERE employee_id = v_emp_id;

    DBMS_OUTPUT.PUT_LINE('Salary successfully updated to: $' || v_new_salary);

EXCEPTION
    WHEN e_below_min_wage THEN
        RAISE_APPLICATION_ERROR(-20001, 'Salary validation failed: Proposed salary $' || 
                                TO_CHAR(v_new_salary) || ' is below minimum threshold of $' || 
                                TO_CHAR(v_min_salary));
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('ERROR: ' || SQLERRM);
END;
/