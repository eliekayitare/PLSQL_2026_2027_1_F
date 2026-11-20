-- =====================================================
-- ASSIGNMENT 5: REGISTRAR MODULE 2.0 - PACKAGES
-- PHASE 0: SETUP AND SQL BASELINE
-- Author: Muyango Hirwa Herve | ID: 29276
-- =====================================================

set serveroutput on;

-- 0.1 CREATED LOG TABLE
-- Rule R8: Every enrollment, rejected enrollment,
-- score change and GPA change must be logged.

declare
v_count number;
begin
select count(*)
into v_count
from user_tables
where table_name = 'REGISTRAR_LOG';

if v_count = 0 then execute immediate '
create table registrar_log (
log_id number primary key,
action varchar2(30) not null,
student_id number,
course_id number,
details varchar2(400),
logged_by varchar2(30) default user,
logged_at date default sysdate,
constraint registrar_log_action_ck
check (action in ( ''enroll'', ''enroll_rejected'', ''score'',
''score_rejected'', ''gpa_update'' )))';
dbms_output.put_line('REGISTRAR_LOG created.');
else
dbms_output.put_line('REGISTRAR_LOG already exists.');
end if;
end;
/

-- CREATE LOG SEQUENCE 

declare
v_count number;
v_start number;
begin
select count(*) into v_count from user_sequences
where sequence_name = 'REGISTRAR_LOG_SEQ';

if v_count = 0 then
select nvl(max(log_id), 0) + 1 into v_start from registrar_log;

execute immediate
'create sequence registrar_log_seq start with '
|| v_start || ' increment by 1';

dbms_output.put_line('REGISTRAR_LOG_SEQ created.');
else
dbms_output.put_line('REGISTRAR_LOG_SEQ already exists.');
end if;
end;
/

-- 0.2.1 TUITION BASELINE
-- Rule R10: Tuition is RWF 150,000 per credit.
-- Only Active enrollments are counted.
-- Students without Active enrollments must show zero.

select s.student_id,
s.first_name || ' ' || s.last_name as full_name,
count(e.enrollment_id) as active_enrollments,
nvl(sum(c.credits), 0) as total_credits,
nvl(sum(c.credits), 0) * 150000 as tuition
from students s
left join enrollments e
on s.student_id = e.student_id
and e.status = 'Active'
left join courses c
on e.course_id = c.course_id
where s.student_id between 1001 and 1010
group by s.student_id, s.first_name, s.last_name
order by s.student_id;


-- 0.2.2 COMPUTER SCIENCE GRADE DISTRIBUTION
-- Rule R6: Calculate letter grades from scores.

select c.course_code,
sum(case when e.score >= 90 then 1 else 0 end) as grade_a,
sum(case when e.score >= 80 and e.score < 90 then 1 else 0 end) as grade_b,
sum(case when e.score >= 70 and e.score < 80 then 1 else 0 end) as grade_c,
sum(case when e.score >= 60 and e.score < 70 then 1 else 0 end) as grade_d,
sum(case when e.score < 60 then 1 else 0 end) as grade_f,
sum(case when e.enrollment_id is not null and e.score is null then 1 else 0 end) as ungraded
from courses c
left join enrollments e
on c.course_id = e.course_id
where c.department = 'Computer Science'
group by c.course_code
order by c.course_code;


-- 0.2.3 STANDALONE FUNCTIONS AND PROCEDURES
-- Purpose: Identify existing objects before replacing

select object_name, object_type, status
from user_objects
where object_type in ('FUNCTION', 'PROCEDURE')
order by object_type, object_name;