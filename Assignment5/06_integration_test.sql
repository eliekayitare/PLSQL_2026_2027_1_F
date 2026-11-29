SET SERVEROUTPUT ON
SET LINESIZE 200
SET PAGESIZE 50
SELECT COUNT(*) AS enrollments_before
FROM enrollments;
SELECT COUNT(*) AS log_rows_before
FROM registrar_log;
SELECT status AS student_1049_status_before
FROM students
WHERE student_id = 1049;
SELECT max_students AS course_115_max_before
FROM courses
WHERE course_id = 115;
UPDATE students
SET status = 'Suspended'
WHERE student_id = 1049;
UPDATE courses
SET max_students = 3
WHERE course_id = 115;
DECLARE v_msg VARCHAR2(200);
v_old NUMBER;
v_new NUMBER;
v_enr NUMBER;
v_score_before NUMBER;
v_score_after NUMBER;
BEGIN registrar_pkg.reset_session;
registrar_pkg.enroll_student(1010, 103, v_msg);
DBMS_OUTPUT.PUT_LINE('P1   ' || v_msg);
registrar_pkg.enroll_student(1001, 'CS101', v_msg);
DBMS_OUTPUT.PUT_LINE('P2   ' || v_msg);
registrar_pkg.enroll_student(1016, 'CS501', v_msg);
DBMS_OUTPUT.PUT_LINE('P3   ' || v_msg);
registrar_pkg.enroll_student(1049, 104, v_msg);
DBMS_OUTPUT.PUT_LINE('P4   ' || v_msg);
registrar_pkg.enroll_student(1020, 'ENG101', v_msg);
DBMS_OUTPUT.PUT_LINE('P5   ' || v_msg);
registrar_pkg.enroll_student(1030, 'XX999', v_msg);
DBMS_OUTPUT.PUT_LINE('P6   ' || v_msg);
DBMS_OUTPUT.PUT_LINE(
    'P7   seats_left(103) = ' || reg_util_pkg.seats_left(103) || ' | seats_left(''CS202'') = ' || reg_util_pkg.seats_left('CS202')
);
SELECT enrollment_id INTO v_enr
FROM enrollments
WHERE student_id = 1010
    AND course_id = 103;
registrar_pkg.record_score(v_enr, 87.3, v_msg);
DBMS_OUTPUT.PUT_LINE(
    'P8 ' || v_msg || ' (enrollment ' || v_enr || ')'
);
SELECT MAX(score) INTO v_score_before
FROM enrollments
WHERE enrollment_id = 5;
registrar_pkg.record_score(5, 105, v_msg);
SELECT MAX(score) INTO v_score_after
FROM enrollments
WHERE enrollment_id = 5;
DBMS_OUTPUT.PUT_LINE(
    'P9 ' || v_msg || ' | score before = ' || NVL(TO_CHAR(v_score_before), 'NULL') || ', after = ' || NVL(TO_CHAR(v_score_after), 'NULL')
);
registrar_pkg.recalculate_gpa(1010, v_old, v_new);
DBMS_OUTPUT.PUT_LINE(
    'P10  GPA ' || TO_CHAR(v_old, 'FM0.00') || ' -> ' || TO_CHAR(v_new, 'FM0.00')
);
DBMS_OUTPUT.PUT_LINE(
    'P11  1001: ' || reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1001)) || ' | 1010: ' || reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1010))
);
DBMS_OUTPUT.PUT_LINE('P12  session summary:');
registrar_pkg.print_session_summary;
END;
/ ROLLBACK;
SELECT COUNT(*) AS enrollments_after
FROM enrollments;
SELECT COUNT(*) AS log_rows_after
FROM registrar_log;
SELECT status AS student_1049_status_after
FROM students
WHERE student_id = 1049;
SELECT max_students AS course_115_max_after
FROM courses
WHERE course_id = 115;
BEGIN DBMS_OUTPUT.PUT_LINE('After ROLLBACK, before reset_session:');
registrar_pkg.print_session_summary;
END;
/ BEGIN registrar_pkg.reset_session;
DBMS_OUTPUT.PUT_LINE('P13  after reset_session:');
registrar_pkg.print_session_summary;
END;
/ BEGIN -- DBMS_OUTPUT.PUT_LINE(registrar_pkg.can_enroll(1010, 103));
NULL;
END;
/