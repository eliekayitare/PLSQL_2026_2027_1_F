

CREATE OR REPLACE PACKAGE reg_constants_pkg IS

    
    c_max_credits_per_semester CONSTANT NUMBER(2)     := 18;
    c_min_credits_full_time    CONSTANT NUMBER(2)     := 12;
    c_default_course_capacity  CONSTANT NUMBER(3)     := 30;
    c_tuition_per_credit_rwf   CONSTANT NUMBER(10, 2) := 150000;

    
    c_min_score                CONSTANT NUMBER(5, 2)  := 0;
    c_max_score                CONSTANT NUMBER(5, 2)  := 100;
    c_pass_score               CONSTANT NUMBER(5, 2)  := 60;
    c_grade_a_min              CONSTANT NUMBER(5, 2)  := 90;
    c_grade_b_min              CONSTANT NUMBER(5, 2)  := 80;
    c_grade_c_min              CONSTANT NUMBER(5, 2)  := 70;
    c_grade_d_min              CONSTANT NUMBER(5, 2)  := 60;

    
    c_gpa_a                    CONSTANT NUMBER(3, 2)  := 4.00;
    c_gpa_b                    CONSTANT NUMBER(3, 2)  := 3.00;
    c_gpa_c                    CONSTANT NUMBER(3, 2)  := 2.00;
    c_gpa_d                    CONSTANT NUMBER(3, 2)  := 1.00;
    c_gpa_f                    CONSTANT NUMBER(3, 2)  := 0.00;

   
    c_status_active            CONSTANT VARCHAR2(20)  := 'Active';
    c_status_dropped           CONSTANT VARCHAR2(20)  := 'Dropped';
    c_status_completed         CONSTANT VARCHAR2(20)  := 'Completed';

    c_log_enroll               CONSTANT VARCHAR2(30)  := 'ENROLL';
    c_log_enroll_rejected      CONSTANT VARCHAR2(30)  := 'ENROLL_REJECTED';
    c_log_score                CONSTANT VARCHAR2(30)  := 'SCORE';
    c_log_score_rejected       CONSTANT VARCHAR2(30)  := 'SCORE_REJECTED';
    c_log_gpa_update           CONSTANT VARCHAR2(30)  := 'GPA_UPDATE';

  
    c_err_student_not_found    CONSTANT PLS_INTEGER   := -20001;
    c_err_course_not_found     CONSTANT PLS_INTEGER   := -20002;
    c_err_course_full          CONSTANT PLS_INTEGER   := -20003;
    c_err_already_enrolled     CONSTANT PLS_INTEGER   := -20004;
    c_err_credit_limit         CONSTANT PLS_INTEGER   := -20005;
    c_err_enrollment_not_found CONSTANT PLS_INTEGER   := -20006;
    c_err_invalid_score        CONSTANT PLS_INTEGER   := -20007;
    c_err_inactive_enrollment  CONSTANT PLS_INTEGER   := -20008;

    e_student_not_found        EXCEPTION;
    PRAGMA EXCEPTION_INIT(e_student_not_found, -20001);

    e_course_not_found         EXCEPTION;
    PRAGMA EXCEPTION_INIT(e_course_not_found, -20002);

    e_course_full              EXCEPTION;
    PRAGMA EXCEPTION_INIT(e_course_full, -20003);

    e_already_enrolled         EXCEPTION;
    PRAGMA EXCEPTION_INIT(e_already_enrolled, -20004);

    e_credit_limit             EXCEPTION;
    PRAGMA EXCEPTION_INIT(e_credit_limit, -20005);

    e_enrollment_not_found     EXCEPTION;
    PRAGMA EXCEPTION_INIT(e_enrollment_not_found, -20006);

    e_invalid_score            EXCEPTION;
    PRAGMA EXCEPTION_INIT(e_invalid_score, -20007);

    e_inactive_enrollment      EXCEPTION;
    PRAGMA EXCEPTION_INIT(e_inactive_enrollment, -20008);

END reg_constants_pkg;
/

SET SERVEROUTPUT ON SIZE UNLIMITED
BEGIN
    DBMS_OUTPUT.PUT_LINE('Package REG_CONSTANTS_PKG verified.');
    DBMS_OUTPUT.PUT_LINE('Max Credits: ' || reg_constants_pkg.c_max_credits_per_semester);
    DBMS_OUTPUT.PUT_LINE('Tuition/Credit (RWF): ' || reg_constants_pkg.c_tuition_per_credit_rwf);
END;
/