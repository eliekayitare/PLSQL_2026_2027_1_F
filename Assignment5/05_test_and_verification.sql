
SET SERVEROUTPUT ON SIZE UNLIMITED


SELECT object_name, object_type, status
  FROM user_objects
 WHERE object_name IN ('REG_CONSTANTS_PKG', 'REG_QUERIES_PKG', 'REG_ACTIONS_PKG')
 ORDER BY object_name, object_type;


SELECT reg_queries_pkg.fn_student_full_name(1001) AS full_name,
       reg_queries_pkg.fn_active_credits(1001)     AS active_credits,
       reg_queries_pkg.fn_student_tuition_rwf(1001) AS tuition_rwf,
       reg_queries_pkg.fn_score_to_letter(92)       AS letter_92,
       reg_queries_pkg.fn_score_to_grade_points(92) AS gpa_pts_92
  FROM dual;

BEGIN
    reg_queries_pkg.pr_course_report('Computer Science');
END;
/


DECLARE
    v_log_before NUMBER;
    v_log_after  NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_log_before FROM registrar_log;

    BEGIN
        reg_actions_pkg.pr_enroll_student(999999, 1);
    EXCEPTION
        WHEN reg_constants_pkg.e_student_not_found THEN
            DBMS_OUTPUT.PUT_LINE('PASS [-20001]: Caught e_student_not_found');
    END;

    BEGIN
        reg_actions_pkg.pr_enroll_student(1001, 999999);
    EXCEPTION
        WHEN reg_constants_pkg.e_course_not_found THEN
            DBMS_OUTPUT.PUT_LINE('PASS [-20002]: Caught e_course_not_found');
    END;

    
    FOR r IN (
        SELECT student_id, course_id
          FROM enrollments
         WHERE UPPER(status) = UPPER(reg_constants_pkg.c_status_active)
           AND ROWNUM = 1
    ) LOOP
        BEGIN
            reg_actions_pkg.pr_enroll_student(r.student_id, r.course_id);
        EXCEPTION
            WHEN reg_constants_pkg.e_already_enrolled THEN
                DBMS_OUTPUT.PUT_LINE('PASS [-20004]: Caught e_already_enrolled for student ' || r.student_id);
        END;
    END LOOP;

   
    BEGIN
        reg_actions_pkg.pr_record_score(1001, 1, 150);
    EXCEPTION
        WHEN reg_constants_pkg.e_invalid_score THEN
            DBMS_OUTPUT.PUT_LINE('PASS [-20007]: Caught e_invalid_score');
    END;

    SELECT COUNT(*) INTO v_log_after FROM registrar_log;
    DBMS_OUTPUT.PUT_LINE('Audit log rows added during negative tests: ' || (v_log_after - v_log_before));
END;
/


SAVEPOINT before_happy_path_test;

DECLARE
    v_target_student NUMBER := 1010;
    v_target_course  NUMBER;
BEGIN
    SELECT c.course_id
      INTO v_target_course
      FROM courses c
     WHERE NOT EXISTS (
               SELECT 1
                 FROM enrollments e
                WHERE e.student_id = v_target_student
                  AND e.course_id  = c.course_id
           )
       AND reg_queries_pkg.fn_can_enroll(v_target_student, c.course_id) = 'YES'
       AND ROWNUM = 1;

    DBMS_OUTPUT.PUT_LINE('Enrolling student ' || v_target_student || ' into course ' || v_target_course);
    reg_actions_pkg.pr_enroll_student(v_target_student, v_target_course);
    reg_actions_pkg.pr_record_score(v_target_student, v_target_course, 88);
    reg_actions_pkg.pr_recalculate_gpa(v_target_student);

    DBMS_OUTPUT.PUT_LINE('Updated active credits: ' || reg_queries_pkg.fn_active_credits(v_target_student));
    DBMS_OUTPUT.PUT_LINE('Updated tuition (RWF):  ' || reg_queries_pkg.fn_student_tuition_rwf(v_target_student));
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('No eligible test course found for student ' || v_target_student);
END;
/


ROLLBACK TO before_happy_path_test;


SELECT log_id, action, student_id, course_id, details, log_date
  FROM registrar_log
 ORDER BY log_id DESC
 FETCH FIRST 15 ROWS ONLY;