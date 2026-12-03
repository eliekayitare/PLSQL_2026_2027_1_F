-- is useed dto ensure that the registrar_log exist and also registrar_log_seq
select table_name from user_tables where table_name ='REGISTRAR_LOG';
select sequence_name from user_sequences where sequence_name ='REGISTRAR_LOG_SEQ';
desc REGISTRAR_LOG;
select count(*) as total_logs from REGISTRAR_LOG;

-- used to calculate active enrollments count ,total credist and tuition for student in 1001-1010
select s.student_id,s.first_name||' '||s.last_name as full_name ,count (e.enrollment_id)as active_enrollment,nvl(sum(c.credits),0)as total_credits,nvl(sum(c.credits),0)*15000 as tuition from students s left join enrollments e on s.student_id = e.student_id and e.status='active'left join courses c on e.course_id = c.course_id where s.student_id between 1001 and 1010 group by s.student_id,s.first_name,s.last_name order by s.student_id;
--we are going to display number of a,b,c,d and f for computer science and ungrded courses
select c.course_code,sum(case when e.score >=90 then 1 else 0 end) as Grade_A ,sum(case when e.score>=80 and e.score<90 then 1 else 0 end)as grade_B,sum(case when e.score>=70 and e.score <80 then 1 else 0 end) as grade_C ,sum(case when e.score >=60 and e.score <70 then 1 else 0 end)as grade_D ,sum (case when e.score <60 then 1 else 0 end) as grade_F, sum(case when e.score is  null then 1 else 0 end) as ungraded FROM courses c JOIN departments d ON c.department = d.department_name LEFT JOIN enrollments e ON c.course_id = e.course_id AND e.status = 'Active' WHERE d.department_name = 'Computer Science' GROUP BY c.course_code ORDER BY c.course_code;
--used to see the current database objects  by identifying existing functions and procedure
select object_name,object_type,status from user_objects where object_type in ('FUNCTION','PROCEDURE') order by object_type,object_name;

