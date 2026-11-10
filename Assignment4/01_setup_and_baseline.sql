/* NEMES: SEZERANO PACIFIC
   ID: 29732
   PL/SQL ASSIGNMENT 4
*/

-- phase 0: setup and and sql baseline
-- create table to record the registralaction perfomed

create table REGISTRAR_LOG (log_id number primary key, action varchar2(30) not null, student_id number, course_id number, details varchar2(500),
logged_by varchar2(30) default user, logged_at date default sysdate, 
constraint  chk_registrar_action check( action in('enroll', 'enroll_rejected','score', 'score_rejected', 'gpa_update')));

--- create sequence 

create sequence REGUSTRAR_LOG_SEQ start with 1 increment by 1;

-- query to desplay every courses it's maxmum capacity, number of active enrollment, availeble seats and fill rate

select c.course_id, c.course_name, c.max_students, count (e.enrollment_id) as active_enrollemt, c.max_students - count (e.enrollment_id ) as seats_left,
round (count (e.enrollment_id) * 100/ nullif(c.max_students, 0), 1) as fill_rate from courses c left join enrollments e on c.course_id = e.course_id
and e.status = 'Active' group by c.course_id, c.course_code, c.course_name, c.max_students 
order by fill_rate desc;

-- find students whose stored gpa differs by more than 0.5 from the gpa calculated using rule 7
select s.student_id, s.first_name, s.last_name, s.gpa as stored_gpa, round(least (4, avg(e.score)/25),2)as calculated_gpa
from students s join enrollments e on s.student_id = e.student_id where e.score is not null 
group by s.student_id, s.first_name, s.last_name, s.gpa having abs (
s.gpa - round (least(4, avg(e.score)/25),2))> 0.5;

--find students who have at least one enrollment without as score and count their ungraded courses

select s.student_id, s.first_name, s.last_name, (select count (*) from enrollments e where e.student_id = s.student_id
and e.score is null ) as ungraded_courses from students s where exists (select 1 from enrollments e 
where e.student_id = s.student_id and e.score is null );


