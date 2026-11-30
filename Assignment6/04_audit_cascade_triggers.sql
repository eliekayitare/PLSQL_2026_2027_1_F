-- =====================================================
-- trigger: trg_enrollments_audit
-- purpose: record enrollment changes in the audit table
-- table: enrollments
-- timing: after
-- level: row
-- events: insert, update, delete
-- rules: r7
-- author: Muyango Hirwa Herve | id: 29276
-- =====================================================
set serveroutput on;

create or replace trigger trg_enrollments_audit
after insert or update or delete on enrollments
for each row
begin
if inserting then
insert into enrollment_audit (audit_id, enrollment_id, student_id, course_id, action, new_status, new_score, new_grade) 
values (enrollment_audit_seq.nextval, :new.enrollment_id, :new.student_id, :new.course_id, 'I', :new.status, :new.score, :new.grade);
elsif updating then
insert into enrollment_audit (audit_id, enrollment_id, student_id, course_id, action, old_status, new_status, old_score, new_score, old_grade, new_grade) 
values (enrollment_audit_seq.nextval, :new.enrollment_id, :new.student_id, :new.course_id, 'U', :old.status, :new.status, :old.score, :new.score, :old.grade, :new.grade);
elsif deleting then
insert into enrollment_audit (audit_id, enrollment_id, student_id, course_id, action, old_status, old_score, old_grade) 
values (enrollment_audit_seq.nextval, :old.enrollment_id, :old.student_id, :old.course_id, 'D', :old.status, :old.score, :old.grade);
end if;
end;
/
-- =====================================================
-- trigger: trg_students_status_cascade
-- purpose: drop active enrollments when a student becomes inactive
-- table: students
-- timing: after
-- level: row
-- events: update of status
-- rules: r8
-- author: Muyango Hirwa Herve | id: 29276
-- =====================================================
create or replace trigger trg_students_status_cascade
after update of status on students
for each row
when (old.status = 'Active' and new.status <> 'Active')
begin
update enrollments set status = 'Dropped' where student_id = :new.student_id and status = 'Active';
dbms_output.put_line('enrollments dropped: ' || sql%rowcount);
end;
/
-- =====================================================
-- trigger: trg_enrollments_capacity
-- purpose: prevent courses from exceeding maximum capacity
-- table: enrollments
-- timing: after
-- level: statement
-- events: insert or update of status
-- rules: r4
-- author: Muyango Hirwa Herve | id: 29276
-- =====================================================
create or replace trigger trg_enrollments_capacity
after insert or update of status on enrollments
declare
v_course_code courses.course_code%type;
begin
select course_code into v_course_code 
from (select c.course_code 
from courses c 
join enrollments e 
on c.course_id = e.course_id 
where e.status = 'Active' 
group by c.course_id, c.course_code, c.max_students 
having count(*) > c.max_students) where rownum = 1;
trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full, 'Course: ' || v_course_code);
exception
when no_data_found then null;
end;
/
-- =====================================================
-- trigger: trg_enrollments_maintenance
-- purpose: block enrollment changes during maintenance mode
-- table: enrollments
-- timing: before
-- level: statement
-- events: insert, update, delete
-- rules: r10
-- author: Muyango Hirwa Herve | id: 29276
-- =====================================================
create or replace trigger trg_enrollments_maintenance
before insert or update or delete on enrollments
begin
if trg_support_pkg.is_maintenance_mode then
trg_support_pkg.raise_error(trg_support_pkg.c_err_maintenance_mode, 'Enrollment changes are blocked');
end if;
end;
/
-- =====================================================
-- verifying trigger compilation
-- =====================================================
select trigger_name, table_name, trigger_type, triggering_event, status 
from user_triggers 
where trigger_name in ('TRG_ENROLLMENTS_AUDIT', 'TRG_STUDENTS_STATUS_CASCADE', 'TRG_ENROLLMENTS_CAPACITY', 'TRG_ENROLLMENTS_MAINTENANCE') 
order by trigger_name;
-- verify trigger object status
select object_name, object_type, status 
from user_objects 
where object_type = 'TRIGGER' and object_name in ('TRG_ENROLLMENTS_AUDIT', 'TRG_STUDENTS_STATUS_CASCADE', 'TRG_ENROLLMENTS_CAPACITY', 'TRG_ENROLLMENTS_MAINTENANCE') 
order by object_name;