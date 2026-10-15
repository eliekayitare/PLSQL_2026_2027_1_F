--TASK A1: SQL - Students with Average Score >= 85
--Student:Musabwa Kagisha Jemuel && Mugisha Ismael | ID:20251SEN172 && 20251SEN180


SET SERVEROUTPUT ON;

SELECT 
    s.first_name || ' ' || s.last_name AS full_name,
    COUNT(e.score) AS graded_courses,
    ROUND(AVG(e.score), 1) AS avg_score,
    MAX(e.score) AS highest_score,
    RANK() OVER (ORDER BY AVG(e.score) DESC) AS rank
FROM STUDENTS s
JOIN ENROLLMENTS e ON s.student_id = e.student_id
WHERE e.score IS NOT NULL
GROUP BY s.student_id, s.first_name, s.last_name
HAVING AVG(e.score) >= 85
ORDER BY rank;


--TASK A2: Numeric FOR Loop with SELECT INTO and %TYPE
--Student:Musabwa Kagisha Jemuel && Mugisha Ismael | ID:20251SEN172 && 20251SEN180


SET SERVEROUTPUT ON;

DECLARE
    v_course_code   COURSES.course_code%TYPE;
    v_credits       COURSES.credits%TYPE;
    v_max_students  COURSES.max_students%TYPE;
    v_enrolled      NUMBER;
    v_fill_rate     NUMBER;
    v_label         VARCHAR2(20);
    v_low_count     NUMBER := 0;
    v_mod_count     NUMBER := 0;
    v_high_count    NUMBER := 0;
BEGIN
    FOR v_course_id IN 101..115 LOOP
        BEGIN
            -- Get course details
            SELECT course_code, credits, max_students
            INTO v_course_code, v_credits, v_max_students
            FROM COURSES
            WHERE course_id = v_course_id;

            -- Get enrollment count
            SELECT COUNT(*)
            INTO v_enrolled
            FROM ENROLLMENTS
            WHERE course_id = v_course_id;

            -- Calculate fill rate
            IF v_max_students > 0 THEN
                v_fill_rate := ROUND((v_enrolled / v_max_students) * 100, 1);
            ELSE
                v_fill_rate := 0;
            END IF;

            -- Label with CASE
            v_label := CASE
                WHEN v_fill_rate < 20 THEN 'Low Demand'
                WHEN v_fill_rate < 50 THEN 'Moderate Demand'
                ELSE 'High Demand'
            END;

            -- Count labels with IF
            IF v_label = 'Low Demand' THEN
                v_low_count := v_low_count + 1;
            ELSIF v_label = 'Moderate Demand' THEN
                v_mod_count := v_mod_count + 1;
            ELSE
                v_high_count := v_high_count + 1;
            END IF;

            DBMS_OUTPUT.PUT_LINE(
                v_course_code || ' | Credits: ' || v_credits ||
                ' | Enrolled: ' || v_enrolled ||
                ' | Fill Rate: ' || v_fill_rate || '%' ||
                ' | ' || v_label
            );
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                DBMS_OUTPUT.PUT_LINE('Course ' || v_course_id || ' not found.');
        END;
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('---');
    DBMS_OUTPUT.PUT_LINE('Low Demand: ' || v_low_count);
    DBMS_OUTPUT.PUT_LINE('Moderate Demand: ' || v_mod_count);
    DBMS_OUTPUT.PUT_LINE('High Demand: ' || v_high_count);
END;
/


--TASK B1: Implicit Cursor 
--Student:Musabwa Kagisha Jemuel && Mugisha Ismael | ID:20251SEN172 && 20251SEN180


SET SERVEROUTPUT ON;

BEGIN
    
    UPDATE ENROLLMENTS
    SET status = 'Completed'
    WHERE score IS NOT NULL
      AND course_id IN (
          SELECT course_id
          FROM COURSES
          WHERE department = 'Mathematics'
      );

    
    IF SQL%FOUND THEN
        DBMS_OUTPUT.PUT_LINE(SQL%ROWCOUNT || ' enrollment(s) marked as Completed');
    ELSE
        DBMS_OUTPUT.PUT_LINE('No enrollments updated');
    END IF;

  
    ROLLBACK;
    DBMS_OUTPUT.PUT_LINE('Changes rolled back');
END;
/


--TASK B2: Implicit Cursor 
--Student: Musabwa Kagisha Jemuel && Mugisha Ismael | ID:20251SEN172 && 20251SEN180


SET SERVEROUTPUT ON;

DECLARE
    v_student_id  ENROLLMENTS.student_id%TYPE := 1050;
    v_course_id   ENROLLMENTS.course_id%TYPE;
BEGIN
    
    v_course_id := 999;

    DELETE FROM ENROLLMENTS
    WHERE student_id = v_student_id
      AND course_id = v_course_id;

    IF SQL%NOTFOUND THEN
        DBMS_OUTPUT.PUT_LINE('No enrollment found for student ' ||
                             v_student_id || ' in course ' || v_course_id);
    ELSE
        DBMS_OUTPUT.PUT_LINE('Enrollment removed');
    END IF;

    ROLLBACK;

    v_course_id := 105;

    DELETE FROM ENROLLMENTS
    WHERE student_id = v_student_id
      AND course_id = v_course_id;

    IF SQL%NOTFOUND THEN
        DBMS_OUTPUT.PUT_LINE('No enrollment found for student ' ||
                             v_student_id || ' in course ' || v_course_id);
    ELSE
        DBMS_OUTPUT.PUT_LINE('Enrollment removed');
    END IF;

    ROLLBACK;
END;
/


--TASK C1: Explicit Cursor with OPEN-FETCH-CLOSE
--Student:Musabwa Kagisha Jemuel && Mugisha Ismael | ID: 20251SEN172 && 20251SEN180


SET SERVEROUTPUT ON;

DECLARE
    CURSOR c_students IS
        SELECT student_id, first_name || ' ' || last_name AS full_name,
               email, gpa
        FROM STUDENTS
        WHERE enrollment_date = DATE '2024-09-01'
        ORDER BY gpa DESC;

    v_student  c_students%ROWTYPE;
    v_counter  NUMBER := 0;
BEGIN
    OPEN c_students;

    LOOP
        FETCH c_students INTO v_student;
        EXIT WHEN c_students%NOTFOUND;

        v_counter := v_counter + 1;
        DBMS_OUTPUT.PUT_LINE(
            v_counter || '. ' || v_student.full_name ||
            ' (' || v_student.student_id || ') | ' ||
            v_student.email || ' | GPA ' || v_student.gpa
        );
    END LOOP;

    CLOSE c_students;

EXCEPTION
    WHEN OTHERS THEN
        IF c_students%ISOPEN THEN
            CLOSE c_students;
        END IF;
        RAISE;
END;
/


--TASK C2: Cursor Attributes 
--Student:Musabwa Kagisha Jemuel && Mugisha Ismael | ID:20251SEN172 && 20251SEN180


SET SERVEROUTPUT ON;

DECLARE
    CURSOR c_emp IS
        SELECT employee_id, first_name || ' ' || last_name AS full_name, salary
        FROM EMPLOYEES
        ORDER BY salary DESC;

    v_emp  c_emp%ROWTYPE;
BEGIN
    IF c_emp%ISOPEN THEN
        DBMS_OUTPUT.PUT_LINE('Cursor is OPEN');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Cursor is CLOSED');
    END IF;

    OPEN c_emp;

    IF c_emp%ISOPEN THEN
        DBMS_OUTPUT.PUT_LINE('Cursor is OPEN');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Cursor is CLOSED');
    END IF;

    LOOP
        FETCH c_emp INTO v_emp;
        EXIT WHEN c_emp%NOTFOUND OR c_emp%ROWCOUNT > 5;

        DBMS_OUTPUT.PUT_LINE(
            c_emp%ROWCOUNT || '. ' || v_emp.full_name ||
            ' | Salary: ' || v_emp.salary
        );
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('Rows fetched: ' || c_emp%ROWCOUNT);

    CLOSE c_emp;

    IF c_emp%ISOPEN THEN
        DBMS_OUTPUT.PUT_LINE('Cursor is OPEN');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Cursor is CLOSED');
    END IF;

EXCEPTION
    WHEN OTHERS THEN
        IF c_emp%ISOPEN THEN CLOSE c_emp; END IF;
        RAISE;
END;
/


--TASK D1: Cursor FOR Loop with Parameter - Course Roster
--Student:Musabwa Kagisha Jemuel && Mugisha Ismael | ID:20251SEN172 && 20251SEN180


SET SERVEROUTPUT ON;

DECLARE
    CURSOR c_roster(p_course_id COURSES.course_id%TYPE) IS
        SELECT s.first_name || ' ' || s.last_name AS full_name,
               e.score, e.grade
        FROM ENROLLMENTS e
        JOIN STUDENTS s ON s.student_id = e.student_id
        WHERE e.course_id = p_course_id
        ORDER BY e.score DESC NULLS LAST;

    v_course_name  COURSES.course_name%TYPE;
    v_total        NUMBER;
    v_graded       NUMBER;
    v_avg          NUMBER;
BEGIN
    FOR v_course_id IN 101..115 LOOP
        -- Only process 101, 103, 110
        IF v_course_id IN (101, 103, 110) THEN
            BEGIN
                SELECT course_name
                INTO v_course_name
                FROM COURSES
                WHERE course_id = v_course_id;

                DBMS_OUTPUT.PUT_LINE('=== Course ' || v_course_id ||
                                     ': ' || v_course_name || ' ===');

                v_total  := 0;
                v_graded := 0;
                v_avg    := 0;

                FOR r IN c_roster(v_course_id) LOOP
                    v_total := v_total + 1;

                    IF r.score IS NULL THEN
                        DBMS_OUTPUT.PUT_LINE('  ' || r.full_name ||
                                             ' | Not graded');
                    ELSE
                        v_graded := v_graded + 1;
                        v_avg := v_avg + r.score;
                        DBMS_OUTPUT.PUT_LINE('  ' || r.full_name ||
                                             ' | Score: ' || r.score ||
                                             ' | Grade: ' || r.grade);
                    END IF;
                END LOOP;

                IF v_total = 0 THEN
                    DBMS_OUTPUT.PUT_LINE('  No students enrolled');
                ELSE
                    IF v_graded > 0 THEN
                        v_avg := ROUND(v_avg / v_graded, 1);
                    ELSE
                        v_avg := 0;
                    END IF;

                    DBMS_OUTPUT.PUT_LINE('  Total: ' || v_total ||
                                         ' | Graded: ' || v_graded ||
                                         ' | Avg: ' || v_avg);
                END IF;

                DBMS_OUTPUT.PUT_LINE('');
            EXCEPTION
                WHEN NO_DATA_FOUND THEN
                    DBMS_OUTPUT.PUT_LINE('Course ' || v_course_id || ' not found.');
            END;
        END IF;
    END LOOP;
END;
/


--TASK D2: Nested Cursor FOR Loops 
--Student:Musabwa Kagisha Jemuel && Mugisha Ismael | ID: 20251SEN172 && 20251SEN180

DECLARE
    CURSOR C_ABOVE_AVG(P_DEPARTMENT DEPARTMENTS.DEPARTMENT_NAME%TYPE, P_MIN_SALARY NUMBER) IS
        SELECT FIRST_NAME || ' ' || LAST_NAME AS FULL_NAME, SALARY
        FROM EMPLOYEES
        WHERE DEPARTMENT = P_DEPARTMENT
          AND SALARY > P_MIN_SALARY
        ORDER BY SALARY DESC;

    V_AVG_SALARY NUMBER;
    V_DEPT_COUNT NUMBER;
    V_TOTAL_LISTED NUMBER := 0;

BEGIN
    FOR V_DEPT IN (
        SELECT DEPARTMENT_NAME
        FROM DEPARTMENTS
        ORDER BY DEPARTMENT_NAME
    ) LOOP

        SELECT COUNT(*), NVL(AVG(SALARY), 0)
        INTO V_DEPT_COUNT, V_AVG_SALARY
        FROM EMPLOYEES
        WHERE DEPARTMENT = V_DEPT.DEPARTMENT_NAME;

        DBMS_OUTPUT.PUT_LINE(
            '===== ' || V_DEPT.DEPARTMENT_NAME ||
            ' (AVG SALARY: ' || ROUND(V_AVG_SALARY, 2) || ') ====='
        );

        IF V_DEPT_COUNT = 0 THEN
            DBMS_OUTPUT.PUT_LINE('NO STAFF IN THIS DEPARTMENT');
        ELSE
            FOR V_EMP IN C_ABOVE_AVG(V_DEPT.DEPARTMENT_NAME, V_AVG_SALARY) LOOP
                DBMS_OUTPUT.PUT_LINE(
                    V_EMP.FULL_NAME ||
                    ' | SALARY: ' || V_EMP.SALARY ||
                    ' | ABOVE AVG BY: ' ||
                    ROUND(V_EMP.SALARY - V_AVG_SALARY, 2)
                );

                V_TOTAL_LISTED := V_TOTAL_LISTED + 1;
            END LOOP;
        END IF;

        DBMS_OUTPUT.PUT_LINE(' ');
    END LOOP;

    DBMS_OUTPUT.PUT_LINE(
        'TOTAL EMPLOYEES LISTED: ' || V_TOTAL_LISTED
    );
END;
/
--TASK E1: Cursor Variable (SYS_REFCURSOR) 
--Student:Musabwa Kagisha Jemuel && Mugisha Ismael | ID:20251SEN172 && 20251SEN180

SET SERVEROUTPUT ON;

DECLARE
    v_cursor      SYS_REFCURSOR;
    v_report      VARCHAR2(20) := 'HONOURS';  -- Change to PROBATION, NEW_INTAKE, OTHER

    v_student_id  STUDENTS.student_id%TYPE;
    v_full_name   VARCHAR2(100);
    v_gpa         STUDENTS.gpa%TYPE;
    v_enroll_date STUDENTS.enrollment_date%TYPE;
BEGIN
    IF v_report = 'HONOURS' THEN
        OPEN v_cursor FOR
            SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
            FROM STUDENTS
            WHERE gpa >= 3.7
            ORDER BY gpa DESC;

    ELSIF v_report = 'PROBATION' THEN
        OPEN v_cursor FOR
            SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
            FROM STUDENTS
            WHERE gpa < 3.0
            ORDER BY gpa ASC;

    ELSIF v_report = 'NEW_INTAKE' THEN
        OPEN v_cursor FOR
            SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
            FROM STUDENTS
            WHERE enrollment_date >= DATE '2024-09-01'
            ORDER BY enrollment_date DESC;

    ELSE
        DBMS_OUTPUT.PUT_LINE('Unknown report type');
        RETURN;
    END IF;

    DBMS_OUTPUT.PUT_LINE('Report: ' || v_report);

    LOOP
        FETCH v_cursor INTO v_student_id, v_full_name, v_gpa, v_enroll_date;
        EXIT WHEN v_cursor%NOTFOUND;

        DBMS_OUTPUT.PUT_LINE(
            v_student_id || ' | ' || v_full_name ||
            ' | GPA: ' || v_gpa ||
            ' | Enrolled: ' || TO_CHAR(v_enroll_date, 'YYYY-MM-DD')
        );
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('Row count: ' || v_cursor%ROWCOUNT);
    CLOSE v_cursor;

EXCEPTION
    WHEN OTHERS THEN
        IF v_cursor%ISOPEN THEN CLOSE v_cursor; END IF;
        RAISE;
END;
/


--TASK F1: FOR UPDATE and WHERE CURRENT OF - Score Curve
--Student:Musabwa Kagisha Jemuel && Mugisha Ismael| ID:20251SEN172 && 20251SEN180


SET SERVEROUTPUT ON;

DECLARE
    CURSOR c_curve IS
        SELECT student_id, score, grade
        FROM ENROLLMENTS
        WHERE course_id = 101
          AND score IS NOT NULL
          AND score < 80
        FOR UPDATE OF score, grade;

    v_new_score  NUMBER;
    v_new_grade  VARCHAR2(2);
    v_count      NUMBER := 0;
BEGIN
    FOR r IN c_curve LOOP
        v_new_score := LEAST(r.score + 3, 100);

        v_new_grade := CASE
            WHEN v_new_score >= 90 THEN 'A'
            WHEN v_new_score >= 80 THEN 'B'
            WHEN v_new_score >= 70 THEN 'C'
            WHEN v_new_score >= 60 THEN 'D'
            ELSE 'F'
        END;

        UPDATE ENROLLMENTS
        SET score = v_new_score,
            grade = v_new_grade
        WHERE CURRENT OF c_curve;

        v_count := v_count + 1;

        DBMS_OUTPUT.PUT_LINE(
            'Student ' || r.student_id || ': ' ||
            r.score || ' (' || r.grade || ') -> ' ||
            v_new_score || ' (' || v_new_grade || ')'
        );
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('Enrollments curved: ' || v_count);

    ROLLBACK;

EXCEPTION
    WHEN OTHERS THEN
        IF c_curve%ISOPEN THEN CLOSE c_curve; END IF;
        ROLLBACK;
        RAISE;
END;
/
