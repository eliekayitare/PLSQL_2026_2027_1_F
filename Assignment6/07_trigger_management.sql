

set serveroutput on


select trigger_name, table_name, trigger_type, triggering_event, status from user_triggers order by trigger_name;

-- ===========================================


alter trigger trg_enrollments_audit disable;

-- ===========================================

declare
  v_before number;
  v_after  number;
begin
  select count(*) into v_before from enrollment_audit;
  update enrollments set score = score where enrollment_id = 1;
  select count(*) into v_after from enrollment_audit;
  dbms_output.put_line('audit rows before: ' || v_before || ' after: ' || v_after || ' (expected: unchanged)');
  rollback;
end;
/
-- ===========================================

alter trigger trg_enrollments_audit enable;

-- ===========================================
select trigger_name, status from user_triggers order by trigger_name;



-- ===========================================

select object_name, object_type, status from user_objects where object_type in ('PACKAGE', 'PACKAGE BODY')
  and object_name in ('TRG_SUPPORT_PKG', 'REPORT_PKG') order by object_name, object_type;

-- ===========================================


select e.enrollment_id, s.first_name || ' ' || s.last_name as student_name, c.course_code,
       e.score, e.grade as stored_grade,
       case
         when e.score >= 90 then 'A'
         when e.score >= 80 then 'B'
         when e.score >= 70 then 'C'
         when e.score >= 60 then 'D'
         else 'F'
       end as correct_grade
from enrollments e join students s on s.student_id = e.student_id join courses  c on c.course_id  = e.course_id
where e.score is not null
  and e.grade <> case
         when e.score >= 90 then 'A'
         when e.score >= 80 then 'B'
         when e.score >= 70 then 'C'
         when e.score >= 60 then 'D'
         else 'F'
       end
order by e.enrollment_id;

-- ===========================================

select c.course_code, c.max_students, count(*) as active_enrollments from courses c
join enrollments e on e.course_id = c.course_id and e.status = 'Active'
group by c.course_code, c.max_students having count(*) > c.max_students  order by c.course_code;

-- ===========================================

select student_id, first_name, last_name, email from students
where email <> lower(email) or first_name <> initcap(first_name) or last_name  <> initcap(last_name)
order by student_id;



