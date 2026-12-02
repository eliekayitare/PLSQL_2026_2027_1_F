-- INSY 8311 Database Development with PL/SQL
-- Assignment 6 (Project): Guarding the Registrar Data - Triggers
-- Phase 4: audit report in report_pkg
-- Lorie Altessa UGANJE - 28820
--
-- report_pkg from assignment 5 is re-created with the new public procedure
-- audit_report added; the other four routines are unchanged.

set serveroutput on

-- ===========================================
-- PACKAGE : report_pkg
-- Purpose : tuition statements for the finance office and read-only
--           reports (student transcript, course report, enrollment audit report)
-- Public  : tuition_for_student, tuition_for_credits,
--           student_transcript, course_report, audit_report
-- Uses    : reg_constants_pkg, reg_util_pkg, trg_support_pkg
-- Author  : Lorie Altessa UGANJE | ID: 28820
-- ===========================================
create or replace package report_pkg is

    function tuition_for_student(p_student_id in number) return number;

    function tuition_for_credits(p_credits in number) return number;

    procedure student_transcript(p_student_id in number);

    procedure course_report(p_department in varchar2 default null);

    procedure audit_report(p_since in timestamp default trunc(systimestamp));

end report_pkg;
/

create or replace package body report_pkg is

    -- ===========================================
    -- function: tuition_for_credits
    -- purpose  : tuition for a number of credits
    -- params   : p_credits in number
    -- returns  : p_credits * tuition rate (0 for null credits)
    -- rules    : r10
    -- ===========================================
    function tuition_for_credits(p_credits in number) return number is
    begin
        return nvl(p_credits, 0) * reg_constants_pkg.c_tuition_per_credit;
    end tuition_for_credits;

    -- ===========================================
    -- function: tuition_for_student
    -- purpose  : tuition of one student over the active enrollments
    -- params   : p_student_id in number
    -- returns  : tuition in rwf (0 when the student has no active enrollment)
    -- rules    : r10 (through tuition_for_credits)
    -- ===========================================
    function tuition_for_student(p_student_id in number) return number is
        v_credits number;
    begin
        select nvl(sum(c.credits), 0)
        into   v_credits
        from   enrollments e
        join   courses c on c.course_id = e.course_id
        where  e.student_id = p_student_id
        and    e.status     = reg_constants_pkg.c_status_active;

        return tuition_for_credits(v_credits);
    end tuition_for_student;

    -- ===========================================
    -- procedure: student_transcript
    -- purpose  : prints one line per course of a student (code, name, credits,
    --            score or 'Not graded', grade), then gpa, credits and tuition
    -- params   : p_student_id in number
    -- rules    : r6 (letter_grade), r10 (tuition, active enrollments only)
    -- ===========================================
    procedure student_transcript(p_student_id in number) is
        v_gpa            students.gpa%type;
        v_courses        pls_integer := 0;
        v_active_credits number      := 0;
    begin
        begin
            select gpa into v_gpa from students where student_id = p_student_id;
        exception
            when no_data_found then
                dbms_output.put_line('transcript: student ' || nvl(to_char(p_student_id), 'NULL') || ' not found');
                return;
        end;

        dbms_output.put_line('=== transcript: ' || reg_util_pkg.student_name(p_student_id)
                             || ' (' || p_student_id || ') ===');

        for r in (select c.course_code, c.course_name, c.credits, e.score, e.status
                  from   enrollments e
                  join   courses c on c.course_id = e.course_id
                  where  e.student_id = p_student_id
                  order by c.course_code) loop
            v_courses := v_courses + 1;

            if r.status = reg_constants_pkg.c_status_active then
                v_active_credits := v_active_credits + r.credits;
            end if;

            dbms_output.put_line(rpad(r.course_code, 8) || ' '
                || rpad(r.course_name, 35) || ' '
                || r.credits || ' cr | '
                || case when r.score is null then 'Not graded'
                        else 'score ' || r.score || ' | grade ' || reg_util_pkg.letter_grade(r.score)
                   end
                || case when r.status <> reg_constants_pkg.c_status_active
                        then ' [' || r.status || ']' end);
        end loop;

        if v_courses = 0 then
            dbms_output.put_line('(no enrollments)');
        end if;

        dbms_output.put_line('gpa           : ' || nvl(to_char(v_gpa, 'fm0.00'), 'none'));
        dbms_output.put_line('total credits : ' || v_active_credits || ' (active enrollments)');
        dbms_output.put_line('tuition       : ' || reg_util_pkg.format_rwf(tuition_for_credits(v_active_credits)));
    end student_transcript;

    -- ===========================================
    -- procedure: course_report
    -- purpose  : for each course of a department (all when null): seats left and
    --            the grade distribution calculated with reg_util_pkg.letter_grade
    -- params   : p_department in varchar2 default null (case ignored)
    -- rules    : r3 (seats_left), r6 (letter_grade)
    -- ===========================================
    procedure course_report(p_department in varchar2 default null) is
        -- outer cursor: explicit open / fetch / close
        cursor c_courses is
            select course_id, course_code, course_name, department
            from   courses
            where  p_department is null
               or  upper(department) = upper(trim(p_department))
            order by department, course_code;

        -- inner cursor with a parameter: the enrollments of one course
        cursor c_enrollments(cp_course_id courses.course_id%type) is
            select score
            from   enrollments
            where  course_id = cp_course_id;

        v_course    c_courses%rowtype;
        v_a         pls_integer;
        v_b         pls_integer;
        v_c         pls_integer;
        v_d         pls_integer;
        v_f         pls_integer;
        v_ungraded  pls_integer;
        v_printed   pls_integer := 0;
    begin
        dbms_output.put_line('=== course report: ' || nvl(p_department, 'all departments') || ' ===');

        open c_courses;
        loop
            fetch c_courses into v_course;
            exit when c_courses%notfound;

            v_a := 0; v_b := 0; v_c := 0; v_d := 0; v_f := 0; v_ungraded := 0;

            for r in c_enrollments(v_course.course_id) loop
                if r.score is null then
                    v_ungraded := v_ungraded + 1;
                else
                    case reg_util_pkg.letter_grade(r.score)
                        when reg_constants_pkg.c_letter_a then v_a := v_a + 1;
                        when reg_constants_pkg.c_letter_b then v_b := v_b + 1;
                        when reg_constants_pkg.c_letter_c then v_c := v_c + 1;
                        when reg_constants_pkg.c_letter_d then v_d := v_d + 1;
                        else                                   v_f := v_f + 1;
                    end case;
                end if;
            end loop;

            dbms_output.put_line(rpad(v_course.course_code, 8) || ' '
                || rpad(v_course.course_name, 35)
                || ' | seats left ' || reg_util_pkg.seats_left(v_course.course_id)
                || ' | A=' || v_a || ' B=' || v_b || ' C=' || v_c
                || ' D=' || v_d || ' F=' || v_f || ' ungraded=' || v_ungraded);
            v_printed := v_printed + 1;
        end loop;
        close c_courses;

        if v_printed = 0 then
            dbms_output.put_line('no courses found for department ' || p_department);
        end if;
    exception
        when others then
            -- never leave the explicit cursor open after an error
            if c_courses%isopen then
                close c_courses;
            end if;
            raise;
    end course_report;


    -- ===========================================
    -- procedure: audit_report
    -- purpose  : prints the enrollment changes recorded since p_since: for each
    --            enrollment the student and course, then one line per change in
    --            the order they happened, and finally the number of inserts,
    --            updates and deletes
    -- params   : p_since in timestamp default trunc(systimestamp) (start of today)
    -- rules    : r7 (reads enrollment_audit)
    -- ===========================================
    procedure audit_report(p_since in timestamp default trunc(systimestamp)) is
        -- outer cursor: explicit open / fetch / close over the distinct enrollments
        cursor c_enrollments is
            select a.enrollment_id,
                   max(a.student_id) as student_id,
                   max(a.course_id)  as course_id
            from   enrollment_audit a
            where  a.changed_at >= p_since
            group by a.enrollment_id
            order by a.enrollment_id;

        -- inner cursor with a parameter: the audit rows of one enrollment, oldest first
        cursor c_changes(p_enrollment_id enrollment_audit.enrollment_id%type) is
            select action, old_status, new_status, old_score, new_score,
                   old_grade, new_grade, changed_by, changed_at
            from   enrollment_audit
            where  enrollment_id = p_enrollment_id
            and    changed_at   >= p_since
            order by changed_at, audit_id;

        v_enr         c_enrollments%rowtype;
        v_course_code courses.course_code%type;
        v_line        varchar2(400);
        v_inserts     pls_integer := 0;
        v_updates     pls_integer := 0;
        v_deletes     pls_integer := 0;
    begin
        dbms_output.put_line('=== enrollment audit report since '
                             || to_char(p_since, 'dd-mon-yyyy hh24:mi:ss') || ' ===');

        open c_enrollments;
        loop
            fetch c_enrollments into v_enr;
            exit when c_enrollments%notfound;

            begin
                select course_code into v_course_code from courses where course_id = v_enr.course_id;
            exception
                when no_data_found then
                    v_course_code := 'course ' || v_enr.course_id;
            end;

            dbms_output.put_line('Enrollment ' || v_enr.enrollment_id
                                 || ' | ' || reg_util_pkg.student_name(v_enr.student_id)
                                 || ' | ' || v_course_code);

            for r in c_changes(v_enr.enrollment_id) loop
                case r.action
                    when trg_support_pkg.c_audit_insert then v_inserts := v_inserts + 1;
                    when trg_support_pkg.c_audit_update then v_updates := v_updates + 1;
                    else                                     v_deletes := v_deletes + 1;
                end case;

                v_line := '  ' || r.action;

                -- show the status only when it is part of the change
                if r.action <> trg_support_pkg.c_audit_update
                   or nvl(r.old_status, '-') <> nvl(r.new_status, '-') then
                    v_line := v_line || ' | status ' || nvl(r.old_status, '-') || ' -> ' || nvl(r.new_status, '-');
                end if;

                v_line := v_line
                    || ' | score ' || nvl(to_char(r.old_score), '-') || ' -> ' || nvl(to_char(r.new_score), '-')
                    || ' | grade ' || nvl(r.old_grade, '-') || ' -> ' || nvl(r.new_grade, '-')
                    || ' | by ' || r.changed_by || ' at ' || to_char(r.changed_at, 'hh24:mi:ss');

                dbms_output.put_line(v_line);
            end loop;
        end loop;
        close c_enrollments;

        dbms_output.put_line('inserts: ' || v_inserts || ' | updates: ' || v_updates
                             || ' | deletes: ' || v_deletes);
    exception
        when others then
            -- never leave the explicit cursor open after an error
            if c_enrollments%isopen then
                close c_enrollments;
            end if;
            raise;
    end audit_report;

end report_pkg;
/

-- check: specification and body both valid
select object_name, object_type, status
from   user_objects
where  object_name = 'REPORT_PKG'
order by object_type;

-- ========================================= tests =====
-- a score update on one enrollment (fires the audit trigger), the report since
-- the start of today, then rollback so nothing is kept.
declare
    v_since timestamp := systimestamp;
begin
    update enrollments set score = score where enrollment_id = 1;
    report_pkg.audit_report(v_since);
end;
/

rollback;

-- default parameter: everything recorded since the start of today
begin
    report_pkg.audit_report;
end;
/
