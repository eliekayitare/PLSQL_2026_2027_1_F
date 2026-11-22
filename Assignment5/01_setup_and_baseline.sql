-- ===========================================
-- file    : 01_setup_and_baseline.sql
-- phase   : 0 - setup and sql baseline
-- purpose : create registrar_log (only if missing) and run the three baseline queries used to verify the packages later
-- author  : HIRWA KAYIHURA Kevin | id: 29019
-- ===========================================

set serveroutput on

declare
    v_count number;
begin
    select count(*) into v_count from USER_TABLES where table_name = 'REGISTRAR_LOG';

    if v_count = 0 then execute immediate
    '
        create table registrar_log(log_id number primary key, action varchar2(30) not null 
            check (action in (''ENROLL'',''ENROLL_REJECTED'',''SCORE'',''SCORE_REJECTED'', ''GPA_UPDATE'')),

            student_id number, course_id number, details varchar2(400), logged_by varchar2(30) default user, 
            logged_at date default sysdate)
    ';
        dbms_output.put_line('registrar_log has been created');
    else 
        dbms_output.put_line('registrar_log already exists');
    end if;

    select count(*) into v_count from user_sequences where sequence_name = 'REGISTRAR_LOG_SEQ';
 
    if v_count = 0 then
        execute immediate 'create sequence registrar_log_seq start with 1 increment by 1';
        dbms_output.put_line('registrar_log_seq created');
    else
        dbms_output.put_line('registrar_log_seq already exists, kept as is');
    end if;


end;
/




-----------------------0.2 ----------------

-- tuition baseline

select s.student_id, s.first_name || ' ' || s.last_name as full_name, 
    count(case 
            when e.status = 'Active' then 1 
        end) as active_enrolllments,
    nvl(sum(case when e.status = 'Active' then c.credits end),0) as total_credits,
    nvl(sum(case when e.status = 'Active' then c.credits end),0) * 150000 as tuition
from students s left join ENROLLMENTS e on e.student_id = s.STUDENT_ID left join courses c on c.course_id = e.COURSE_ID
where s.student_id between 1001 and 1010 group by s.student_id, s.first_name, s.last_name order by s.student_id;

-- grade distribution

select c.course_code, count(case when e.score >= 90 then 1 end) as a_count, count(case when e.score>=80 and e.score <90 then 1 end) as b_count,
                count(case when e.score >= 70 and e.score <80 then 1 end) as c_count, count(case when e.score >=60 and e.score <70 then 1 end) as d_count,
                count(case when e.score < 60 then 1 end) as  f_count, count(case when e.score is null then 1 end) as ungraded

from courses c left join enrollments e on e.course_id = c.course_id where c.department = 'Computer Science' group by c.course_code order by c.course_code;


--current objects ----------------

select object_name, object_type, status from user_objects where object_type in ('FUNCTION','PROCEDURE') order by object_type, object_name;

 