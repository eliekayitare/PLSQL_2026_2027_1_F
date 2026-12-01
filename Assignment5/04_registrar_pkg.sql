CREATE OR REPLACE PACKAGE registrar_pkg AS
 
    PROCEDURE enroll_student(
        p_student_id IN NUMBER,
        p_course_id IN NUMBER,
        p_message OUT VARCHAR2
    );
    
    PROCEDURE enroll_student(
        p_student_id IN NUMBER,
        p_course_code IN VARCHAR2,
        p_message OUT VARCHAR2
    );

    PROCEDURE record_score(
        p_enrollment_id IN NUMBER,
        p_score IN NUMBER,
        p_message OUT VARCHAR2
    );
    
    PROCEDURE recalculate_gpa(
        p_student_id IN NUMBER,
        p_old_gpa OUT NUMBER,
        p_new_gpa OUT NUMBER
    );
    
    PROCEDURE print_session_summary;
    
    PROCEDURE reset_session;
    
END registrar_pkg;
/

CREATE OR REPLACE PACKAGE BODY registrar_pkg AS

    v_enrollments_success NUMBER := 0;
    v_enrollments_rejected NUMBER := 0;
    v_scores_saved NUMBER := 0;
    v_scores_rejected NUMBER := 0;
    v_gpa_updates NUMBER := 0;
    v_session_start TIMESTAMP;
    v_current_semester VARCHAR2(20);

    FUNCTION can_enroll(
        p_student_id NUMBER,
        p_course_id NUMBER
    ) RETURN VARCHAR2 IS
        v_student_status VARCHAR2(20);
        v_course_exists NUMBER;
        v_already_enrolled NUMBER;
        v_seats_available NUMBER;
        v_course_code VARCHAR2(20);
        v_student_gpa NUMBER;
    BEGIN
       
        BEGIN
            SELECT status INTO v_student_status
            FROM STUDENTS
            WHERE student_id = p_student_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RETURN 'STUDENT NOT FOUND';
        END;
        
        IF v_student_status != reg_constants_pkg.c_status_active THEN
            RETURN 'STUDENT NOT ACTIVE';
        END IF;
        
        BEGIN
            SELECT course_code INTO v_course_code
            FROM COURSES
            WHERE course_id = p_course_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RETURN 'COURSE NOT FOUND';
        END;
        
        SELECT COUNT(*) INTO v_already_enrolled
        FROM ENROLLMENTS
        WHERE student_id = p_student_id
        AND course_id = p_course_id;
        
        IF v_already_enrolled > 0 THEN
            RETURN 'ALREADY ENROLLED';
        END IF;
        
        v_seats_available := reg_util_pkg.seats_left(p_course_id);
        IF v_seats_available IS NOT NULL AND v_seats_available <= 0 THEN
            RETURN 'COURSE FULL';
        END IF;
        
        IF SUBSTR(v_course_code, -3) >= '500' THEN
            SELECT gpa INTO v_student_gpa
            FROM STUDENTS
            WHERE student_id = p_student_id;
            
            IF v_student_gpa < reg_constants_pkg.c_gpa_min_500_level THEN
                RETURN 'GPA TOO LOW';
            END IF;
        END IF;
        
        RETURN 'OK';
    END can_enroll;

    PROCEDURE log_action(
        p_action VARCHAR2,
        p_student_id NUMBER,
        p_course_id NUMBER,
        p_details VARCHAR2
    ) IS
        PRAGMA AUTONOMOUS_TRANSACTION;
    BEGIN
        INSERT INTO REGISTRAR_LOG (
            log_id, action, student_id, course_id, details
        ) VALUES (
            REGISTRAR_LOG_SEQ.NEXTVAL,
            p_action,
            p_student_id,
            p_course_id,
            p_details
        );
        COMMIT;
    END log_action;

    PROCEDURE enroll_student(
        p_student_id IN NUMBER,
        p_course_id IN NUMBER,
        p_message OUT VARCHAR2
    ) IS
        v_check_result VARCHAR2(50);
        v_student_name VARCHAR2(100);
        v_course_code VARCHAR2(20);
        v_enrollment_id NUMBER;
    BEGIN
    
        v_check_result := can_enroll(p_student_id, p_course_id);
        
        IF v_check_result != 'OK' THEN
            p_message := 'Rejected: ' || v_check_result;
            log_action(
                reg_constants_pkg.c_log_enroll_rejected,
                p_student_id,
                p_course_id,
                v_check_result
            );
            v_enrollments_rejected := v_enrollments_rejected + 1;
            RETURN;
        END IF;
        
        v_student_name := reg_util_pkg.student_name(p_student_id);
        SELECT course_code INTO v_course_code
        FROM COURSES
        WHERE course_id = p_course_id;
        
        INSERT INTO ENROLLMENTS (
            enrollment_id, student_id, course_id, status, enrollment_date
        ) VALUES (
            ENROLLMENTS_SEQ.NEXTVAL,
            p_student_id,
            p_course_id,
            reg_constants_pkg.c_status_active,
            SYSDATE
        ) RETURNING enrollment_id INTO v_enrollment_id;
        
        p_message := 'Enrolled: ' || v_student_name || ' in ' || 
                     v_course_code || ' (' || v_current_semester || ')';
        
        log_action(
            reg_constants_pkg.c_log_enroll,
            p_student_id,
            p_course_id,
            'Enrollment ID: ' || v_enrollment_id
        );
        
        v_enrollments_success := v_enrollments_success + 1;
        
    EXCEPTION
        WHEN OTHERS THEN
            p_message := 'Error: ' || SQLERRM;
            v_enrollments_rejected := v_enrollments_rejected + 1;
    END enroll_student;

    PROCEDURE enroll_student(
        p_student_id IN NUMBER,
        p_course_code IN VARCHAR2,
        p_message OUT VARCHAR2
    ) IS
        v_course_id NUMBER;
    BEGIN
     
        BEGIN
            SELECT course_id INTO v_course_id
            FROM COURSES
            WHERE course_code = p_course_code;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                p_message := 'Rejected: COURSE NOT FOUND';
                log_action(
                    reg_constants_pkg.c_log_enroll_rejected,
                    p_student_id,
                    NULL,
                    'Course code not found: ' || p_course_code
                );
                v_enrollments_rejected := v_enrollments_rejected + 1;
                RETURN;
        END;
        
     
        enroll_student(p_student_id, v_course_id, p_message);
        
    END enroll_student;

    PROCEDURE record_score(
        p_enrollment_id IN NUMBER,
        p_score IN NUMBER,
        p_message OUT VARCHAR2
    ) IS
        v_rounded_score NUMBER;
        v_grade VARCHAR2(1);
        v_enrollment_exists NUMBER;
        v_student_id NUMBER;
        v_course_id NUMBER;
    BEGIN
       
        IF p_score < reg_constants_pkg.c_score_min OR 
           p_score > reg_constants_pkg.c_score_max THEN
            p_message := 'Rejected: Score must be between ' || 
                        reg_constants_pkg.c_score_min || ' and ' || 
                        reg_constants_pkg.c_score_max;
            v_scores_rejected := v_scores_rejected + 1;
            
            BEGIN
                SELECT student_id, course_id 
                INTO v_student_id, v_course_id
                FROM ENROLLMENTS
                WHERE enrollment_id = p_enrollment_id;
                
                log_action(
                    reg_constants_pkg.c_log_score_rejected,
                    v_student_id,
                    v_course_id,
                    'Invalid score: ' || p_score
                );
            EXCEPTION
                WHEN NO_DATA_FOUND THEN
                    NULL;
            END;
            
            RETURN;
        END IF;
        
        BEGIN
            SELECT student_id, course_id 
            INTO v_student_id, v_course_id
            FROM ENROLLMENTS
            WHERE enrollment_id = p_enrollment_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                p_message := 'Rejected: Enrollment not found';
                v_scores_rejected := v_scores_rejected + 1;
                RETURN;
        END;
        
     
        v_rounded_score := reg_util_pkg.round_score(p_score);
        
    
        v_grade := reg_util_pkg.letter_grade(v_rounded_score);
        
      
        UPDATE ENROLLMENTS
        SET score = v_rounded_score,
            grade = v_grade
        WHERE enrollment_id = p_enrollment_id;
        
        p_message := 'Score saved: ' || v_rounded_score || ' (' || v_grade || ')';
        
        log_action(
            reg_constants_pkg.c_log_score,
            v_student_id,
            v_course_id,
            'Score: ' || v_rounded_score || ', Grade: ' || v_grade
        );
        
        v_scores_saved := v_scores_saved + 1;
        
    EXCEPTION
        WHEN OTHERS THEN
            p_message := 'Error: ' || SQLERRM;
            v_scores_rejected := v_scores_rejected + 1;
    END record_score;

    PROCEDURE recalculate_gpa(
        p_student_id IN NUMBER,
        p_old_gpa OUT NUMBER,
        p_new_gpa OUT NUMBER
    ) IS
        v_avg_score NUMBER;
        v_graded_count NUMBER;
    BEGIN
        
        SELECT gpa INTO p_old_gpa
        FROM STUDENTS
        WHERE student_id = p_student_id;
        
      
        SELECT COUNT(*) INTO v_graded_count
        FROM ENROLLMENTS
        WHERE student_id = p_student_id
        AND score IS NOT NULL;
        
        IF v_graded_count = 0 THEN
            p_new_gpa := p_old_gpa;
            RETURN;
        END IF;
        
      
        SELECT AVG(score) INTO v_avg_score
        FROM ENROLLMENTS
        WHERE student_id = p_student_id
        AND score IS NOT NULL;
        
       
        p_new_gpa := ROUND(v_avg_score / reg_constants_pkg.c_gpa_divisor, 2);
        
        IF p_new_gpa > reg_constants_pkg.c_gpa_maximum THEN
            p_new_gpa := reg_constants_pkg.c_gpa_maximum;
        END IF;
        
     
        UPDATE STUDENTS
        SET gpa = p_new_gpa
        WHERE student_id = p_student_id;

        log_action(
            reg_constants_pkg.c_log_gpa_update,
            p_student_id,
            NULL,
            'GPA: ' || p_old_gpa || ' -> ' || p_new_gpa
        );
        
        v_gpa_updates := v_gpa_updates + 1;
        
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            p_old_gpa := NULL;
            p_new_gpa := NULL;
    END recalculate_gpa;

   
    PROCEDURE print_session_summary IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE('=== Session Summary ===');
        DBMS_OUTPUT.PUT_LINE('Session started: ' || v_session_start);
        DBMS_OUTPUT.PUT_LINE('Students enrolled: ' || v_enrollments_success);
        DBMS_OUTPUT.PUT_LINE('Enrollments rejected: ' || v_enrollments_rejected);
        DBMS_OUTPUT.PUT_LINE('Scores saved: ' || v_scores_saved);
        DBMS_OUTPUT.PUT_LINE('Scores rejected: ' || v_scores_rejected);
        DBMS_OUTPUT.PUT_LINE('GPA updates: ' || v_gpa_updates);
    END print_session_summary;


    PROCEDURE reset_session IS
    BEGIN
        v_enrollments_success := 0;
        v_enrollments_rejected := 0;
        v_scores_saved := 0;
        v_scores_rejected := 0;
        v_gpa_updates := 0;
        v_session_start := SYSTIMESTAMP;
    END reset_session;

BEGIN
    v_session_start := SYSTIMESTAMP;
    
  
    BEGIN
        SELECT DISTINCT semester INTO v_current_semester
        FROM COURSES
        WHERE ROWNUM = 1;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            v_current_semester := 'Unknown';
    END;
    
    DBMS_OUTPUT.PUT_LINE('registrar_pkg loaded for ' || v_current_semester);
    
END registrar_pkg;
/

SHOW ERRORS;

PROMPT registrar_pkg specification and body created successfully!
