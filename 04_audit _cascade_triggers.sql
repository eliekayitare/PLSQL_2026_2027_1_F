
-- Phase 3: Audit, Cascade and Statement-Level Triggers

-- ========================================================
-- Trigger trg_enrollments_audit
-- Purpose: Record every INSERT, UPDATE and DELETE on ENROLLMENTS
-- Table   : enrollments
-- Timing  : after | Level: row
-- Rules   : R7
-- Author  : Umulisa Rugira Cynthia | id:29581
-- ========================================================

create or replace trigger trg_enrollments_audit
after insert or update or delete on enrollments
for each row
begin
    if inserting then
        insert into enrollment_audit (
            audit_id,
            enrollment_id,
            student_id,
            course_id,
            action,
            old_status,
            new_status,
            old_score,
            new_score,
            old_grade,
            new_grade
        )
        values (
            enrollment_audit_seq.nextval,
            :new.enrollment_id,
            :new.student_id,
            :new.course_id,
            'I',
            null,
            :new.status,
            null,
            :new.score,
            null,
            :new.grade
        );
    elsif updating then
        insert into enrollment_audit (
            audit_id,
            enrollment_id,
            student_id,
            course_id,
            action,
            old_status,
            new_status,
            old_score,
            new_score,
            old_grade,
            new_grade
        )
        values (
            enrollment_audit_seq.nextval,
            :new.enrollment_id,
            :new.student_id,
            :new.course_id,
            'U',
            :old.status,
            :new.status,
            :old.score,
            :new.score,
            :old.grade,
            :new.grade
        );
    elsif deleting then
        insert into enrollment_audit (
            audit_id,
            enrollment_id,
            student_id,
            course_id,
            action,
            old_status,
            new_status,
            old_score,
            new_score,
            old_grade,
            new_grade
        )
        values (
            enrollment_audit_seq.nextval,
            :old.enrollment_id,
            :old.student_id,
            :old.course_id,
            'D',
            :old.status,
            null,
            :old.score,
            null,
            :old.grade,
            null
        );
    end if;
end;
/

-- ===========================================
-- Trigger: trg_students_status_cascade
-- Purpose: When a student becomes inactive, automatically drop their active enrollments.
-- Table   : students
-- Timing  : after | Level: row (with when)
-- Events  : update of status
-- Rules   : R8
-- Author  : Umulisa Rugira Cynthia | id:29581
-- ===========================================

create or replace trigger trg_students_status_cascade
after update of status on students
for each row
when (old.status = 'Active' and new.status <> 'Active')
begin
    update enrollments
    set status = 'Dropped'
    where student_id = :new.student_id
    and status = 'Active';
    dbms_output.put_line(
        sql%rowcount || ' enrollments changed to Dropped'
    );
end;
/

-- ====================================================
-- Trigger: trg_enrollments_capacity
-- Purpose: Stop a course from having more active enrollments than its maximum capacity.
-- Table   : enrollments
-- Timing  : after | Level: statement
-- Events  : insert or update of status
-- Rules   : R4
-- Author  : Umulisa Rugira Cynthia | id:29581
-- ====================================================

create or replace trigger trg_enrollments_capacity
after insert or update of status on enrollments
declare
    v_course_id courses.course_id%type;
    v_course_code courses.course_code%type;
    v_count number;
begin
    for r in (
        select
            c.course_id,
            c.course_code,
            c.max_students,
            count(e.enrollment_id) as active_count
        from courses c
        join enrollments e
            on c.course_id = e.course_id
        where e.status = 'Active'
        group by
            c.course_id,
            c.course_code,
            c.max_students
        having count(e.enrollment_id) > c.max_students
    )
    loop
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_course_full,
            r.course_code || ' has too many active enrollments'
        );
    end loop;
end;
/

-- ====================================================
-- Trigger: trg_enrollments_maintenance
-- Purpose: Prevent changes to enrollments when maintenance mode is ON
-- Table   : enrollments
-- Timing  : before | Level: statement
-- Events  : insert or update or delete
-- Rules   : R10
-- Author  : Umulisa Rugira Cynthia | id:29581
-- ====================================================
create or replace trigger trg_enrollments_maintenance
before insert or update or delete on enrollments
begin

    if trg_support_pkg.is_maintenance_mode then
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_maintenance_mode,
            'Enrollment changes are not allowed during maintenance'
        );
    end if;
end;
/
-------Maintenance mode ON--------------
begin
    trg_support_pkg.set_maintenance_mode(TRUE);
end;
/

-------Maintenance mode OFF--------------
begin
    trg_support_pkg.set_maintenance_mode(FALSE);
end;
/
