-- =====================================================================
-- 05_report_pkg.sql  --  PHASE 4: reports and tuition
-- Run order: after 04 (uses reg_constants_pkg and reg_util_pkg).
-- Author  : Benjamin Mpano | ID: 20251SEN283
-- =====================================================================

set serveroutput on;

-- ===========================================
-- PACKAGE : report_pkg
-- Purpose : tuition (R10), student transcript and course report
--           (R3, R6); read-only, writes nothing to the database
-- Public  : tuition_for_student, tuition_for_credits,
--           student_transcript, course_report
-- Author  : Benjamin Mpano | ID: 20251SEN283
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
    -- FUNCTION: tuition_for_credits
    -- Purpose : tuition for a number of credits
    -- Params  : p_credits IN NUMBER
    -- Returns : credits * tuition rate (0 for NULL credits)
    -- Rules   : R10 (rate from reg_constants_pkg)
    -- ===========================================
    function tuition_for_credits(p_credits in number) return number is
    begin
        return nvl(p_credits, 0) * reg_constants_pkg.c_tuition_per_credit;
    end tuition_for_credits;

    -- ===========================================
    -- FUNCTION: tuition_for_student
    -- Purpose : tuition of one student over his Active enrollments
    -- Params  : p_student_id IN NUMBER
    -- Returns : tuition in RWF (0 when no Active enrollment)
    -- Rules   : R10 (calls tuition_for_credits, so the rate is
    --           applied in one place only)
    -- ===========================================
    function tuition_for_student(p_student_id in number) return number is
        v_credits number;
    begin
        select nvl(sum(c.credits), 0)
        into   v_credits
        from   enrollments e
        join   courses c on c.course_id = e.course_id
        where  e.student_id = p_student_id
        and    e.status     = reg_constants_pkg.c_enrollment_active;

        return tuition_for_credits(v_credits);
    end tuition_for_student;

    -- ===========================================
    -- PROCEDURE: student_transcript
    -- Purpose : prints one line per course of the student (code, name,
    --           credits, score or 'Not graded', grade), then GPA,
    --           total Active credits and tuition
    -- Params  : p_student_id IN NUMBER
    -- Rules   : R6 (grade via reg_util_pkg.letter_grade),
    --           R10 (tuition), cursor FOR loop
    -- ===========================================
    procedure student_transcript(p_student_id in number) is
        v_gpa      students.gpa%type;
        v_courses  pls_integer := 0;
        v_credits  number      := 0;   -- Active credits (the ones billed)
    begin
        -- the student must exist
        begin
            select gpa into v_gpa
            from students
            where student_id = p_student_id;
        exception
            when no_data_found then
                dbms_output.put_line('Transcript: student ' || p_student_id
                                     || ' not found');
                return;
        end;

        dbms_output.put_line('=== TRANSCRIPT: '
            || reg_util_pkg.student_name(p_student_id)
            || ' (' || p_student_id || ') ===');

        -- cursor FOR loop: opens, fetches and closes automatically
        for r in (select c.course_code, c.course_name, c.credits,
                         e.score, e.status
                  from   enrollments e
                  join   courses c on c.course_id = e.course_id
                  where  e.student_id = p_student_id
                  order  by c.course_code)
        loop
            v_courses := v_courses + 1;

            if r.status = reg_constants_pkg.c_enrollment_active then
                v_credits := v_credits + r.credits;
            end if;

            dbms_output.put_line(
                rpad(r.course_code, 8)
                || rpad(r.course_name, 32)
                || rpad(r.credits || ' cr', 7)
                || rpad(nvl(to_char(r.score, 'FM990.0'), 'Not graded'), 12)
                || nvl(reg_util_pkg.letter_grade(r.score), '-'));
        end loop;

        if v_courses = 0 then
            dbms_output.put_line('No enrollments');
        end if;

        dbms_output.put_line('GPA           : '
                             || nvl(to_char(v_gpa, 'FM0.00'), 'none'));
        dbms_output.put_line('Total credits : ' || v_credits || ' (Active)');
        dbms_output.put_line('Tuition       : '
            || reg_util_pkg.format_rwf(tuition_for_student(p_student_id)));
    end student_transcript;

    -- ===========================================
    -- PROCEDURE: course_report
    -- Purpose : for each course of a department (all when NULL): seats
    --           left and grade distribution A-F plus ungraded
    -- Params  : p_department IN VARCHAR2 DEFAULT NULL
    -- Rules   : R3 (reg_util_pkg.seats_left), R6
    --           (reg_util_pkg.letter_grade); explicit outer cursor
    --           (OPEN/FETCH/CLOSE) + inner cursor with a parameter
    -- ===========================================
    procedure course_report(p_department in varchar2 default null) is

        -- outer cursor: the courses
        cursor c_courses is
            select course_id, course_code, course_name
            from   courses
            where  p_department is null
               or  department = p_department
            order  by course_code;

        -- inner cursor with a parameter: the scores of one course
        cursor c_scores(cp_course_id in number) is
            select score
            from   enrollments
            where  course_id = cp_course_id;

        v_course   c_courses%rowtype;
        v_grade    varchar2(1);
        v_found    pls_integer := 0;
        v_a        pls_integer;
        v_b        pls_integer;
        v_c        pls_integer;
        v_d        pls_integer;
        v_f        pls_integer;
        v_ungraded pls_integer;
    begin
        dbms_output.put_line('=== COURSE REPORT: '
                             || nvl(p_department, 'All departments') || ' ===');

        open c_courses;
        loop
            fetch c_courses into v_course;
            exit when c_courses%notfound;
            v_found := v_found + 1;

            -- reset the counters for this course
            v_a := 0; v_b := 0; v_c := 0; v_d := 0; v_f := 0; v_ungraded := 0;

            -- inner loop over this course's enrollments
            for s in c_scores(v_course.course_id) loop
                v_grade := reg_util_pkg.letter_grade(s.score);

                case v_grade
                    when reg_constants_pkg.c_letter_a then v_a := v_a + 1;
                    when reg_constants_pkg.c_letter_b then v_b := v_b + 1;
                    when reg_constants_pkg.c_letter_c then v_c := v_c + 1;
                    when reg_constants_pkg.c_letter_d then v_d := v_d + 1;
                    when reg_constants_pkg.c_letter_f then v_f := v_f + 1;
                    else v_ungraded := v_ungraded + 1;   -- NULL score
                end case;
            end loop;

            dbms_output.put_line(
                rpad(v_course.course_code, 8)
                || rpad(v_course.course_name, 32)
                || 'Seats left ' || lpad(reg_util_pkg.seats_left(v_course.course_id), 3)
                || ' | A=' || v_a || ' B=' || v_b || ' C=' || v_c
                || ' D=' || v_d || ' F=' || v_f
                || ' | Ungraded ' || v_ungraded);
        end loop;
        close c_courses;

        if v_found = 0 then
            dbms_output.put_line('No courses found for department: ' || p_department);
        end if;
    end course_report;

end report_pkg;
/

-- ===========================================
-- TEST 1: spec and body compiled
-- ===========================================
select object_name, object_type, status
from user_objects
where object_name = 'REPORT_PKG'
order by object_type;

-- ===========================================
-- TEST 2 (4.1): tuition_for_student vs the Phase 0 baseline, side by
-- side. The baseline column repeats the Phase 0 calculation; MATCH
-- must be YES for all 10 students.
-- ===========================================
select s.student_id,
       reg_util_pkg.student_name(s.student_id)                    as student,
       report_pkg.tuition_for_student(s.student_id)               as tuition_pkg,
       (select nvl(sum(c.credits), 0) * 150000
        from   enrollments e
        join   courses c on c.course_id = e.course_id
        where  e.student_id = s.student_id
        and    e.status = 'Active')                               as tuition_baseline,
       reg_util_pkg.format_rwf(report_pkg.tuition_for_student(s.student_id)) as formatted,
       case when report_pkg.tuition_for_student(s.student_id) =
                 (select nvl(sum(c.credits), 0) * 150000
                  from   enrollments e
                  join   courses c on c.course_id = e.course_id
                  where  e.student_id = s.student_id
                  and    e.status = 'Active')
            then 'YES' else 'NO' end                              as match
from students s
where s.student_id between 1001 and 1010
order by s.student_id;

-- ===========================================
-- TEST 3 (4.2): transcripts (with courses, no courses, unknown)
-- ===========================================
begin
    report_pkg.student_transcript(1001);
    dbms_output.put_line('');
    report_pkg.student_transcript(1010);
    dbms_output.put_line('');
    report_pkg.student_transcript(9999);
end;
/

-- ===========================================
-- TEST 4 (4.3): course report. Computer Science must agree with the
-- Phase 0 grade distribution; then named notation, default (all
-- departments) and a department that does not exist.
-- ===========================================
begin
    report_pkg.course_report('Computer Science');
    dbms_output.put_line('');
    report_pkg.course_report(p_department => 'English');
    dbms_output.put_line('');
    report_pkg.course_report;
    dbms_output.put_line('');
    report_pkg.course_report('Law');
end;
/