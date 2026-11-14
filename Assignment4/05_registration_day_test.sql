SET SERVEROUTPUT ON SIZE UNLIMITED
SET PAGESIZE 100
SET LINESIZE 220
SET TAB OFF

DECLARE
  CURSOR c_requests IS
    SELECT 'T1' AS test_id, 1010 AS student_id, 103 AS course_id FROM dual UNION ALL
    SELECT 'T2', 1001, 101 FROM dual UNION ALL
    SELECT 'T3', 1016, 110 FROM dual UNION ALL
    SELECT 'T4', 1049, 104 FROM dual UNION ALL
    SELECT 'T5', 1020, 115 FROM dual UNION ALL
    SELECT 'T6', 9999, 101 FROM dual UNION ALL
    SELECT 'T7', 1030, 999 FROM dual;

  v_message       VARCHAR2(400);
  v_enrollment_id enrollments.enrollment_id%TYPE;
  v_old_gpa       students.gpa%TYPE;
  v_new_gpa       students.gpa%TYPE;
  v_log_start     NUMBER;
  v_count         NUMBER;
BEGIN
  SELECT NVL(MAX(log_id), 0)
  INTO   v_log_start
  FROM   registrar_log;

  UPDATE students
  SET    status = 'Suspended'
  WHERE  student_id = 1049;

  DBMS_OUTPUT.PUT_LINE('Step 1: student 1049 rows updated = ' || SQL%ROWCOUNT);

  UPDATE courses
  SET    max_students = 3
  WHERE  course_id = 115;

  DBMS_OUTPUT.PUT_LINE('Step 1: course 115 rows updated = ' || SQL%ROWCOUNT);

  FOR r_request IN c_requests LOOP
    pr_enroll_student(r_request.student_id, r_request.course_id, v_message);
    DBMS_OUTPUT.PUT_LINE(r_request.test_id || ' ' || v_message);
  END LOOP;

  SELECT enrollment_id
  INTO   v_enrollment_id
  FROM   enrollments
  WHERE  student_id = 1010
    AND  course_id = 103;

  pr_record_score(v_enrollment_id, 87.3, v_message);
  DBMS_OUTPUT.PUT_LINE('T8 ' || v_message);

  pr_record_score(3, 91.2, v_message);
  DBMS_OUTPUT.PUT_LINE('T9 ' || v_message);

  pr_record_score(5, 105, v_message);
  DBMS_OUTPUT.PUT_LINE('T10 ' || v_message);

  pr_record_score(9999, 80, v_message);
  DBMS_OUTPUT.PUT_LINE('T11 ' || v_message);

  pr_recalculate_gpa(1001, v_old_gpa, v_new_gpa);
  DBMS_OUTPUT.PUT_LINE('T12 GPA 1001: ' ||
                       NVL(TO_CHAR(v_old_gpa, 'FM990.00'), 'none') || ' -> ' ||
                       NVL(TO_CHAR(v_new_gpa, 'FM990.00'), 'none'));

  pr_recalculate_gpa(1010, v_old_gpa, v_new_gpa);
  DBMS_OUTPUT.PUT_LINE('T13 GPA 1010: ' ||
                       NVL(TO_CHAR(v_old_gpa, 'FM990.00'), 'none') || ' -> ' ||
                       NVL(TO_CHAR(v_new_gpa, 'FM990.00'), 'none'));

  pr_course_report('Computer Science');

  DBMS_OUTPUT.PUT_LINE('T14 log rows for this run:');

  FOR r_log IN (SELECT action, COUNT(*) AS row_count
                FROM   registrar_log
                WHERE  log_id > v_log_start
                GROUP  BY action
                ORDER  BY CASE action
                            WHEN 'ENROLL' THEN 1
                            WHEN 'ENROLL_REJECTED' THEN 2
                            WHEN 'SCORE' THEN 3
                            WHEN 'SCORE_REJECTED' THEN 4
                            WHEN 'GPA_UPDATE' THEN 5
                          END) LOOP
    DBMS_OUTPUT.PUT_LINE('    ' || RPAD(r_log.action, 20) || r_log.row_count);
  END LOOP;

  DBMS_OUTPUT.PUT_LINE('Object status:');

  FOR r_object IN (SELECT object_name, object_type, status
                   FROM   user_objects
                   WHERE  object_type IN ('FUNCTION', 'PROCEDURE')
                     AND  object_name IN ('FN_LETTER_GRADE', 'FN_STUDENT_NAME',
                                          'FN_SEATS_LEFT', 'FN_STUDENT_AVERAGE',
                                          'FN_CAN_ENROLL', 'PR_LOG_ACTION',
                                          'PR_ROUND_SCORE', 'PR_ENROLL_STUDENT',
                                          'PR_RECORD_SCORE', 'PR_RECALCULATE_GPA',
                                          'PR_RECALCULATE_ALL_GPAS', 'PR_COURSE_REPORT')
                   ORDER  BY object_type, object_name) LOOP
    DBMS_OUTPUT.PUT_LINE('    ' || RPAD(r_object.object_type, 12) ||
                         RPAD(r_object.object_name, 26) || r_object.status);
  END LOOP;

  SELECT COUNT(*)
  INTO   v_count
  FROM   user_objects
  WHERE  object_type IN ('FUNCTION', 'PROCEDURE')
    AND  object_name IN ('FN_LETTER_GRADE', 'FN_STUDENT_NAME',
                         'FN_SEATS_LEFT', 'FN_STUDENT_AVERAGE',
                         'FN_CAN_ENROLL', 'PR_LOG_ACTION',
                         'PR_ROUND_SCORE', 'PR_ENROLL_STUDENT',
                         'PR_RECORD_SCORE', 'PR_RECALCULATE_GPA',
                         'PR_RECALCULATE_ALL_GPAS', 'PR_COURSE_REPORT')
    AND  status <> 'VALID';

  DBMS_OUTPUT.PUT_LINE('Invalid objects: ' || v_count);

  ROLLBACK;

  SELECT COUNT(*)
  INTO   v_count
  FROM   enrollments;

  DBMS_OUTPUT.PUT_LINE('T15 enrollments after rollback: ' || v_count);

  SELECT COUNT(*)
  INTO   v_count
  FROM   registrar_log
  WHERE  log_id > v_log_start;

  DBMS_OUTPUT.PUT_LINE('T15 test log rows after rollback: ' || v_count);
EXCEPTION
  WHEN OTHERS THEN
    ROLLBACK;
    DBMS_OUTPUT.PUT_LINE('Test failed and was rolled back: ' || SQLERRM);
    RAISE;
END;
/
