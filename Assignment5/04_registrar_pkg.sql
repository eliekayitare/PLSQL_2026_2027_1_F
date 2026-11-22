-- ===========================================
-- package : registrar_pkg
-- purpose : enrollment, scores and gpa (r1-r9)
-- public  : enroll_student (2 versions), record_score, recalculate_gpa, print_session_summary, reset_session
-- private : can_enroll, log_action, session counters, start time, current semester (in the body only)
-- author  : HIRWA KAYIHURA kevin | id: 29019
-- ===========================================
set serveroutput on 
create or replace package registrar_pkg as 
    procedure enroll_student(p_student_id number, p_course_id number, p_message out varchar2);

    procedure enroll_student(p_student_id number, p_course_code varchar2, p_message out varchar2);

    procedure record_score(p_enrollment_id number, p_score number, p_message out varchar2);

    procedure recalculate_gpa(p_student_id number, p_old_gpa out number, p_new_gpa out number);

    procedure print_session_summary;

    procedure reset_session;
end;
/

create or replace package body registrar_pkg as
    g_start_time timestamp;
    g_semester courses.semester%type;
    g_enrolled number:=0;
    g_rejected number:=0;
    g_scores_saved number:=0;
    g_scores_rejected number:=0;
    g_gpa_updates number:=0;
-- ==========================================================================================================
    procedure log_action(p_action in varchar2, p_student_id number, p_course_id number, p_details in varchar2) is
    begin
        insert into REGISTRAR_LOG(log_id, action, student_id, course_id, details) values(registrar_log_seq.nextval, p_action,p_student_id,p_course_id,p_details);
    end;
-- ==========================================================================================================
    function can_enroll(p_student_id number, p_course_id number) return varchar2 is 
        v_status students.status%type;
        v_gpa students.GPA%TYPE;
        v_code courses.COURSE_CODE%TYPE;
        v_count number;
    
    begin
        begin
            select status,gpa into v_status, v_gpa from students where student_id = p_student_id;

            exception
            when no_data_found then
                return 'STUDENT NOT FOUND'   ;
        end;

        if v_status <> reg_constants_pkg.c_student_active then
            return 'STUDENT NOT ACTIVE';
        end if;

        begin
            select course_code into v_code from courses where course_id  = p_course_id;
            exception
            when no_data_found then return 'COURSE NOT FOUND';
        end;

        select count(*) into v_count from enrollments where student_id = p_student_id and course_id =p_course_id;

        if v_count > 0 then
            return 'ALREADY ENROLLED';
        end if;

        if reg_util_pkg.seats_left(p_course_id) <= 0 then
            return 'COURSE FULL';
        end if;

        if to_number(substr(v_code, -3)) >= 500 and v_gpa < reg_constants_pkg.c_min_gpa_500 then
            return 'GPA TOO LOW';
        end if;
        return 'OK';
    end;
-- ==========================================================================================================
    procedure enroll_student(p_student_id number, p_course_id number, p_message out varchar2) is 
        v_check varchar2(30);
        v_code courses.course_code%type;

    begin
            v_check:= can_enroll(p_student_id,p_course_id);

            if v_check = 'OK' then  
                insert into enrollments(enrollment_id, student_id, course_id, enrollment_date, status) values(enrollment_seq.nextval,p_student_id, p_course_id, sysdate, reg_constants_pkg.c_enroll_active);

                select course_code into v_code from courses where course_id = p_course_id;

                p_message := 'Enrolled: ' || reg_util_pkg.student_name(p_student_id) || ' in ' || v_code || ' (' || g_semester || ')';

                g_enrolled:=g_enrolled + 1;

                log_action(REG_CONSTANTS_PKG.c_act_enroll, p_student_id, p_course_id, p_message);
            else    
                p_message := 'Rejected: ' || v_check;
                g_rejected := g_rejected + 1;
                log_action(reg_constants_pkg.c_act_enroll_rejected, p_student_id, p_course_id, p_message);
            end if;
    end;
-- ==========================================================================================================
    procedure enroll_student(p_student_id number, p_course_code in varchar2, p_message out varchar2) is 
        v_course_id courses.course_id%type;
    begin
        begin
            select course_id into v_course_id from courses where course_code = p_course_code;

            exception
            when no_data_found then
                p_message:= 'Rejected: COURSE NOT FOUND';
                g_rejected := g_rejected +1;
                log_action(reg_constants_pkg.c_act_enroll_rejected, p_student_id, null, p_message);
                return;
        end;
        enroll_student(p_student_id, v_course_id, p_message);
    end;
-- ==========================================================================================================
    procedure record_score(p_enrollment_id number, p_score number, p_message out varchar2) is 
        v_rounded number;
        v_grade varchar2(2);
        v_stu_id number;
        v_course_id number;

    begin
        if p_score is null or p_score < REG_CONSTANTS_PKG.c_score_min or p_score > REG_CONSTANTS_PKG.c_score_max then
            p_message := 'Rejected: score unchanged';
            g_scores_rejected := g_scores_rejected + 1;
            log_action(reg_constants_pkg.c_act_score_rejected, null, null, p_message);
            return;
        end if;
        
        begin
            select student_id, course_id into v_stu_id,v_course_id from enrollments where enrollment_id = p_enrollment_id;
            exception
                when no_data_found then
                    p_message := 'Rejected: enrollment not found';
                    g_scores_rejected := g_scores_rejected + 1;
                    log_action(reg_constants_pkg.c_act_score_rejected, null, null, p_message);
                    return;
        end;

        v_rounded := reg_util_pkg.round_score(p_score);
        v_grade   := reg_util_pkg.letter_grade(v_rounded);

        update enrollments set score = v_rounded, grade = v_grade where enrollment_id = p_enrollment_id;

        p_message := 'Score saved: ' || v_rounded || ' (' || v_grade || ')';
        g_scores_saved := g_scores_saved + 1;
        log_action(reg_constants_pkg.c_act_score, v_stu_id, v_course_id, p_message);
    end;

-- ==========================================================================================================
    procedure recalculate_gpa(p_student_id number, p_old_gpa out number, p_new_gpa out number) is 
        v_avg number;
        v_count number;
    begin
        select gpa into p_old_gpa from students where student_id = p_student_id;

        select count(score), avg(score) into v_count, v_avg from enrollments where student_id = p_student_id and score is not null;

        if v_count = 0 then
            p_new_gpa := p_old_gpa;
            return;
        end if;

        p_new_gpa := least(round(v_avg / reg_constants_pkg.c_gpa_divisor, 2), reg_constants_pkg.c_gpa_max);

        update students set gpa = p_new_gpa where student_id = p_student_id;

        g_gpa_updates := g_gpa_updates + 1;
        log_action(reg_constants_pkg.c_act_gpa_update, p_student_id, null, 'gpa ' || p_old_gpa || ' -> ' || p_new_gpa);

    end;

-- ==========================================================================================================
    
    procedure print_session_summary is 
    begin
        dbms_output.put_line('Session started at: '|| to_char(g_start_time, 'yyyy-mm-dd hh24:mi:ss'));
        dbms_output.put_line('Students enrolled: ' || g_enrolled);
        dbms_output.put_line('enrollments rejected : ' || g_rejected);
        dbms_output.put_line('Scores saved: ' || g_scores_saved);
        dbms_output.put_line('Scores rejected: ' || g_scores_rejected);
        dbms_output.put_line('Gpa updates: ' || g_gpa_updates);
    end;

-- ==========================================================================================================
    procedure reset_session is 
    begin
        g_enrolled:= 0;
        g_rejected:= 0;
        g_scores_saved:= 0;
        g_scores_rejected := 0;
        g_gpa_updates := 0;
    end;


    begin
        g_start_time := systimestamp;
        select max(semester) into g_semester from courses;
        dbms_output.put_line('registrar_pkg loaded for ' || g_semester);
end;
/


-- exec registrar_pkg.reset_session;