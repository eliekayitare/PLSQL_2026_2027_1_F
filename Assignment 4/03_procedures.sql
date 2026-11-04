create or replace procedure pr_log_action(p_action in varchar2 ,p_student_id number,
            p_course_id number default null, p_details varchar2 default null ) is
    begin
        insert into registrar_log (log_id, action,student_id,course_id ,details, logged_by, logged_at)
            values(registrar_log_seq.nextval, p_action, p_student_id, p_course_id, p_details,user,sysdate);
    end;
    /

create or replace procedure pr_round_score(p_score in out number) is 
    begin
        p_score:= round(p_score * 2) /2;
    end;
    /

create or replace procedure pr_enroll_student(p_student_id number, p_course_id number, p_message out varchar2) is
    v_answer varchar2(50) ;
    v_course_code courses.course_code%type;

    begin
        v_answer:= fn_can_enroll(p_student_id,p_course_id);
        select course_code into v_course_code from courses where course_id = p_course_id;

        if v_answer = 'OK' then 
            insert into enrollments(enrollment_id, student_id,course_id, enrollment_date,grade,score, status) 
                values(enrollment_seq.nextval, p_student_id, p_course_id,sysdate, null, null, 'Active');
            p_message:= 'Enrolled: ' || FN_STUDENT_NAME(p_student_id) || ' in ' || v_course_code;

            pr_log_action('Enroll',p_student_id,p_course_id,p_message);


        else 
            p_message:='Rejected: ' || v_answer;

            PR_LOG_ACTION('ENROLL_REJECTED', p_student_id, p_course_id,v_answer);
        end if;

    end;



create or replace procedure pr_record_score(p_enrollment_id number, p_score number, p_message out varchar2) is
    v_updated_score number;

    v_score      enrollments.score%type;
    v_grade      enrollments.grade%type;
    v_old_score  enrollments.score%type;
    v_student_id enrollments.student_id%type;
    v_course_id  enrollments.course_id%type;
    
    begin
        if p_score < 0 or p_score > 100 then
            PR_ROUND_SCORE(p_score)
    end;
    /