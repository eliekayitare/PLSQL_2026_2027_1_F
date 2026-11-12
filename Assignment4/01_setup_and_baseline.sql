-- Assignment 4
-- NAMES: Carmel Niyokwizigirwa  
-- ID: 29559
-- ================================

-- ===========================================
-- TASK 0.1: REGISTRAR_LOG table and sequence
-- Name: Carmel Niyokwizigirwa
-- ID: 29559  
-- ===========================================

create table registrar_log (
 log_id number PRIMARY KEY,action varchar2(30) not null,
student_id number,course_id  number,details varchar2(400),
logged_by  varchar2(30) default USER,logged_at  date default SYSDATE,
constraint ck_registrar_log_action check(action IN ('ENROLL','ENROLL_REJECTED','SCORE','SCORE_REJECTED','GPA_UPDATE')));

create sequence registrar_log_seq start with 1 increment by 1;

-- ===========================================
-- TASK 0.2a: Capacity overview (LEFT JOIN so empty courses appear)
-- Name: Carmel Niyokwizigirwa
-- ID: 29559  
-- ===========================================
select c.course_code,c.course_name,c.max_students,count(e.enrollment_id) as active_enrollments,
c.max_students - count(e.enrollment_id) as seats_left,round(count(e.enrollment_id) / c.max_students * 100, 1) as fill_rate_pct
from courses c left join enrollments e
on e.course_id = c.course_id and e.status = 'Active'
group by c.course_id, c.course_code, c.course_name, c.max_students
order by fill_rate_pct DESC;

-- ===========================================
-- TASK 0.2b: GPA check
-- Name: Carmel Niyokwizigirwa
-- ID: 29559  
-- ===========================================
select s.student_id,s.first_name,s.last_name,s.gpa as stored_gpa,x.calc_gpa as r7_gpa
from students s join(select student_id,
least(round(avg(score) / 25, 2), 4) as calc_gpa
from enrollments where score is not null
group by student_id) x on x.student_id = s.student_id
where  abs(s.gpa - x.calc_gpa) > 0.5;

-- ===========================================
-- TASK 0.2c: Waiting for grades
-- Name: Carmel Niyokwizigirwa
-- ID: 29559  
-- ===========================================

select s.student_id,s.first_name,s.last_name,
(select count(*) from enrollments e2
where e2.student_id = s.student_id and e2.score IS NULL) as ungraded_courses
from students s
where  exists (select 1 from enrollments e where e.student_id = s.student_id and e.score IS NULL);