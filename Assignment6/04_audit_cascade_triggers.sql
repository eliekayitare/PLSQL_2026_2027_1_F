
-- ===========================================
-- Trigger : trg_enrollments_audit
-- Purpose : Record every enrollment insert, update and delete in enrollment_audit
-- Table   : enrollments
-- Timing  : after | Level: row
-- Events  : insert or update or delete
-- Rules   : r7
-- Author  : Hirwa Kayihura Kevin | ID: 29019
-- ===========================================
create or replace trigger trg_enrollments_audit 
after insert or update or delete on enrollments 
for each row 

declare
    v_action char(1);
begin   
    if inserting then
        v_action := 'I';
    elsif updating then 
        v_action := 'U';
    else 
        v_action := 'D';
    end if;

    insert into enrollment_audit( audit_id, enrollment_id, student_id, course_id, action, old_status, new_status, old_score, new_score, old_grade, new_grade)
    values (enrollment_audit_seq.nextval,nvl(:new.enrollment_id, :old.enrollment_id),nvl(:new.student_id,    :old.student_id),
    nvl(:new.course_id,:old.course_id),v_action,:old.status, :new.status,:old.score,  :new.score,:old.grade,  :new.grade);

end;
/



-- ===========================================
-- Trigger : trg_students_status_cascade
-- Purpose : Drop a student's active enrollments when they stop being active
-- Table   : students
-- Timing  : after | Level: row (with when)
-- Events  : update of status
-- Rules   : r8
-- Author  : Hirwa Kayihura Kevin | ID: 29019
-- ===========================================
create or replace trigger trg_students_status_cascade 
after update of status on students 
for each row
when(old.status = 'Active' and new.status <> 'Active' )
begin
    update enrollments set status = 'Dropped' where student_id = :new.student_id and status = 'Active';

    dbms_output.put_line('cascade: ' || sql%rowcount || ' enrollments dropped for student ' || :new.student_id);
end;
/


-- ===========================================
-- Trigger : trg_enrollments_capacity
-- Purpose : Reject any statement that pushes a course over its max_students
-- Table   : enrollments
-- Timing  : after | Level: statement
-- Events  : insert or update of status
-- Rules   : r4
-- Author  : Hirwa Kayihura Kevin | ID: 29019
-- ===========================================
create or replace trigger trg_enrollments_capacity 
after insert or update of status on enrollments 

begin
    for rr in (select c.course_code ,count(*) as active_count, c.max_students from courses c join enrollments e on e.course_id = c.course_id and e.status = 'Active'
        group by c.course_code, c.max_students having count(*) > c.max_students
     ) loop

     trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full, rr.course_code || ' has ' || rr.active_count || ' of ' || rr.max_students || ' seats taken');
    
    end loop;
end;
/


-- ===========================================
-- Trigger : trg_enrollments_maintenance
-- Purpose : Block all enrollment changes while maintenance mode is on
-- Table   : enrollments
-- Timing  : before | Level: statement
-- Events  : insert or update or delete
-- Rules   : r10
-- Author  : Hirwa Kayihura Kevin | ID: 29019
-- ===========================================
create or replace trigger trg_enrollments_maintenance
before insert or update or delete on enrollments 
begin 
    -- Statement level is the right level here: maintenance mode blocks the whole
    -- operation no matter how many rows it touches, so there is no need to run per row.
    if trg_support_pkg.is_maintenance_mode then
        trg_support_pkg.raise_error(trg_support_pkg.c_err_maintenance_mode);
    end if;
end;
/