-- ============================================
-- FILE   : 01_setup_and_baseline.sql (Phase 0)
-- Author : Nyakare Shania | ID: 29700
-- ============================================

set serveroutput on size unlimited

declare v_n number;

begin
select count(*) into v_n from user_tables where table_name = 'REGISTRAR_LOG';
if v_n = 0 then execute immediate 'create table registrar_log (log_id number primary key, action varchar2(30) not null check (action in (''ENROLL'',''ENROLL_REJECTED'',''SCORE'',''SCORE_REJECTED'',''GPA_UPDATE'')), student_id number, course_id number, details varchar2(400), logged_by varchar2(30) default user, logged_at date default sysdate)'; end if;
select count(*) into v_n from user_sequences where sequence_name = 'REGISTRAR_LOG_SEQ';
if v_n = 0 then execute immediate 'create sequence registrar_log_seq start with 1 increment by 1'; end if;
end;
/

select s.student_id, s.first_name || ' ' || s.last_name as student_name, count(e.enrollment_id) as active_enrollments, nvl(sum(c.credits), 0) as total_credits, nvl(sum(c.credits), 0) * 150000 as tuition from students s left join enrollments e on e.student_id = s.student_id and e.status = 'Active' left join courses c on c.course_id = e.course_id where s.student_id between 1001 and 1010 group by s.student_id, s.first_name, s.last_name order by s.student_id;

select c.course_code, count(case when e.score >= 90 then 1 end) as a_count, count(case when e.score >= 80 and e.score < 90 then 1 end) as b_count, count(case when e.score >= 70 and e.score < 80 then 1 end) as c_count, count(case when e.score >= 60 and e.score < 70 then 1 end) as d_count, count(case when e.score < 60 then 1 end) as f_count, count(case when e.score is null then 1 end) as ungraded from courses c left join enrollments e on e.course_id = c.course_id where c.department = 'Computer Science' group by c.course_code order by c.course_code;

select object_name, object_type, status from user_objects where object_type in ('FUNCTION', 'PROCEDURE') order by object_type, object_name;