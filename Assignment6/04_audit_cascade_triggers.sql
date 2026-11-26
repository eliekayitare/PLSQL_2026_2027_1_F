-- ==========================================
-- trigger:trg_enrollments_audit
-- table:enrollments
-- timing:after | level: row
-- events:insert or update or delete
-- rules:r7
-- Author:Musabwa Kagisha Jemuel | Id:20251SEN172
-- ==========================================
create or replace trigger trg_enrollments_audit
after insert or update or delete on enrollments
for each row
declare
  v_action enrollment_audit.action%type;
begin

  v_action := case when inserting then 'I'
                   when updating  then 'U'
                   else 'D' end;

  insert into enrollment_audit
         (audit_id, enrollment_id, student_id, course_id, action,
          old_status, new_status, old_score, new_score, old_grade, new_grade)
  values (enrollment_audit_seq.nextval,
          case when deleting then :old.enrollment_id else :new.enrollment_id end,
          case when deleting then :old.student_id    else :new.student_id    end,
          case when deleting then :old.course_id     else :new.course_id     end,
          v_action,
          :old.status, :new.status,
          :old.score,  :new.score,
          :old.grade,  :new.grade);
end trg_enrollments_audit;
/
show errors trigger trg_enrollments_audit

-- ==========================================
-- trigger:trg_students_status_cascade
-- table:students
-- timing:after | level: row (with when)
-- events:update of status
-- rules:r8
-- Author:Musabwa Kagisha Jemuel | Id:20251SEN172
-- ==========================================
create or replace trigger trg_students_status_cascade
after update of status on students
for each row
when (old.status = 'Active' and new.status <> 'Active')
begin
  update enrollments
  set    status = 'Dropped'
  where  student_id = :new.student_id
  and    status     = reg_constants_pkg.c_enroll_active;

  dbms_output.put_line(sql%rowcount || ' enrollment(s) set to Dropped for student '
                       || :new.student_id);
end trg_students_status_cascade;
/
show errors trigger trg_students_status_cascade

-- ==========================================
-- trigger:trg_enrollments_capacity
-- table:enrollments
-- timing:after | level: statement
-- events:insert or update of status
-- rules:r4
-- Author:Musabwa Kagisha Jemuel | Id:20251SEN172
-- ==========================================
create or replace trigger trg_enrollments_capacity
after insert or update of status on enrollments
begin
  for r in (select c.course_code,
                   c.max_students,
                   count(*) as active_count
            from   courses c
                   join enrollments e on e.course_id = c.course_id
            where  e.status = reg_constants_pkg.c_enroll_active
            group  by c.course_id, c.course_code, c.max_students
            having count(*) > c.max_students)
  loop
    trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full,
                                r.course_code || ' has ' || r.active_count
                                || ' of ' || r.max_students || ' seats taken');
  end loop;
end trg_enrollments_capacity;
/
show errors trigger trg_enrollments_capacity

-- ==========================================
-- trigger:trg_enrollments_maintenance
-- table:enrollments
-- timing:before | level: statement
-- events:insert or update or delete
-- rules:r10
-- Author:Musabwa Kagisha Jemuel | Id:20251SEN172
-- ==========================================
create or replace trigger trg_enrollments_maintenance
before insert or update or delete on enrollments
begin
  if trg_support_pkg.is_maintenance_mode then
    trg_support_pkg.raise_error(trg_support_pkg.c_err_maintenance_mode,
                                'enrollments cannot be changed now');
  end if;
end trg_enrollments_maintenance;
/
show errors trigger trg_enrollments_maintenance

create or replace trigger trg_capacity_row_try
before insert on enrollments
for each row
declare
  v_taken pls_integer;
begin
  select count(*)
  into   v_taken
  from   enrollments
  where  course_id = :new.course_id
  and    status    = reg_constants_pkg.c_enroll_active;
end trg_capacity_row_try;
/

set serveroutput on size unlimited
begin
  insert into enrollments (enrollment_id, student_id, course_id)
  select 100000 + s.student_id, s.student_id, 103
  from   students s
  where  s.student_id between 1001 and 1003;
  dbms_output.put_line('insert ... select | no error');
exception
  when others then
    dbms_output.put_line('insert ... select | sqlcode = ' || sqlcode);
    dbms_output.put_line('insert ... select | ' || sqlerrm);
end;
/

rollback;
drop trigger trg_capacity_row_try;
