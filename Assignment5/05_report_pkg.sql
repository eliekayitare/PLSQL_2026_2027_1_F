-- INSY 8311 Database Development with PL/SQL
-- Assignment 5 (Project): Registrar Module 2.0 - Packages
-- Phase 4: report_pkg - reports and tuition
-- Lorie Altessa UGANJE - 28820

set serveroutput on

-- ===========================================
-- PACKAGE : report_pkg
-- Purpose : tuition statements for the finance office and read-only
--           reports (student transcript, course report)
-- Public  : tuition_for_student, tuition_for_credits,
--           student_transcript, course_report
-- Uses    : reg_constants_pkg, reg_util_pkg
-- Author  : Lorie Altessa UGANJE | ID: 28820
-- ===========================================
create or replace package report_pkg is

    function tuition_for_student(p_student_id in number) return number;

    function tuition_for_credits(p_credits in number) return number;

    procedure student_transcript(p_student_id in number);

    procedure course_report(p_department in varchar2 default null);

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

end report_pkg;
/

-- check: specification and body both valid
select object_name, object_type, status
from   user_objects
where  object_name = 'REPORT_PKG'
order by object_type;

-- ========================================= tests =====
-- 4.1: tuition_for_student in a select, next to the phase 0 baseline calculation.
-- the "match" column must be 'yes' on every row.
select s.student_id,
       reg_util_pkg.student_name(s.student_id)                         as full_name,
       report_pkg.tuition_for_student(s.student_id)                    as pkg_tuition,
       reg_util_pkg.format_rwf(report_pkg.tuition_for_student(s.student_id)) as pkg_tuition_rwf,
       b.baseline_tuition,
       case when report_pkg.tuition_for_student(s.student_id) = b.baseline_tuition
            then 'yes' else 'NO' end                                   as match
from   students s
join  (select s2.student_id, nvl(sum(c.credits), 0) * 150000 as baseline_tuition
       from   students s2
       left join enrollments e on e.student_id = s2.student_id and e.status = 'Active'
       left join courses c     on c.course_id  = e.course_id
       group by s2.student_id) b on b.student_id = s.student_id
where  s.student_id between 1001 and 1010
order by s.student_id;

-- 4.2: transcripts (one graded student, one with the test student 1010, one unknown id)
begin
    report_pkg.student_transcript(1001);
    report_pkg.student_transcript(1010);
    report_pkg.student_transcript(9999);
end;
/

-- 4.3: computer science report - compare with the phase 0 grade distribution query
begin
    report_pkg.course_report('Computer Science');
end;
/

-- default parameter: every department
begin
    report_pkg.course_report;
end;
/

-- a department with no courses
begin
    report_pkg.course_report(p_department => 'History');
end;
/
