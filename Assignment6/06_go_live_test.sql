SET SERVEROUTPUT ON;
UPDATE enrollments
SET score = score
WHERE score IS NOT NULL;

SELECT enrollment_id, score, grade
FROM enrollments
WHERE score IS NOT NULL
AND grade <> reg_util_pkg.letter_grade(score);

INSERT INTO students (
    student_id,
    first_name,
    last_name,
    email
)
VALUES (
    99998,
    '   jane ',
    ' DOE',
    'Jane.Doe@Email.com'
);
SELECT student_id, first_name, last_name, email, status
FROM students
WHERE student_id = 99998;

BEGIN
    INSERT INTO students (
        student_id,
        first_name,
        last_name,
        email
    )
    VALUES (
        99997,
        'John',
        'Test',
        'johnexample.com'
    );

    DBMS_OUTPUT.PUT_LINE('FAIL: Invalid email was accepted');

EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
            DBMS_OUTPUT.PUT_LINE('PASS: R1 rejected the invalid email');
        ELSE
            DBMS_OUTPUT.PUT_LINE('FAIL: Unexpected error: ' || SQLERRM);
        END IF;
END;
/
BEGIN
    UPDATE students
    SET status = 'Expelled'
    WHERE student_id = 1001;

    DBMS_OUTPUT.PUT_LINE('FAIL: Invalid status was accepted');

EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
            DBMS_OUTPUT.PUT_LINE('PASS: R1 rejected the invalid status');
        ELSE
            DBMS_OUTPUT.PUT_LINE('FAIL: Unexpected error: ' || SQLERRM);
        END IF;
END;
/
INSERT INTO enrollments (
    enrollment_id,
    student_id,
    course_id
)
VALUES (
    99998,
    1010,
    103
);
SELECT enrollment_id,
       student_id,
       course_id,
       enrollment_date,
       status
FROM enrollments
WHERE enrollment_id = 99998;

BEGIN
    INSERT INTO enrollments (
        enrollment_id,
        student_id,
        course_id
    )
    VALUES (
        99996,
        1016,
        110
    );

    DBMS_OUTPUT.PUT_LINE('FAIL: Student with low GPA was allowed');

EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = trg_support_pkg.c_err_gpa_too_low THEN
            DBMS_OUTPUT.PUT_LINE('PASS: R11 rejected the low GPA');
        ELSE
            DBMS_OUTPUT.PUT_LINE('FAIL: Unexpected error: ' || SQLERRM);
        END IF;
END;
/

UPDATE students
SET status = 'Suspended'
WHERE student_id = 1049;
SELECT enrollment_id, student_id, course_id, status
FROM enrollments
WHERE student_id = 1049;

BEGIN
    INSERT INTO enrollments (
        enrollment_id,
        student_id,
        course_id
    )
    VALUES (
        99995,
        1049,
        105
    );

    DBMS_OUTPUT.PUT_LINE('FAIL: Suspended student was allowed to enroll');

EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = trg_support_pkg.c_err_student_not_active THEN
            DBMS_OUTPUT.PUT_LINE('PASS: R3 rejected the suspended student');
        ELSE
            DBMS_OUTPUT.PUT_LINE('FAIL: Unexpected error: ' || SQLERRM);
        END IF;
END;
/

UPDATE courses
SET max_students = 3
WHERE course_id = 115;
SELECT course_id, course_code, max_students
FROM courses
WHERE course_id = 115;

BEGIN
    INSERT INTO enrollments (
        enrollment_id,
        student_id,
        course_id
    )
    VALUES (
        99994,
        1020,
        115
    );

    DBMS_OUTPUT.PUT_LINE('FAIL: Full course accepted another enrollment');

EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = trg_support_pkg.c_err_course_full THEN
            DBMS_OUTPUT.PUT_LINE('PASS: R4 rejected enrollment because course is full');
        ELSE
            DBMS_OUTPUT.PUT_LINE('FAIL: Unexpected error: ' || SQLERRM);
        END IF;
END;
/
BEGIN
    UPDATE courses
    SET max_students = 2
    WHERE course_id = 115;

    DBMS_OUTPUT.PUT_LINE('FAIL: Capacity was reduced below active enrollments');

EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = trg_support_pkg.c_err_capacity_too_low THEN
            DBMS_OUTPUT.PUT_LINE('PASS: R9 prevented capacity reduction');
        ELSE
            DBMS_OUTPUT.PUT_LINE('FAIL: Unexpected error: ' || SQLERRM);
        END IF;
END;
/
UPDATE enrollments
SET score = 87.3
WHERE enrollment_id = 5;
SELECT enrollment_id, score, grade
FROM enrollments
WHERE enrollment_id = 5;

BEGIN
    UPDATE enrollments
    SET score = 105
    WHERE enrollment_id = 5;

    DBMS_OUTPUT.PUT_LINE('FAIL: Invalid score was accepted');

EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = trg_support_pkg.c_err_invalid_score THEN
            DBMS_OUTPUT.PUT_LINE('PASS: R5 rejected the invalid score');
        ELSE
            DBMS_OUTPUT.PUT_LINE('FAIL: Unexpected error: ' || SQLERRM);
        END IF;
END;
/
BEGIN
    UPDATE enrollments
    SET grade = 'A'
    WHERE enrollment_id = 5;

    DBMS_OUTPUT.PUT_LINE('FAIL: Grade was changed without changing score');

EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = trg_support_pkg.c_err_grade_change THEN
            DBMS_OUTPUT.PUT_LINE('PASS: R6 rejected the grade-only change');
        ELSE
            DBMS_OUTPUT.PUT_LINE('FAIL: Unexpected error: ' || SQLERRM);
        END IF;
END;
/
BEGIN
    DELETE FROM courses
    WHERE course_id = 101;

    DBMS_OUTPUT.PUT_LINE('FAIL: Course with enrollments was deleted');

EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = trg_support_pkg.c_err_course_in_use THEN
            DBMS_OUTPUT.PUT_LINE('PASS: R9 prevented course deletion');
        ELSE
            DBMS_OUTPUT.PUT_LINE('FAIL: Unexpected error: ' || SQLERRM);
        END IF;
END;
/
BEGIN
    trg_support_pkg.set_maintenance_mode(TRUE);

    BEGIN
        DELETE FROM enrollments
        WHERE enrollment_id = 75;

        DBMS_OUTPUT.PUT_LINE('FAIL: Delete was allowed during maintenance');

    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_maintenance_mode THEN
                DBMS_OUTPUT.PUT_LINE('PASS: R10 blocked enrollment changes');
            ELSE
                DBMS_OUTPUT.PUT_LINE('FAIL: Unexpected error: ' || SQLERRM);
            END IF;
    END;

    trg_support_pkg.set_maintenance_mode(FALSE);
END;
/
SELECT action, COUNT(*) AS total
FROM enrollment_audit
GROUP BY action
ORDER BY action;
SELECT actions.action,
       COUNT(a.action) AS total
FROM (
    SELECT 'I' AS action FROM dual
    UNION ALL
    SELECT 'U' FROM dual
    UNION ALL
    SELECT 'D' FROM dual
) actions
LEFT JOIN enrollment_audit a
    ON a.action = actions.action
GROUP BY actions.action
ORDER BY actions.action;

BEGIN
    report_pkg.audit_report;
END;
/
ROLLBACK;