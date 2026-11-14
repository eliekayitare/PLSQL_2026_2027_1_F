--Phase 0: Setup and SQL Baseline
--0.1
--create table to store all actions done in the Registar module.
-- the check constraint allow only the actions required by the assignment and create a sequence to generate log IDs starting from 1.
create table REGISTRAR_LOG(log_id number primary key,
action varchar2(30) not null constraint chk_registrar_log_action check(action in( 'ENROLL', 'ENROLL_REJECTED', 'SCORE',
'SCORE_REJECTED','GPA_UPDATE')),
student_id number,course_id number,details varchar2(400),logged_by varchar2(30) default user,logged_at date default SYSDATE);

create sequence  REGISTRAR_LOG_SEQ start with 1 increment by 1 NOCACHE;

--0.2
--Capacity overview
--it's shows the number of active enrollments in each course and calculate the seats left and the percentage of filled seats.
--include course even when they have no active enrollments.
--Display courses with the highest fill rate first
select courses.course_code,courses.course_name,courses.max_students, NVL(active_count.active_enrolled,0) as number_of_active_enrollments,
(courses.max_students - NVL(active_count.active_enrolled,0)) 
as seats_left,round((NVL(active_count.active_enrolled,0)/courses.max_students*100),1) AS fill_rate 
from courses LEFT join(select course_id,count(*) as active_enrolled from enrollments where status='Active' group by course_id) 
active_count on courses.course_id=active_count.course_id order by fill_rate desc;
--GPA check: 
--this query it calculate the gpa of students using their graded scores
--compare the calculated gpa with the stored gpa and also show students whose gpa difference is grater than 0.5.
with rule7 as (select students.student_id,students.first_name||' '||students.last_name as full_name,
students.gpa as store_gpa,
---average score divided by 25  never above 4.00(rule 7)
round(least(4.00,avg(enrollments.score/25)),2) as average_of_the_students_graded_scores from students 
inner join enrollments on students.student_id=enrollments.student_id 
---it's will only count enrollments that have score 
where enrollments.score is not null 
---no grade or score here , so each students stays in one group 
group by
    students.student_id,
    students.first_name,
    students.last_name,
    students.gpa
   )
---keep only the students whose two gpa are more than 0.5 apart
select student_id,full_name,store_gpa, average_of_the_students_graded_scores,
abs(store_gpa - average_of_the_students_graded_scores) as gpa_differs  from rule7 
where  abs(store_gpa - average_of_the_students_graded_scores) > 0.5;
---Waiting for grades: 
--- this query it find sudents who have enrollments without scores.
---count only the courses that are still waiting for garde.S
select students.student_id, students.first_name||' '||students.last_name as full_name,
---it will count only the enrollments where the score is empty.
(select count(*) from enrollments where enrollments.student_id=students.student_id and enrollments.score is null) 
as the_number_of_ungraded_courses from students 
----exists keeps only students who have at least one ungraded enrollments.
where exists(select 1 from enrollments where students.student_id=enrollments.student_id and enrollments.score is NULL);







