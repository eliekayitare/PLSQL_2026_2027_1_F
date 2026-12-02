-- INSY 8311 Database Development with PL/SQL
-- Assignment 6 (Project): Guarding the Registrar Data - Triggers
-- Phase 0: Setup and SQL Baseline
-- Lorie Altessa UGANJE - 28820
--
-- needs the assignment 5 packages (reg_constants_pkg, reg_util_pkg, report_pkg)
-- to exist already; they are reused by the triggers in the next phases.

set serveroutput on

-------------------------------------- phase 0.1: the audit table -------------------------------------
-- created only when missing, so the script can be run again without error.
-- old_/new_ columns have the same data types as in enrollments
-- (status varchar2(20), score number(5,2), grade varchar2(2)).
declare
    v_count number;
begin
    select count(*) into v_count from user_tables where table_name = 'ENROLLMENT_AUDIT';

    if v_count = 0 then
        execute immediate
            'create table enrollment_audit (
                audit_id      number        constraint enrollment_audit_pk primary key,
                enrollment_id number,
                student_id    number,
                course_id     number,
                action        char(1)       not null
                                            constraint enrollment_audit_action_ck
                                            check (action in (''I'', ''U'', ''D'')),
                old_status    varchar2(20),
                new_status    varchar2(20),
                old_score     number(5,2),
                new_score     number(5,2),
                old_grade     varchar2(2),
                new_grade     varchar2(2),
                changed_by    varchar2(30)  default user,
                changed_at    timestamp     default systimestamp
            )';
        dbms_output.put_line('enrollment_audit created');
    else
        dbms_output.put_line('enrollment_audit already exists - kept');
    end if;

    select count(*) into v_count from user_sequences where sequence_name = 'ENROLLMENT_AUDIT_SEQ';

    if v_count = 0 then
        execute immediate 'create sequence enrollment_audit_seq start with 1 increment by 1 nocache';
        dbms_output.put_line('enrollment_audit_seq created');
    else
        dbms_output.put_line('enrollment_audit_seq already exists - kept');
    end if;
end;
/

-- check: the audit table columns and the sequence
select column_name, data_type, data_length, data_precision, data_scale, nullable
from   user_tab_columns
where  table_name = 'ENROLLMENT_AUDIT'
order by column_id;

select sequence_name, last_number
from   user_sequences
where  sequence_name = 'ENROLLMENT_AUDIT_SEQ';


-------------------------------------- phase 0.2: sql baseline ----------------------------------------
----------- baseline 1: grade mismatches ---------------------------
-- every graded enrollment whose stored grade is not the grade rule r5 gives for
-- its score. the correct grade is calculated with case, not read from the table.
-- (90/80/70/60 are typed here on purpose: this is the plain-sql baseline the
--  triggers are compared against, not trigger code.)
select e.enrollment_id,
       s.first_name || ' ' || s.last_name as student_name,
       c.course_code,
       e.score,
       e.grade                            as stored_grade,
       case
           when e.score >= 90 then 'A'
           when e.score >= 80 then 'B'
           when e.score >= 70 then 'C'
           when e.score >= 60 then 'D'
           else 'F'
       end                                as correct_grade
from   enrollments e
join   students s on s.student_id = e.student_id
join   courses  c on c.course_id  = e.course_id
where  e.score is not null
and    nvl(e.grade, '-') <> case
                                when e.score >= 90 then 'A'
                                when e.score >= 80 then 'B'
                                when e.score >= 70 then 'C'
                                when e.score >= 60 then 'D'
                                else 'F'
                            end
order by e.enrollment_id;

----------- baseline 2: capacity check ---------------------------
-- every course with more active enrollments than max_students.
-- an empty result means no course is over capacity.
select c.course_id,
       c.course_code,
       c.max_students,
       count(*) as active_enrollments
from   courses c
join   enrollments e on e.course_id = c.course_id
where  e.status = 'Active'
group by c.course_id, c.course_code, c.max_students
having count(*) > c.max_students
order by c.course_code;

----------- baseline 3: formatting check ---------------------------
-- every student whose e-mail is not lower case or whose first / last name is
-- not in proper case (or has extra spaces).
select student_id, first_name, last_name, email
from   students
where  email      <> lower(email)
or     first_name <> initcap(trim(first_name))
or     last_name  <> initcap(trim(last_name))
order by student_id;
