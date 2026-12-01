-- trigger: trg_enrollments_audit
-- table: enrollments | timing: after | level: row
-- events: insert, update, delete | rules: r7
-- author: davy karl karuranga | id: 29197
create or replace trigger trg_enrollments_audit
after insert or update or delete on enrollments
for each row
declare
    v_action char(1);
begin
    if inserting then v_action := 'I';
    elsif updating then v_action := 'U';
    else v_action := 'D'; end if;
    insert into enrollment_audit (
        audit_id, enrollment_id, student_id, course_id, action,
        old_status, new_status, old_score, new_score, old_grade, new_grade
    ) values (
        enrollment_audit_seq.nextval,
        nvl(:new.enrollment_id, :old.enrollment_id),
        nvl(:new.student_id, :old.student_id),
        nvl(:new.course_id, :old.course_id),
        v_action,
        :old.status, :new.status,
        :old.score, :new.score, :old.grade, :new.grade
    );
end;
/

-- trigger: trg_students_status_cascade
-- table: students | timing: after | level: row
-- events: update of status with when clause | rules: r8
-- author: davy karl karuranga | id: 29197
create or replace trigger trg_students_status_cascade
after update of status on students
for each row
when (old.status = 'Active' and new.status <> 'Active')
begin
    update enrollments set status = 'Dropped'
    where student_id = :new.student_id and status = 'Active';
    dbms_output.put_line('Enrollments dropped: ' || sql%rowcount);
end;
/

-- trigger: trg_enrollments_capacity
-- table: enrollments | timing: after | level: statement
-- events: insert or update of status | rules: r4
-- author: davy karl karuranga | id: 29197
create or replace trigger trg_enrollments_capacity
after insert or update of status on enrollments
declare
    v_course_code courses.course_code%type;
    v_active number;
    v_max number;
begin
    begin
        select course_code, active_count, max_students
        into v_course_code, v_active, v_max
        from (
            select c.course_code, c.max_students,
                   count(e.enrollment_id) as active_count
            from courses c left join enrollments e
              on e.course_id = c.course_id and e.status = 'Active'
            group by c.course_id, c.course_code, c.max_students
            having count(e.enrollment_id) > c.max_students
        ) where rownum = 1;
        trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full,
            v_course_code || ' has ' || v_active || ' of ' || v_max || ' seats');
    exception when no_data_found then null;
    end;
end;
/

-- trigger: trg_enrollments_maintenance
-- table: enrollments | timing: before | level: statement
-- events: insert, update, delete | rules: r10
-- author: davy karl karuranga | id: 29197
-- statement level blocks the entire request before it changes rows
create or replace trigger trg_enrollments_maintenance
before insert or update or delete on enrollments
begin
    if trg_support_pkg.is_maintenance_mode then
        trg_support_pkg.raise_error(trg_support_pkg.c_err_maintenance_mode,
                                    'Changes are temporarily blocked');
    end if;
end;
/
