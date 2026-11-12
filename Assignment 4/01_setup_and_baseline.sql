-- ============================================================
-- File 01_setup_and_baseline.sql
-- Phase  0 - Setup and SQL baseline
-- Benitha Laura Iribagiza  ID: 29594

-- ============================================================

-- ------------------------------------------------------------
-- 0.1 The log table and its sequence 
-- ------------------------------------------------------------
create table registrar_log (
log_id      number  constraint registrar_log_pk PRIMARY KEY,
action      varchar2(30)  NOT NULL
constraint registrar_log_action_ck
                check (action IN ('ENROLL', 'ENROLL_REJECTED', 'SCORE',
                                  'SCORE_REJECTED', 'GPA_UPDATE')),
student_id  NUMBER,
course_id   NUMBER,
details     VARCHAR2(400),
logged_by   VARCHAR2(30)  default user,      
logged_at   date          default sysdate    
);

create sequence registrar_log_seq
    start with 1
    increment by 1;



-- ------------------------------------------------------------
-- 0.2 SQL baseline: three snapshots of the current data
-- ------------------------------------------------------------

-- Query 1: Capacity overview
-- Using LEFT JOIN to keep courses that have no enrollments.

select c.course_code,
       c.course_name,
       c.max_students,
       count(e.enrollment_id)  as active_enrollments,
       c.max_students - count(e.enrollment_id) as seats_left,
       round(count(e.enrollment_id) * 100 / c.max_students, 1) as fill_rate_pct
from courses c
       left join enrollments e
       on  e.course_id = c.course_id
       and e.status    = 'active'
group  by c.course_id, c.course_code, c.course_name, c.max_students
order  by fill_rate_pct desc;

-- Query 2: GPA check
-- Rule R7: GPA = average graded score / 25, 2 decimals, never above 4.00.
-- Shows students whose stored GPA is more than 0.5 away 
select s.student_id,
       s.first_name || ' ' || s.last_name as student_name,
       s.gpa                              as stored_gpa,
       r.r7_gpa,
       round(s.gpa - r.r7_gpa, 2)         as difference
from   students s
       join (select student_id,
                    least(round(avg(score) / 25, 2), 4) as r7_gpa
             from   enrollments
             where  score is not null          
             group  by student_id) r
         on r.student_id = s.student_id
where  abs(s.gpa - r.r7_gpa) > 0.5
order  by s.student_id;

-- Query 3: Waiting for grades
-- Useing EXISTS and a  subquery, not a join.
select s.student_id,
       s.first_name || ' ' || s.last_name as student_name,
       (select count(*)
        from   enrollments e
        where  e.student_id = s.student_id
        and    e.score is null)            as ungraded_courses
from   students s
where  exists (select 1
               from   enrollments e
               where  e.student_id = s.student_id
               and    e.score is null)
order  by ungraded_courses desc, s.student_id;


